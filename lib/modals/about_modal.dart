import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:gymply/modals/attributions_modal.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/update_service.dart';
import 'package:gymply/signals/backup_signal.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:signals/signals_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class AboutModal extends SignalWidget {
  const AboutModal({super.key});

  static const String _privacyPolicyUrl = 'https://gymply.org/privacy';
  static const String _termsOfServiceUrl = 'https://gymply.org/terms';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isIOS = !kIsWeb && Platform.isIOS;

    // Watch update Signals.
    final bool isChecking = UpdateService().sIsCheckingForUpdate.value;

    // Watch backup/restore Signals.
    final bool isBackingUp = sIsBackingUp.value;
    final bool isRestoring = sIsRestoring.value;

    // Master processing state to disable all buttons during any activity.
    final bool isAnyProcessing = isChecking || isBackingUp || isRestoring;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            // Empty SizedBox to balance Icon and Text.
            const SizedBox(width: 48),
            Expanded(
              child: Text(
                'ABOUT GYMPLY.',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              onPressed: () {
                // Pop and return false.
                Navigator.pop(context, false);
              },
              icon: const Icon(IconUtils.close),
            ),
          ],
        ),
        const Divider(),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(height: 16),

                // App Update ListTile.
                FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder:
                      (
                        BuildContext context,
                        AsyncSnapshot<PackageInfo> snapshot,
                      ) {
                        final String versionDisplay = snapshot.hasData
                            ? '${snapshot.data!.version}+'
                                  '${snapshot.data!.buildNumber}'
                            : 'Checking...';

                        return ListTile(
                          onTap: isIOS || isAnyProcessing
                              ? null
                              : () async {
                                  await UpdateService().checkForUpdates();
                                },
                          leading: isChecking
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(),
                                )
                              : Icon(isIOS ? IconUtils.info : IconUtils.sync),
                          title: Text(
                            isIOS ? 'App Version' : 'Check for Updates',
                          ),
                          subtitle: Text(
                            isIOS
                                ? 'Version $versionDisplay • Updates via '
                                      'App Store'
                                : 'Current Version: $versionDisplay',
                          ),
                          trailing: isIOS
                              ? null
                              : const Icon(IconUtils.chevronRight),
                        );
                      },
                ),

                // GitHub SourceCode ListTile.
                ListTile(
                  onTap: () async {
                    await launchUrl(
                      Uri.parse('https://github.com/plotsklapps/gymply'),
                    );
                  },
                  leading: const Icon(IconUtils.github),
                  title: const Text('Github Repository'),
                  subtitle: const Text('Source code, file issues'),
                  trailing: const Icon(IconUtils.chevronRight),
                ),

                // GitHub ChangeLog ListTile.
                ListTile(
                  onTap: () async {
                    await launchUrl(
                      Uri.parse(
                        'https://github.com/plotsklapps/gymply/blob/master/CHANGELOG.md',
                      ),
                    );
                  },
                  leading: const Icon(IconUtils.codeCompare),
                  title: const Text('Github Changelog'),
                  subtitle: const Text('See changes made in the last version'),
                  trailing: const Icon(IconUtils.chevronRight),
                ),

                // Privacy Policy ListTile.
                ListTile(
                  onTap: () async {
                    await launchUrl(
                      Uri.parse(_privacyPolicyUrl),
                      mode: LaunchMode.externalApplication,
                    );
                  },
                  leading: const Icon(IconUtils.shield),
                  title: const Text('Privacy Policy'),
                  subtitle: const Text('How GYMPLY. keeps your data private'),
                  trailing: const Icon(IconUtils.chevronRight),
                ),

                // Terms of Service ListTile.
                ListTile(
                  onTap: () async {
                    await launchUrl(
                      Uri.parse(_termsOfServiceUrl),
                      mode: LaunchMode.externalApplication,
                    );
                  },
                  leading: const Icon(IconUtils.idCard),
                  title: const Text('Terms of Service'),
                  subtitle: const Text('Terms, subscriptions & disclaimers'),
                  trailing: const Icon(IconUtils.chevronRight),
                ),

                // Licenses ListTile.
                ListTile(
                  onTap: () async {
                    showLicensePage(context: context);
                  },
                  leading: const Icon(IconUtils.copyright),
                  title: const Text('Licenses'),
                  subtitle: const Text('Third party packages used by GYMPLY.'),
                  trailing: const Icon(IconUtils.chevronRight),
                ),

                // Attributions ListTile.
                ListTile(
                  onTap: () async {
                    await ModalService.showModal(
                      context: context,
                      child: const AttributionsModal(),
                    );
                  },
                  leading: const Icon(IconUtils.handshake),
                  title: const Text('Attributions'),
                  subtitle: const Text('Attributions for assets and packages.'),
                  trailing: const Icon(IconUtils.chevronRight),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
