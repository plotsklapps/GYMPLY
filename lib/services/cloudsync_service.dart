import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/backup_service.dart';
import 'package:gymply/services/build_config.dart';
import 'package:gymply/services/connectivity_service.dart';
import 'package:gymply/services/donation_service.dart';
import 'package:gymply/services/hive_service.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/bodymetrics_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:logger/logger.dart';
import 'package:signals/signals_flutter.dart';
import 'package:toastification/toastification.dart';
import 'package:uuid/uuid.dart';

class _CloudSyncMeta {
  const _CloudSyncMeta({
    required this.updatedAtMs,
    required this.deviceId,
    required this.schemaVersion,
    required this.workoutCount,
  });

  factory _CloudSyncMeta.fromJson(Map<String, dynamic> json) {
    return _CloudSyncMeta(
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
      deviceId: (json['deviceId'] as String?) ?? '',
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      workoutCount: (json['workoutCount'] as num?)?.toInt() ?? 0,
    );
  }

  final int updatedAtMs;
  final String deviceId;
  final int schemaVersion;
  final int workoutCount;

  Map<String, Object> toJson() {
    return <String, Object>{
      'schemaVersion': schemaVersion,
      'updatedAtMs': updatedAtMs,
      'deviceId': deviceId,
      'workoutCount': workoutCount,
    };
  }
}

abstract class _CloudStorageProvider {
  Future<bool> isAvailable();
  Future<String?> connect({required bool interactive});
  Future<void> disconnect();
  Future<Uint8List?> readFile(String fileName);
  Future<void> writeFile(String fileName, Uint8List bytes);
}

/// Native iOS / iPadOS iCloud Drive storage provider backed by
/// FileManager + NSFileCoordinator in AppDelegate.swift.
class _ICloudStorageProvider implements _CloudStorageProvider {
  static const MethodChannel _channel = MethodChannel(
    'dev.plotsklapps.gymply/icloud',
  );

  @override
  Future<bool> isAvailable() async {
    final bool? result = await _channel.invokeMethod<bool>('isAvailable');
    return result ?? false;
  }

  @override
  Future<String?> connect({required bool interactive}) async {
    final bool available = await isAvailable();
    if (!available) return null;
    return 'iCloud Drive';
  }

  @override
  Future<void> disconnect() async {}

  @override
  Future<Uint8List?> readFile(String fileName) {
    return _channel.invokeMethod<Uint8List>('readFile', <String, Object>{
      'fileName': fileName,
    });
  }

  @override
  Future<void> writeFile(String fileName, Uint8List bytes) async {
    await _channel.invokeMethod<bool>('writeFile', <String, Object>{
      'fileName': fileName,
      'bytes': bytes,
    });
  }
}

/// Android Google Drive hidden App Data folder (`drive.appdata`) provider
/// backed by the official `google_sign_in` (v7) and `http` packages.
class _GoogleDriveStorageProvider implements _CloudStorageProvider {
  static const List<String> _scopes = <String>[
    'https://www.googleapis.com/auth/drive.appdata',
  ];

  // Web Client ID from Google Cloud Console (required by Android Credential
  // Manager in google_sign_in v7 when no google-services.json is present).
  // Can be overridden via --dart-define=GOOGLE_WEB_CLIENT_ID=...
  static const String _webServerClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue:
        '319450241016-cjbnacr5fa3gbbekmt0oifoppp92tfc4.'
        'apps.googleusercontent.com',
  );

  bool _initialized = false;
  GoogleSignInAccount? _account;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: _webServerClientId.isEmpty ? null : _webServerClientId,
    );
    _initialized = true;
  }

  @override
  Future<bool> isAvailable() async {
    return !kIsWeb && Platform.isAndroid;
  }

  @override
  Future<String?> connect({required bool interactive}) async {
    await _ensureInitialized();

    if (!interactive) {
      // Strictly silent OAuth scope check (promptIfUnauthorized: false).
      // NEVER call attemptLightweightAuthentication(), because in
      // google_sign_in v7 on Android it falls back to displaying the
      // Credential Manager / Google One Tap sign-in popup sheet.
      final GoogleSignInClientAuthorization? existing = _account != null
          ? await _account!.authorizationClient.authorizationForScopes(_scopes)
          : await GoogleSignIn.instance.authorizationClient
                .authorizationForScopes(_scopes);
      if (existing == null) return null;
      return _account?.email ?? '';
    }

    _account = await GoogleSignIn.instance.authenticate();
    if (_account == null) return null;

    GoogleSignInClientAuthorization? auth = await _account!.authorizationClient
        .authorizationForScopes(_scopes);
    auth ??= await _account!.authorizationClient.authorizeScopes(_scopes);

    return _account!.email;
  }

  @override
  Future<void> disconnect() async {
    await _ensureInitialized();
    await GoogleSignIn.instance.signOut();
    _account = null;
  }

  Future<Map<String, String>> _getAuthHeaders() async {
    await _ensureInitialized();

    final Map<String, String>? headers = _account != null
        ? await _account!.authorizationClient.authorizationHeaders(_scopes)
        : await GoogleSignIn.instance.authorizationClient.authorizationHeaders(
            _scopes,
          );
    if (headers == null || headers.isEmpty) {
      throw StateError('Missing Google Drive authorization headers.');
    }
    return headers;
  }

  Future<String?> _findFileId(
    String fileName,
    Map<String, String> headers,
  ) async {
    final Uri uri =
        Uri.https('www.googleapis.com', '/drive/v3/files', <String, String>{
          'spaces': 'appDataFolder',
          'q': "name='$fileName' and trashed=false",
          'fields': 'files(id,name)',
          'orderBy': 'modifiedTime desc',
          'pageSize': '1',
        });

    final http.Response response = await http.get(uri, headers: headers);
    if (response.statusCode != 200) {
      throw HttpException(
        'Drive list failed (${response.statusCode}): ${response.body}',
      );
    }

    final Map<String, dynamic> decoded =
        jsonDecode(response.body) as Map<String, dynamic>;
    final List<dynamic>? files = decoded['files'] as List<dynamic>?;
    if (files == null || files.isEmpty) return null;
    final Map<String, dynamic> first = files.first as Map<String, dynamic>;
    return first['id'] as String?;
  }

  @override
  Future<Uint8List?> readFile(String fileName) async {
    final Map<String, String> headers = await _getAuthHeaders();
    final String? fileId = await _findFileId(fileName, headers);
    if (fileId == null) return null;

    final Uri uri = Uri.https(
      'www.googleapis.com',
      '/drive/v3/files/$fileId',
      <String, String>{'alt': 'media'},
    );
    final http.Response response = await http.get(uri, headers: headers);
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw HttpException(
        'Drive download failed (${response.statusCode}): ${response.body}',
      );
    }
    return response.bodyBytes;
  }

  @override
  Future<void> writeFile(String fileName, Uint8List bytes) async {
    final Map<String, String> headers = await _getAuthHeaders();
    final String? existingId = await _findFileId(fileName, headers);

    if (existingId != null) {
      final Uri uri = Uri.https(
        'www.googleapis.com',
        '/upload/drive/v3/files/$existingId',
        <String, String>{'uploadType': 'media'},
      );
      final http.Response response = await http.patch(
        uri,
        headers: <String, String>{
          ...headers,
          'Content-Type': 'application/octet-stream',
        },
        body: bytes,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Drive update failed (${response.statusCode}): ${response.body}',
        );
      }
      return;
    }

    // Create new file inside hidden appDataFolder via multipart/related upload.
    const String boundary = 'gymply_drive_sync_boundary';
    final String metadataJson = jsonEncode(<String, Object>{
      'name': fileName,
      'parents': <String>['appDataFolder'],
    });

    final List<int> body = <int>[
      ...utf8.encode('--$boundary\r\n'),
      ...utf8.encode('Content-Type: application/json; charset=UTF-8\r\n\r\n'),
      ...utf8.encode('$metadataJson\r\n'),
      ...utf8.encode('--$boundary\r\n'),
      ...utf8.encode('Content-Type: application/octet-stream\r\n\r\n'),
      ...bytes,
      ...utf8.encode('\r\n--$boundary--\r\n'),
    ];

    final Uri uri = Uri.https(
      'www.googleapis.com',
      '/upload/drive/v3/files',
      <String, String>{'uploadType': 'multipart'},
    );
    final http.Response response = await http.post(
      uri,
      headers: <String, String>{
        ...headers,
        'Content-Type': 'multipart/related; boundary=$boundary',
      },
      body: body,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException(
        'Drive upload failed (${response.statusCode}): ${response.body}',
      );
    }
  }
}

/// Manages optional automatic Cloud Backup Sync for active Supporters:
/// - iOS / iPadOS: Apple iCloud Drive (private container)
/// - Android: Google Drive hidden appDataFolder
class CloudSyncService with WidgetsBindingObserver {
  factory CloudSyncService() => _instance;
  CloudSyncService._internal();
  static final CloudSyncService _instance = CloudSyncService._internal();

  static const String _metaBoxName = 'cloud_sync_meta';
  static const String _backupFileName = 'gymply_sync_backup.zip';
  static const String _metaFileName = 'gymply_sync_meta.json';
  static const int _schemaVersion = 1;
  static const Duration _pushDebounce = Duration(seconds: 10);
  static const Duration _iosResumedFollowUpDelay = Duration(seconds: 5);

  final Logger _logger = Logger();

  // Reactive Signals for UI.
  final Signal<bool> sIsEnabled = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sCloudSyncEnabled'),
  );
  final Signal<bool> sIsConnected = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sCloudSyncConnected'),
  );
  final Signal<bool> sIsSyncing = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sCloudSyncSyncing'),
  );
  final Signal<DateTime?> sLastSyncedAt = Signal<DateTime?>(
    null,
    options: const SignalOptions<DateTime?>(name: 'sCloudSyncLastSyncedAt'),
  );
  final Signal<String?> sAccountLabel = Signal<String?>(
    null,
    options: const SignalOptions<String?>(name: 'sCloudSyncAccountLabel'),
  );

  Box<String>? _metaBox;
  _CloudStorageProvider? _provider;
  Timer? _debounceTimer;
  Timer? _resumedFollowUpTimer;

  bool _isInitialized = false;
  bool _isApplyingCloudRestore = false;
  bool _hasUnsyncedLocalChanges = false;
  String _deviceId = '';
  int _localUpdatedAtMs = 0;

  /// Whether this build supports native Cloud Sync (App Store iOS / Play Store
  /// Android only; disabled on Web and standalone GitHub APK builds).
  bool get isPlatformSupported =>
      !kIsWeb && !kIsGithubRelease && (Platform.isAndroid || Platform.isIOS);

  /// True when running on iOS / iPadOS (backed by Apple iCloud Drive).
  bool get isIOSICloud => !kIsWeb && Platform.isIOS;

  /// True when running on Android (backed by Google Drive hidden appData).
  bool get isAndroidDrive => !kIsWeb && Platform.isAndroid;

  /// Human-readable cloud storage provider name for UI labels and toasts.
  String get providerName => isIOSICloud ? 'iCloud' : 'Google Drive';

  /// True only once the native store (Play Billing / StoreKit 2) has verified
  /// an active Supporter subscription in the current app session.
  bool get _hasVerifiedSupporterAccess =>
      donationService.sIsEntitlementVerified.value &&
      donationService.sIsSupporter.value;

  /// Single central gate for all automatic background sync operations.
  bool get _canAutoSync =>
      isPlatformSupported &&
      _provider != null &&
      sIsEnabled.value &&
      _hasVerifiedSupporterAccess;

  /// Opens the device-local `cloud_sync_meta` box, restores persisted sync
  /// metadata, and registers lifecycle and reactive data watchers.
  ///
  /// Does not touch Google Sign-In or iCloud until [DonationService] confirms
  /// a verified active Supporter entitlement and [sIsEnabled] is true.
  Future<void> init() async {
    if (_isInitialized || !isPlatformSupported) return;

    try {
      _provider = isIOSICloud
          ? _ICloudStorageProvider()
          : _GoogleDriveStorageProvider();

      _metaBox = await Hive.openBox<String>(_metaBoxName);
      _deviceId = _metaBox!.get('deviceId') ?? const Uuid().v4();
      await _metaBox!.put('deviceId', _deviceId);

      sIsEnabled.value = _metaBox!.get('enabled') == 'true';
      _localUpdatedAtMs =
          int.tryParse(_metaBox!.get('localUpdatedAtMs') ?? '') ?? 0;
      final int? lastSyncedMs = int.tryParse(
        _metaBox!.get('lastSyncedAtMs') ?? '',
      );
      if (lastSyncedMs != null && lastSyncedMs > 0) {
        sLastSyncedAt.value = DateTime.fromMillisecondsSinceEpoch(lastSyncedMs);
      }
      sAccountLabel.value = _metaBox!.get('accountLabel');

      WidgetsBinding.instance.addObserver(this);
      _setupChangeWatchers();
      _isInitialized = true;

      _logger.i('CloudSyncService: Initialized ($providerName).');
    } on Object catch (e, stack) {
      _logger.e(
        'CloudSyncService: Initialization failed',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Registers reactive watchers for:
  /// 1. Local workout & settings edits (debounced push).
  /// 2. Store entitlement verification (startup sync or silent cleanup).
  /// 3. Network recovery after offline training (automatic pending push).
  void _setupChangeWatchers() {
    bool workoutWatcherReady = false;
    effect(() {
      final Workout workout = sActiveWorkout.value;
      if (!workoutWatcherReady) {
        workoutWatcherReady = true;
        return;
      }
      // Ignore empty new-day placeholder workouts so midnight rollover
      // never bumps _localUpdatedAtMs above a newer cloud backup.
      if (!workout.isRoutine &&
          workout.exercises.isEmpty &&
          workout.totalDuration == 0) {
        return;
      }
      unawaited(markLocalDataUpdated());
    });

    bool settingsWatcherReady = false;
    effect(() {
      sDarkMode.value;
      sFlexScheme.value;
      sFont.value;
      sAge.value;
      sHeight.value;
      sWeight.value;
      if (!settingsWatcherReady) {
        settingsWatcherReady = true;
        return;
      }
      unawaited(markLocalDataUpdated());
    });

    // React once store entitlement verification completes (and whenever
    // supporter status later changes):
    // - Verified active Supporter with sync ON -> silent startup sync.
    // - Verified non-Supporter with stale sync ON -> silently disable.
    effect(() {
      final bool isVerified = donationService.sIsEntitlementVerified.value;
      final bool isSupporter = donationService.sIsSupporter.value;
      if (!isVerified) return;

      if (isSupporter && sIsEnabled.value && !sIsConnected.value) {
        unawaited(_runStartupSync());
      } else if (!isSupporter && (sIsEnabled.value || sIsConnected.value)) {
        unawaited(_disableSilentlyForExpiredSupporter());
      }
    });

    // When connectivity returns after an offline session, push pending local
    // changes automatically for Supporters with Cloud Sync enabled.
    bool connectivityWatcherReady = false;
    effect(() {
      final bool isOnline = sIsOnline.value;
      if (!connectivityWatcherReady) {
        connectivityWatcherReady = true;
        return;
      }
      if (isOnline && _hasUnsyncedLocalChanges && _canAutoSync) {
        _debounceTimer?.cancel();
        unawaited(syncNow(showProgressToast: true));
      }
    });
  }

  /// Waits for the first frame so the toast overlay is mounted, then runs a
  /// silent startup sync with live progress feedback (or an offline reminder).
  Future<void> _runStartupSync() async {
    if (!_canAutoSync) return;
    await WidgetsBinding.instance.endOfFrame;
    await syncNow(showProgressToast: true);
  }

  /// Resets in-memory and persisted sync flags without touching user workouts.
  Future<void> _clearLocalSyncState() async {
    _debounceTimer?.cancel();
    _resumedFollowUpTimer?.cancel();
    _hasUnsyncedLocalChanges = false;
    sIsEnabled.value = false;
    sIsConnected.value = false;
    sAccountLabel.value = null;

    await _metaBox?.put('enabled', 'false');
    await _metaBox?.delete('accountLabel');
  }

  Future<void> _disableSilentlyForExpiredSupporter() async {
    await _clearLocalSyncState();
    _logger.i(
      'CloudSyncService: Disabled stale cloud sync (no active supporter '
      'entitlement).',
    );
  }

  /// Attempts to connect to the platform cloud provider and persists the
  /// account label when returned. Returns true if connected.
  Future<bool> _connectProvider({required bool interactive}) async {
    if (_provider == null) return false;
    final String? account = await _provider!.connect(interactive: interactive);
    if (account == null) return false;

    sIsConnected.value = true;
    if (account.isNotEmpty) {
      sAccountLabel.value = account;
      await _metaBox?.put('accountLabel', account);
    }
    return true;
  }

  void _showOfflinePendingToast() {
    ToastService.showWarning(
      title: 'Sync Pending (Offline)',
      subtitle:
          'No internet connection. Your data will sync to $providerName '
          'once Wi-Fi or mobile data is available.',
    );
  }

  ToastificationItem _showSyncProgressToast() {
    return ToastService.showSyncProgress(
      title: 'Syncing with $providerName...',
      subtitle: 'Please keep GYMPLY open until sync finishes.',
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_canAutoSync) return;

    if (state == AppLifecycleState.resumed) {
      unawaited(syncNow());
      if (isIOSICloud) {
        // iPadOS / iOS iCloud daemon can take a few seconds after app wake to
        // deliver updated metadata from another device.
        _resumedFollowUpTimer?.cancel();
        _resumedFollowUpTimer = Timer(_iosResumedFollowUpDelay, () {
          unawaited(syncNow());
        });
      }
    } else if (state == AppLifecycleState.paused) {
      _resumedFollowUpTimer?.cancel();
      if (_hasUnsyncedLocalChanges) {
        _debounceTimer?.cancel();
        unawaited(syncNow());
      }
    }
  }

  /// Interactively connects to Google Drive (Android) or iCloud Drive (iOS),
  /// enables automatic sync, and performs an immediate first sync (pulling any
  /// existing cloud backup before ever pushing).
  Future<bool> enableAndConnect() async {
    if (!isPlatformSupported ||
        _provider == null ||
        !_hasVerifiedSupporterAccess) {
      return false;
    }

    sIsSyncing.value = true;
    try {
      final bool connected = await _connectProvider(interactive: true);
      if (!connected) {
        ToastService.showWarning(
          title: '$providerName Unavailable',
          subtitle: isIOSICloud
              ? 'Please sign in to iCloud and enable iCloud Drive in iOS '
                    'Settings.'
              : 'Google sign-in was cancelled or could not be authorized.',
        );
        return false;
      }

      sIsEnabled.value = true;
      await _metaBox?.put('enabled', 'true');

      ToastService.showSuccess(
        title: '$providerName Connected',
        subtitle: 'Syncing your workout backup...',
      );

      sIsSyncing.value = false;
      await syncNow(userInitiated: true);
      return true;
    } on Object catch (e, stack) {
      _logger.e(
        'CloudSyncService: Failed to connect to $providerName',
        error: e,
        stackTrace: stack,
      );
      ToastService.showError(
        title: '$providerName Connection Failed',
        subtitle: '$e',
      );
      return false;
    } finally {
      sIsSyncing.value = false;
    }
  }

  /// Disables automatic cloud sync and signs out on Android.
  /// Never deletes local or remote backup data.
  Future<void> disableAndDisconnect() async {
    await _clearLocalSyncState();

    try {
      await _provider?.disconnect();
    } on Object catch (e) {
      _logger.w('CloudSyncService: Provider disconnect warning: $e');
    }

    ToastService.showSuccess(
      title: 'Cloud Sync Disabled',
      subtitle: 'Your local workouts stay safely on this device.',
    );
  }

  /// Marks local Hive data as updated right now so cloud sync knows this
  /// device holds newer changes than the last synced snapshot.
  ///
  /// - When [syncImmediately] is `false` (default, used by reactive watchers),
  ///   schedules a debounced background push if Cloud Sync is connected.
  /// - When [syncImmediately] is `true` (used after saving a workout or
  ///   restoring a manual `.zip` backup), pushes immediately with progress
  ///   feedback (or an offline reminder).
  /// - Completely silent / no network activity for free users or when Cloud
  ///   Sync is disabled.
  Future<void> markLocalDataUpdated({bool syncImmediately = false}) async {
    if (!isPlatformSupported || _isApplyingCloudRestore) return;

    _localUpdatedAtMs = DateTime.now().millisecondsSinceEpoch;
    _hasUnsyncedLocalChanges = true;
    await _metaBox?.put('localUpdatedAtMs', '$_localUpdatedAtMs');

    if (!_canAutoSync) return;

    _debounceTimer?.cancel();
    if (syncImmediately) {
      await syncNow(showProgressToast: true);
    } else if (sIsConnected.value) {
      _debounceTimer = Timer(_pushDebounce, () {
        unawaited(syncNow());
      });
    }
  }

  /// Runs a smart bidirectional sync check for verified Supporters:
  /// 1. Checks connectivity first (shows an offline reminder when appropriate).
  /// 2. Connects silently (or interactively if [userInitiated] is true).
  /// 3. Reads remote metadata (< 1 KB) first.
  /// 4. If remote is newer OR this device has no local data yet -> pulls &
  ///    restores the cloud backup (an empty device never overwrites cloud).
  /// 5. Otherwise, if local has data and is newer -> pushes snapshot + meta.
  Future<void> syncNow({
    bool userInitiated = false,
    bool showProgressToast = false,
  }) async {
    if (!_canAutoSync || sIsSyncing.value) return;

    if (!sIsOnline.value) {
      if (userInitiated || showProgressToast) {
        _showOfflinePendingToast();
      }
      return;
    }

    sIsSyncing.value = true;
    ToastificationItem? progressToast;
    try {
      // Connect before showing the progress toast so an unauthorized silent
      // check returns cleanly without flashing UI.
      if (!sIsConnected.value) {
        final bool connected = await _connectProvider(
          interactive: userInitiated,
        );
        if (!connected) return;
      }

      if (userInitiated || showProgressToast) {
        progressToast = _showSyncProgressToast();
      }

      final _CloudSyncMeta? remoteMeta = await _readRemoteMeta();
      final bool localHasData = _hasLocalUserData();

      // Safety rule: an empty device NEVER pushes over an existing cloud
      // backup.
      if (remoteMeta != null &&
          (!localHasData || remoteMeta.updatedAtMs > _localUpdatedAtMs)) {
        progressToast ??= _showSyncProgressToast();

        final Uint8List? remoteZip = await _provider!.readFile(_backupFileName);
        if (remoteZip != null && remoteZip.isNotEmpty) {
          _isApplyingCloudRestore = true;
          final bool restored = await backupService.applyCloudRestoreBytes(
            remoteZip,
          );
          _isApplyingCloudRestore = false;

          if (restored) {
            _localUpdatedAtMs = remoteMeta.updatedAtMs;
            _hasUnsyncedLocalChanges = false;
            await _recordSyncSuccess();
            ToastService.dismiss(progressToast);
            progressToast = null;
            ToastService.showSuccess(
              title: 'Synced from $providerName',
              subtitle: 'Your latest workout backup has been restored.',
            );
          }
        }
        return;
      }

      // Push local snapshot if we have local data and it's newer than cloud.
      if (localHasData &&
          (remoteMeta == null ||
              _localUpdatedAtMs > remoteMeta.updatedAtMs ||
              _hasUnsyncedLocalChanges ||
              userInitiated)) {
        progressToast ??= _showSyncProgressToast();

        final Uint8List? snapshot = await backupService
            .createCloudSnapshotBytes();
        if (snapshot == null) return;

        if (_localUpdatedAtMs == 0) {
          _localUpdatedAtMs = DateTime.now().millisecondsSinceEpoch;
          await _metaBox?.put('localUpdatedAtMs', '$_localUpdatedAtMs');
        }

        // Write backup archive FIRST, then metadata SECOND (atomic commit).
        await _provider!.writeFile(_backupFileName, snapshot);
        final _CloudSyncMeta newMeta = _CloudSyncMeta(
          updatedAtMs: _localUpdatedAtMs,
          deviceId: _deviceId,
          schemaVersion: _schemaVersion,
          workoutCount: hiveService.workoutBox.length,
        );
        await _provider!.writeFile(
          _metaFileName,
          Uint8List.fromList(utf8.encode(jsonEncode(newMeta.toJson()))),
        );

        _hasUnsyncedLocalChanges = false;
        await _recordSyncSuccess();
        ToastService.dismiss(progressToast);
        progressToast = null;
        if (userInitiated || showProgressToast) {
          ToastService.showSuccess(
            title: 'Backup Synced',
            subtitle: 'Your latest workout data is saved to $providerName.',
          );
        }
        return;
      }

      await _recordSyncSuccess();
      ToastService.dismiss(progressToast);
      progressToast = null;
      if (userInitiated) {
        ToastService.showSuccess(
          title: 'Already Up to Date',
          subtitle: 'Your device is in sync with $providerName.',
        );
      }
    } on Object catch (e, stack) {
      _isApplyingCloudRestore = false;
      ToastService.dismiss(progressToast);
      progressToast = null;
      _logger.e(
        'CloudSyncService: Sync with $providerName failed',
        error: e,
        stackTrace: stack,
      );
      if (userInitiated || showProgressToast) {
        ToastService.showError(
          title: 'Sync Failed',
          subtitle: 'Could not sync with $providerName: $e',
        );
      }
    } finally {
      ToastService.dismiss(progressToast);
      sIsSyncing.value = false;
    }
  }

  Future<_CloudSyncMeta?> _readRemoteMeta() async {
    final Uint8List? bytes = await _provider!.readFile(_metaFileName);
    if (bytes == null || bytes.isEmpty) return null;
    try {
      final Map<String, dynamic> decoded =
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      return _CloudSyncMeta.fromJson(decoded);
    } on Object catch (e) {
      _logger.w('CloudSyncService: Failed to parse remote metadata: $e');
      return null;
    }
  }

  bool _hasLocalUserData() {
    return hiveService.workoutBox.isNotEmpty ||
        hiveService.routineBox.isNotEmpty ||
        hiveService.bodyMetricsBox.isNotEmpty;
  }

  Future<void> _recordSyncSuccess() async {
    final DateTime now = DateTime.now();
    sLastSyncedAt.value = now;
    await _metaBox?.put('lastSyncedAtMs', '${now.millisecondsSinceEpoch}');
    await _metaBox?.put('localUpdatedAtMs', '$_localUpdatedAtMs');
  }
}

final CloudSyncService cloudSyncService = CloudSyncService();
