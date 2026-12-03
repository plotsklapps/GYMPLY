import 'package:gymply/modals/donation_modal.dart';
import 'package:gymply/services/cloudsync_service.dart';
import 'package:gymply/services/donation_service.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:gymply/widgets/cloudsync_button.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

/// Modal sheet for configuring automatic Cloud Backup Sync (Apple iCloud Drive
/// on iOS/iPadOS, Google Drive hidden `appDataFolder` on Android).
class CloudSyncModal extends SignalWidget {
  /// Creates the [CloudSyncModal].
  const CloudSyncModal({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isSupporter = donationService.hasVerifiedSupporter;
    final bool isEnabled = cloudSyncService.sIsEnabled.value;
    final bool isConnected = cloudSyncService.sIsConnected.value;
    final bool isSyncing = cloudSyncService.sIsSyncing.value;
    final DateTime? lastSynced = cloudSyncService.sLastSyncedAt.value;
    final String? accountLabel = cloudSyncService.sAccountLabel.value;
    final String provider = cloudSyncService.providerName;
    final String lastSyncedLabel = lastSynced == null
        ? 'Not synced yet'
        : DateFormat('MMM d, HH:mm').format(lastSynced);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // --- FIXED HEADER ---
        Row(
          children: <Widget>[
            const SizedBox(width: 48),
            Expanded(
              child: Text(
                'CLOUD SYNC',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              onPressed: () {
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  isEnabled && isConnected
                      ? IconUtils.cloudDone
                      : IconUtils.cloud,
                  size: 48,
                  color: theme.colorScheme.secondary,
                ),
                const SizedBox(height: 12),
                Text(
                  'Automatically sync your private backup archive to your '
                  'own private $provider storage so your latest workouts are '
                  'ready on all your devices.\n\n'
                  'GYMPLY never stores your data on external servers.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 20),

                if (!isSupporter) ...<Widget>[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withAlpha(80),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.primary.withAlpha(50),
                      ),
                    ),
                    child: Column(
                      children: <Widget>[
                        Text(
                          'Supporter Perk',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Manual .zip Backup & Restore is 100% free forever. '
                          'Automatic $provider Sync is an optional perk for '
                          'active GYMPLY Supporters.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () async {
                        await ModalService.showModal(
                          context: context,
                          child: const DonationModal(),
                        );
                      },
                      icon: const Icon(IconUtils.heart),
                      label: const Text('BECOME A SUPPORTER / RESTORE'),
                    ),
                  ),
                ] else if (!isEnabled || !isConnected) ...<Widget>[
                  CloudSyncConnectButton(
                    isLoading: isSyncing,
                    onPressed: () async {
                      await cloudSyncService.enableAndConnect();
                    },
                  ),
                ] else ...<Widget>[
                  Card(
                    elevation: 0,
                    color: theme.colorScheme.surfaceContainerHighest.withAlpha(
                      100,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListTile(
                      leading: Icon(
                        IconUtils.cloudDone,
                        color: theme.colorScheme.secondary,
                      ),
                      title: Text(
                        accountLabel ?? provider,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text('Last synced: $lastSyncedLabel'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isSyncing
                              ? null
                              : () async {
                                  await cloudSyncService.disableAndDisconnect();
                                },
                          icon: const Icon(IconUtils.cloudOff),
                          label: const Text('DISABLE'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: isSyncing
                              ? null
                              : () async {
                                  await cloudSyncService.syncNow(
                                    userInitiated: true,
                                  );
                                },
                          icon: isSyncing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(IconUtils.sync),
                          label: const Text('SYNC NOW'),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
