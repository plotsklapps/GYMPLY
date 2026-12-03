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
/// (`cloud_sync_meta`, `ios_interval_state`) always remain open and untouched.
class BackupService {
  /// Returns the singleton [BackupService] instance.
  factory BackupService() => _instance;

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

  /// Encodes the 4 user-data Hive files and workout images into a ZIP archive.
  ///
  /// Shared by both live cloud snapshots ([createCloudSnapshotBytes]) and
  /// manual exports ([backupToLocal]). Device-local boxes are never included.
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

  /// Replaces the 4 user-data Hive files and workout images from [zipBytes],
  /// leaving device-local boxes (`cloud_sync_meta`, `ios_interval_state`) open
  /// and untouched.
  ///
  /// Shared by both cloud restores ([applyCloudRestoreBytes]) and manual
  /// restores ([applyRestore]).
  Future<void> _replaceUserDataFromZip(Uint8List zipBytes) async {
    await hiveService.closeUserBoxes();

    final Directory appDocDir = await getApplicationDocumentsDirectory();
    final String baseDir = appDocDir.path;

    // Remove existing user Hive data and lock files before extracting.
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

    // Extract only allowlisted Hive files and workout images to prevent
    // untrusted archives from overwriting device-local state.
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

  /// Reopens the 4 user-data boxes and reloads all dependent services.
  ///
  /// When [syncSupporterEntitlement] is `true` (after any restore), preserves
  /// this device's real store entitlement rather than adopting whatever
  /// `isSupporter` flag happened to be saved inside the restored backup.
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

  /// Generates a ZIP snapshot of the 4 user Hive boxes and workout images
  /// without closing Hive, safe for automatic background Cloud Sync.
  Future<Uint8List?> createCloudSnapshotBytes() async {
    if (kIsWeb) return null;

    try {
      // Flush pending writes to disk so the snapshot captures latest edits.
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

  /// Restores a Cloud Sync ZIP archive while keeping device-local Hive boxes
  /// (`cloud_sync_meta`, `ios_interval_state`) and this device's real store
  /// entitlement intact.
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

  /// Exports the 4 user-data Hive boxes and workout images to a `.zip` file
  /// and opens the native OS share sheet.
  Future<void> backupToLocal() async {
    sIsBackingUp.value = true;
    sProgress.value = 0;

    try {
      final Uint8List zipBytes;
      if (kIsWeb) {
        zipBytes = Uint8List.fromList(ZipEncoder().encode(Archive()));
      } else {
        // Close only the 4 user-data boxes to flush cleanly without disturbing
        // device-local boxes (`cloud_sync_meta`, `ios_interval_state`).
        await hiveService.closeUserBoxes();
        final Directory appDocDir = await getApplicationDocumentsDirectory();
        zipBytes = await _encodeUserBackupZip(appDocDir.path);
      }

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

      // Write ZIP to a temporary file so the OS share sheet can attach it.
      final Directory tempDir = await getTemporaryDirectory();
      final String filePath = path.join(tempDir.path, fileName);
      final File zipFile = File(filePath);
      await zipFile.writeAsBytes(zipBytes);

      _logger.i(
        'BackupService: ZIP created at $filePath. Opening share sheet...',
      );

      final ShareResult result = await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(filePath)],
          subject: 'GYMPLY Backup $timestamp',
        ),
      );

      if (result.status == ShareResultStatus.success) {
        _logger.i('BackupService: Local backup shared successfully.');
        ToastService.showSuccess(
          title: 'Backup Exported',
          subtitle: 'Your backup was successfully shared/saved.',
        );
      } else {
        _logger.w('BackupService: Sharing was cancelled or failed.');
      }

      // Clean up temporary export file once sharing finishes.
      if (zipFile.existsSync()) {
        await zipFile.delete();
        _logger.d('BackupService: Temporary backup file deleted.');
      }
    } on Object catch (e) {
      _logger.e('BackupService: Local backup failed: $e');
      ToastService.showError(title: 'Backup Failed', subtitle: '$e');
    } finally {
      if (!kIsWeb) {
        try {
          await _reinitializeUserServices(syncSupporterEntitlement: false);
        } on Object catch (e) {
          _logger.e('BackupService: Failed to re-initialize services: $e');
        }
      }
      sIsBackingUp.value = false;
      sProgress.value = 0;
    }
  }

  /// Opens the OS file picker restricted to `.zip` archives and returns the
  /// selected archive bytes, or `null` if cancelled or failed.
  Future<Uint8List?> pickLocalBackup() async {
    sIsRestoring.value = true;
    sProgress.value = 0;

    try {
      final List<PlatformFile> files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['zip'],
      );

      if (files.isEmpty) {
        sIsRestoring.value = false;
        return null;
      }

      return await files.single.readAsBytes();
    } on Object catch (e) {
      _logger.e('BackupService: Local pick failed: $e');
      ToastService.showError(title: 'Restore Failed', subtitle: '$e');
      sIsRestoring.value = false;
      return null;
    }
  }

  /// Restores user data and workout images from a user-selected `.zip` archive,
  /// preserves this device's real store entitlement, and marks local data as
  /// updated so Cloud Sync will push the restored backup instead of overwriting
  /// it with older cloud data.
  Future<void> applyRestore(Uint8List zipBytes) async {
    sIsRestoring.value = true;
    bool restoreSucceeded = false;

    try {
      if (!kIsWeb) {
        await _replaceUserDataFromZip(zipBytes);
      }
      restoreSucceeded = true;

      _logger.i('BackupService: Restore complete.');
      ToastService.showSuccess(
        title: 'Restore Successful',
        subtitle: 'Your data and images have been restored.',
      );
    } on Object catch (e) {
      _logger.e('BackupService: Apply restore failed: $e');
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
          _logger.e(
            'BackupService: Failed to re-initialize services after restore: $e',
          );
        }
      }
      sIsRestoring.value = false;
      sProgress.value = 0;
    }
  }

  /// Resets restore UI state when the user cancels the restore confirmation.
  void cancelRestore() {
    sIsRestoring.value = false;
    sProgress.value = 0;
  }
}

/// Global singleton instance of [BackupService].
final BackupService backupService = BackupService();
