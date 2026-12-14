import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:gymply/modals/about_modal.dart';
import 'package:gymply/modals/appsettings_modal.dart';
import 'package:gymply/modals/bodymetrics_modal.dart';
import 'package:gymply/modals/cloudsync_modal.dart';
import 'package:gymply/modals/donation_modal.dart';
import 'package:gymply/modals/restorebackup_modal.dart';
import 'package:gymply/modals/webbackupinfo_modal.dart';
import 'package:gymply/screens/profilescreen/profile_screen.dart';
import 'package:gymply/services/backup_service.dart';
import 'package:gymply/services/build_config.dart';
import 'package:gymply/services/cloudsync_service.dart';
import 'package:gymply/services/debugseed_service.dart';
import 'package:gymply/services/donation_service.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/pwa_service.dart';
import 'package:gymply/services/update_service.dart';
import 'package:gymply/signals/backup_signal.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Main settings menu sheet providing navigation to Nostr Profile, Body
/// Metrics, App Settings, Cloud Sync, manual Backup/Restore, Support/Sponsor
/// options, and About information.
class MenuModal extends SignalWidget {
  /// Creates the [MenuModal].
  const MenuModal({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    // Watch update Signals.
    final bool isChecking = UpdateService().sIsCheckingForUpdate.value;

    // Watch backup/restore Signals.
    final bool isBackingUp = sIsBackingUp.value;
    final bool isRestoring = sIsRestoring.value;

    // Watch supporter & cloud sync status.
    final bool isSupporter = donationService.sIsSupporter.value;
    final bool isCloudEnabled = cloudSyncService.sIsEnabled.value;
    final bool isCloudSyncing = cloudSyncService.sIsSyncing.value;

    // Master processing state to disable all buttons during any activity.
    final bool isAnyProcessing =
        isChecking || isBackingUp || isRestoring || isCloudSyncing;

    final double backupProgress = sProgress.value;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // --- FIXED HEADER ---
        Row(
          children: <Widget>[
            // Empty SizedBox to balance Icon and Text.
            const SizedBox(width: 48),
            Expanded(
              child: Text(
                'SETTINGS MENU',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              onPressed: () {
                // Pop the modal.
                Navigator.pop(context);
              },
              icon: const Icon(IconUtils.close),
            ),
          ],
        ),
        const Divider(),

        // --- SCROLLABLE BODY ---
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // Nostr ListTile.
                ListTile(
                  onTap: () async {
                    // Pop the modal first.
                    Navigator.pop(context);
                    // Push the ProfileScreen.
                    await Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (BuildContext context) {
                          return const ProfileScreen();
                        },
                      ),
                    );
                  },
                  leading: const Icon(IconUtils.incognito),
                  title: const Text('Nostr Profile'),
                  subtitle: const Text('Manage your Nostr settings'),
                  trailing: const Icon(IconUtils.chevronRight),
                ),

                // BodyMetrics ListTile.
                ListTile(
                  onTap: () async {
                    await ModalService.showModal(
                      context: context,
                      child: const BodyMetricsModal(),
                    );
                  },
                  leading: const Icon(IconUtils.body),
                  title: const Text('Body Metrics'),
                  subtitle: const Text('Age, height, weight and more'),
                  trailing: const Icon(IconUtils.chevronRight),
                ),

                // Theme settings ListTile.
                ListTile(
                  onTap: () async {
                    await ModalService.showModal(
                      context: context,
                      child: const AppSettingsModal(),
                    );
                  },
                  leading: const Icon(IconUtils.settings),
                  title: const Text('App Settings'),
                  subtitle: const Text('Set up your GYMPLY experience'),
                  trailing: const Icon(IconUtils.chevronRight),
                ),

                // PWA Install ListTile.
                if (kIsWeb)
                  ListTile(
                    onTap: () {
                      pwaService.promptInstall(context);
                    },
                    leading: const Icon(IconUtils.download),
                    title: const Text('Install GYMPLY to your device'),
                    subtitle: const Text('Add app to your device home screen'),
                    trailing: const Icon(IconUtils.chevronRight),
                  ),

                const Divider(),

                // ProgressIndicator (Conditional).
                if (backupProgress > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: LinearProgressIndicator(value: backupProgress),
                  ),

                // Cloud Sync ListTile (Android: Google Drive, iOS: iCloud).
                if (cloudSyncService.isPlatformSupported)
                  ListTile(
                    onTap: isAnyProcessing
                        ? null
                        : () async {
                            await ModalService.showModal(
                              context: context,
                              child: const CloudSyncModal(),
                            );
                          },
                    leading: isCloudSyncing
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(),
                          )
                        : Icon(
                            isCloudEnabled && isSupporter
                                ? IconUtils.cloudDone
                                : IconUtils.cloud,
                          ),
                    title: Text(
                      'Cloud Sync (${cloudSyncService.providerName})',
                    ),
                    subtitle: Text(
                      !isSupporter
                          ? 'Automatic backup sync'
                          : isCloudEnabled
                          ? 'Active • Syncs automatically'
                          : 'Off • Tap to enable automatic sync',
                    ),
                    trailing: const Icon(IconUtils.chevronRight),
                  ),

                // Backup ListTile.
                ListTile(
                  onTap: isAnyProcessing
                      ? null
                      : () async {
                          if (kIsWeb) {
                            await ModalService.showModal(
                              context: context,
                              child: const WebBackupInfoModal(),
                            );
                            return;
                          }
                          await backupService.backupToLocal();
                        },
                  leading: isBackingUp
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(),
                        )
                      : const Icon(IconUtils.download),
                  title: const Text('Backup Data'),
                  subtitle: const Text('Save or share your backup file'),
                ),

                // Restore ListTile.
                ListTile(
                  onTap: isAnyProcessing
                      ? null
                      : () async {
                          if (kIsWeb) {
                            await ModalService.showModal(
                              context: context,
                              child: const WebBackupInfoModal(),
                            );
                            return;
                          }
                          final Uint8List? bytes = await backupService
                              .pickLocalBackup();
                          if (bytes != null && context.mounted) {
                            final bool confirm = await ModalService.showModal(
                              context: context,
                              child: const RestoreBackupModal(),
                            );
                            if (confirm) {
                              await backupService.applyRestore(bytes);
                            } else {
                              // User cancelled confirmation, reset signal.
                              backupService.cancelRestore();
                            }
                          }
                        },
                  leading: isRestoring
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(),
                        )
                      : const Icon(IconUtils.upload),
                  title: const Text('Restore Data'),
                  subtitle: const Text('Load data from a backup file'),
                ),

                // Support GYMPLY. / Manage Subscription ListTile.
                if (!isSupporter)
                  ListTile(
                    onTap: () async {
                      await ModalService.showModal(
                        context: context,
                        child: const DonationModal(),
                      );
                    },
                    leading: Icon(
                      IconUtils.heart,
                      color: theme.colorScheme.secondary,
                    ),
                    title: const Text('Support GYMPLY.'),
                    subtitle: const Text('Help keep this app free and private'),
                    trailing: const Icon(IconUtils.chevronRight),
                  )
                else if (kIsGithubRelease)
                  ListTile(
                    onTap: () async {
                      await launchUrl(
                        Uri.parse(kGithubSponsorsUrl),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                    leading: Icon(
                      IconUtils.sparkles,
                      color: theme.colorScheme.secondary,
                    ),
                    title: const Text('GitHub Sponsor'),
                    subtitle: const Text('Thank you for supporting GYMPLY.'),
                    trailing: const Icon(IconUtils.chevronRight),
                  )
                else if (!kIsWeb && (Platform.isIOS || Platform.isAndroid))
                  ListTile(
                    onTap: () async {
                      final String subscriptionUrl = Platform.isIOS
                          ? 'https://apps.apple.com/account/subscriptions'
                          : 'https://play.google.com/store/account/'
                                'subscriptions?package=dev.plotsklapps.gymply';
                      await launchUrl(
                        Uri.parse(subscriptionUrl),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                    leading: Icon(
                      IconUtils.sparkles,
                      color: theme.colorScheme.secondary,
                    ),
                    title: const Text('GYMPLY. Supporter'),
                    subtitle: const Text(
                      'Active • Manage or cancel subscription',
                    ),
                    trailing: const Icon(IconUtils.chevronRight),
                  ),

                const Divider(),

                // About GYMPLY ListTile.
                ListTile(
                  onTap: () async {
                    // Close MenuModal first.
                    Navigator.pop(context);
                    // Open AboutModal.
                    await ModalService.showModal(
                      context: context,
                      child: const AboutModal(),
                    );
                  },
                  leading: const Icon(IconUtils.info),
                  title: const Text('About GYMPLY.'),
                  subtitle: Text(
                    !kIsWeb && Platform.isIOS
                        ? 'Source Code, Privacy, Licenses'
                        : 'Source Code, Updates, Privacy, Licenses',
                  ),
                  trailing: const Icon(IconUtils.chevronRight),
                ),

                // Debug-only 2026 mock data controls (stripped automatically
                // from every --release build).
                if (kDebugMode) ...<Widget>[
                  const Divider(),
                  ListTile(
                    onTap: () async {
                      await debugSeedService.seedMock2026Data();
                      if (context.mounted) Navigator.pop(context);
                    },
                    leading: Icon(
                      IconUtils.video,
                      color: theme.colorScheme.secondary,
                    ),
                    title: const Text('Seed 2026 Mock Data (Debug)'),
                    subtitle: const Text(
                      'Loads 50 mock workouts + photos to test Wrapped',
                    ),
                  ),
                  ListTile(
                    onTap: () async {
                      await debugSeedService.clearMock2026Data();
                      if (context.mounted) Navigator.pop(context);
                    },
                    leading: Icon(
                      IconUtils.delete,
                      color: theme.colorScheme.error,
                    ),
                    title: const Text('Clear 2026 Mock Data (Debug)'),
                    subtitle: const Text(
                      'Removes only mock workouts & temp photos',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
