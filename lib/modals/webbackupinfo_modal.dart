import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class WebBackupInfoModal extends StatelessWidget {
  const WebBackupInfoModal({super.key});

  static const String _websiteUrl = 'https://www.gymply.org';

  Future<void> _openWebsite() async {
    await launchUrl(
      Uri.parse(_websiteUrl),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // --- FIXED HEADER ---
        Row(
          children: <Widget>[
            const SizedBox(width: 48),
            Expanded(
              child: Text(
                'BACKUP & RESTORE',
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
                  IconUtils.vault,
                  size: 48,
                  color: theme.colorScheme.secondary,
                ),
                const SizedBox(height: 16),
                Text(
                  'Local .zip Backup & Restore is only available in the full '
                  'native GYMPLY. app.\n\n'
                  'The Web version lets you try GYMPLY. directly in your '
                  'browser. For full backups, cloud sync, and native timers, '
                  'download GYMPLY. via Google Play, the Apple App Store, or '
                  'GitHub Releases.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _openWebsite,
                    icon: const Icon(IconUtils.download),
                    label: const Text('GET THE FULL APP'),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _openWebsite,
                  icon: const Icon(IconUtils.link, size: 18),
                  label: const Text(_websiteUrl),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
