import 'dart:async';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:gymply/services/bodymetrics_service.dart';
import 'package:gymply/services/cloudsync_service.dart';
import 'package:gymply/services/donation_service.dart';
import 'package:gymply/services/hive_service.dart';
import 'package:gymply/services/routine_service.dart';
import 'package:gymply/services/settings_service.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/signals/backup_signal.dart';
import 'package:intl/intl.dart';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Handles manual `.zip` Backup & Restore (free for all users) and background
/// Cloud Sync snapshot creation / restoration (Supporter perk).
///
/// Only ever touches the 4 user-data Hive boxes (`workouts`, `routines`,
/// `settings`, `bodymetrics`) and `workout_images/`. Device-local boxes
/// (`cloud_sync_meta`, `ios_interval_state`) remain open and untouched.
class BackupService {
  // Singleton pattern.
  factory BackupService() {
    return _instance;
  }

  BackupService._internal();
  static final BackupService _instance = BackupService._internal();

  final Logger _logger = Logger();
  static const String _imageSubDir = 'workout_images';
  static const Set<String> _syncedHiveFiles = <String>{
    'workouts.hive',
    'routines.hive',
    'settings.hive',
    'bodymetrics.hive',
  };

  /// Encodes only the 4 user-data Hive files and workout images into a ZIP.
  /// Device-local boxes (`cloud_sync_meta`, `ios_interval_state`) are excluded.
  Future<Uint8List> _encodeUserBackupZip(String baseDir) async {
    final Archive archive = Archive();

    for (final String filename in _syncedHiveFiles) {
      final File file = File(path.join(baseDir, filename));
      if (file.existsSync()) {
        final Uint8List bytes = await file.readAsBytes();
        archive.addFile(ArchiveFile(filename, bytes.length, bytes));
      }
    }

    final Directory imageDir = Directory(path.join(baseDir, _imageSubDir));
    if (imageDir.existsSync()) {
      for (final FileSystemEntity entity in imageDir.listSync()) {
        if (entity is File) {
          final String zipPath = '$_imageSubDir/${path.basename(entity.path)}';
          final Uint8List bytes = await entity.readAsBytes();
          archive.addFile(ArchiveFile(zipPath, bytes.length, bytes));
        }
      }
    }

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Replaces only the 4 user-data Hive files and workout images from a ZIP,
  /// leaving device-local boxes (`cloud_sync_meta`, `ios_interval_state`) open
  /// and untouched.
  Future<void> _replaceUserDataFromZip(Uint8List zipBytes) async {
    await hiveService.closeUserBoxes();

    final Directory appDocDir = await getApplicationDocumentsDirectory();
    final String baseDir = appDocDir.path;

    for (final String filename in _syncedHiveFiles) {
      final File hiveFile = File(path.join(baseDir, filename));
      if (hiveFile.existsSync()) {
        await hiveFile.delete();
      }
      final File lockFile = File(
        path.join(baseDir, filename.replaceAll('.hive', '.lock')),
      );
      if (lockFile.existsSync()) {
        await lockFile.delete();
      }
    }

    final Directory imageDir = Directory(path.join(baseDir, _imageSubDir));
    if (imageDir.existsSync()) {
      await imageDir.delete(recursive: true);
    }

    final Archive archive = ZipDecoder().decodeBytes(zipBytes);
    for (final ArchiveFile file in archive) {
      if (!file.isFile) continue;
      final String baseName = path.basename(file.name);
      final bool isAllowedHive = _syncedHiveFiles.contains(baseName);
      final bool isAllowedImage = file.name.startsWith('$_imageSubDir/');
      if (!isAllowedHive && !isAllowedImage) continue;

      final List<int> data = file.content as List<int>;
      final String outPath = path.join(baseDir, file.name);
      File(outPath)
        ..createSync(recursive: true)
        ..writeAsBytesSync(data);
    }
  }

  /// Reopens the 4 user-data boxes and re-initializes dependent services.
  /// When [syncSupporterEntitlement] is true (after any restore), keeps the
  /// device's real store entitlement instead of whatever `isSupporter` flag
  /// was stored inside the restored `settings.hive`.
  Future<void> _reinitializeUserServices({
    required bool syncSupporterEntitlement,
  }) async {
    await hiveService.init();
    await workoutService.init();
    await routineService.init();
    settingsService.init();
    bodyMetricsService.init();

    if (syncSupporterEntitlement) {
      await settingsService.completeOnboarding();
      final bool isSupporter = donationService.sIsSupporter.value;
      await settingsService.updateIsSupporter(value: isSupporter);
      if (isSupporter) {
        settingsService.loadSettings();
      } else {
        settingsService.verifySupporterPerks();
      }
    }
  }

  /// Generates a ZIP snapshot of core Hive boxes and workout images without
  /// closing Hive, safe for automatic background cloud sync.
  Future<Uint8List?> createCloudSnapshotBytes() async {
    if (kIsWeb) return null;

    try {
      await Future.wait<void>(<Future<void>>[
        hiveService.workoutBox.flush(),
        hiveService.routineBox.flush(),
        hiveService.settingsBox.flush(),
        hiveService.bodyMetricsBox.flush(),
      ]);

      final Directory appDocDir = await getApplicationDocumentsDirectory();
      return await _encodeUserBackupZip(appDocDir.path);
    } on Object catch (e, stack) {
      _logger.e(
        'BackupService: Cloud snapshot generation failed',
        error: e,
        stackTrace: stack,
      );
      return null;
    }
  }

  /// Restores a cloud backup ZIP while keeping device-local Hive boxes
  /// (such as cloud_sync_meta and ios_interval_state) and this device's real
  /// store entitlement intact.
  Future<bool> applyCloudRestoreBytes(Uint8List zipBytes) async {
    if (kIsWeb) return false;

    sIsRestoring.value = true;
    try {
      await _replaceUserDataFromZip(zipBytes);
      _logger.i('BackupService: Cloud restore extracted cleanly.');
      return true;
    } on Object catch (e, stack) {
      _logger.e(
        'BackupService: Cloud restore failed',
        error: e,
        stackTrace: stack,
      );
      return false;
    } finally {
      try {
        await _reinitializeUserServices(syncSupporterEntitlement: true);
      } on Object catch (e, stack) {
        _logger.e(
          'BackupService: Failed to re-init services after cloud restore',
          error: e,
          stackTrace: stack,
        );
      }
      sIsRestoring.value = false;
      sProgress.value = 0;
    }
  }

  // Generate ZIP bytes of user Hive data and images.
  Future<Uint8List?> _generateZIPBackup() async {
    try {
      if (kIsWeb) {
        final Archive archive = Archive();
        final List<int> zipBytes = ZipEncoder().encode(archive);
        return Uint8List.fromList(zipBytes);
      }

      // Close only the 4 user-data boxes to flush cleanly without disturbing
      // device-local boxes (`cloud_sync_meta`, `ios_interval_state`).
      await hiveService.closeUserBoxes();

      final Directory appDocDir = await getApplicationDocumentsDirectory();
      return await _encodeUserBackupZip(appDocDir.path);
    } on Object catch (e) {
      // Log error.
      _logger.e('BackupService: ZIP generation failed: $e');

      // Show toast to user.
      ToastService.showError(title: 'ZIP Generation Failed', subtitle: '$e');

      return null;
    }
  }

  /// Exports the 4 user-data Hive boxes and workout images to a `.zip` file
  /// and opens the native OS share sheet.
  Future<void> backupToLocal() async {
    sIsBackingUp.value = true;
    sProgress.value = 0;

    try {
      final Uint8List? zipBytes = await _generateZIPBackup();

      if (zipBytes == null) throw Exception('Failed to create ZIP archive.');

      final String timestamp = DateFormat('yyyyMMdd').format(DateTime.now());
      final String fileName = 'GYMPLY_$timestamp.zip';

      if (kIsWeb) {
        await SharePlus.instance.share(
          ShareParams(
            files: <XFile>[
              XFile.fromData(
                zipBytes,
                name: fileName,
                mimeType: 'application/zip',
              ),
            ],
            subject: 'GYMPLY Backup $timestamp',
          ),
        );

        ToastService.showSuccess(
          title: 'Backup Exported',
          subtitle: 'Your backup file is ready.',
        );
        return;
      }

      final Directory tempDir = await getTemporaryDirectory();
      final String filePath = path.join(tempDir.path, fileName);

      final File zipFile = File(filePath);

      // Create zipfile from zipbytes.
      await zipFile.writeAsBytes(zipBytes);

      // Log success.
      _logger.i(
        'BackupService: ZIP created at $filePath. Opening share sheet...',
      );

      // Open share sheet.
      final ShareResult result = await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(filePath)],
          subject: 'GYMPLY Backup $timestamp',
        ),
      );

      if (result.status == ShareResultStatus.success) {
        // Log success.
        _logger.i('BackupService: Local backup shared successfully.');

        // Show toast to user.
        ToastService.showSuccess(
          title: 'Backup Exported',
          subtitle: 'Your backup was successfully shared/saved.',
        );
      } else {
        // Log warning.
        _logger.w('BackupService: Sharing was cancelled or failed.');
      }

      // Safeguard to only delete if zipfile exists.
      if (zipFile.existsSync()) {
        await zipFile.delete();
        _logger.d('BackupService: Temporary backup file deleted.');
      }
    } on Object catch (e) {
      // Log error.
      _logger.e('BackupService: Local backup failed: $e');

      // Show toast to user.
      ToastService.showError(title: 'Backup Failed', subtitle: '$e');
    } finally {
      if (!kIsWeb) {
        try {
          await _reinitializeUserServices(syncSupporterEntitlement: false);
        } on Object catch (e) {
          // Log error.
          _logger.e('BackupService: Failed to re-initialize services: $e');
        }
      }

      // Reset Signals.
      sIsBackingUp.value = false;
      sProgress.value = 0;
    }
  }

  /// Opens the OS file picker restricted to `.zip` archives and returns the
  /// selected archive bytes, or `null` if cancelled.
  Future<Uint8List?> pickLocalBackup() async {
    sIsRestoring.value = true;
    sProgress.value = 0;

    try {
      // Restrict picking ONLY ZIP files.
      final List<PlatformFile> files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['zip'],
      );

      if (files.isEmpty) {
        sIsRestoring.value = false;
        return null;
      }

      // Read ZIP file into bytes.
      return await files.single.readAsBytes();
    } on Object catch (e) {
      // Log error.
      _logger.e('BackupService: Local pick failed: $e');

      // Show toast to user.
      ToastService.showError(title: 'Restore Failed', subtitle: '$e');

      // Reset Signal.
      sIsRestoring.value = false;

      return null;
    }
  }

  /// Restores user data and workout images from a user-selected `.zip` archive,
  /// preserves this device's real store entitlement, and marks local data as
  /// updated so Cloud Sync will not overwrite the manually restored backup.
  Future<void> applyRestore(Uint8List zipBytes) async {
    sIsRestoring.value = true;
    bool restoreSucceeded = false;

    try {
      if (!kIsWeb) {
        await _replaceUserDataFromZip(zipBytes);
      }
      restoreSucceeded = true;

      // Log success.
      _logger.i('BackupService: Restore complete.');

      // Show toast to user.
      ToastService.showSuccess(
        title: 'Restore Successful',
        subtitle: 'Your data and images have been restored.',
      );
    } on Object catch (e) {
      // Log error.
      _logger.e('BackupService: Apply restore failed: $e');

      // Show toast to user.
      ToastService.showError(title: 'Restore Failed', subtitle: '$e');
    } finally {
      if (!kIsWeb) {
        try {
          await _reinitializeUserServices(syncSupporterEntitlement: true);
          if (restoreSucceeded) {
            unawaited(
              cloudSyncService.markLocalDataUpdated(syncImmediately: true),
            );
          }
        } on Object catch (e) {
          // Log error.
          _logger.e(
            'BackupService: Failed to re-initialize services after restore: $e',
          );
        }
      }

      // Reset Signals.
      sIsRestoring.value = false;
      sProgress.value = 0;
    }
  }

  void cancelRestore() {
    sIsRestoring.value = false;
    sProgress.value = 0;
  }
}

// Globalize BackupService.
final BackupService backupService = BackupService();
