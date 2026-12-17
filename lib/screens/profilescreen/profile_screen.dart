import 'package:gymply/modals/following_modal.dart';
import 'package:gymply/modals/importkeys_modal.dart';
import 'package:gymply/models/nostractivity_model.dart';
import 'package:gymply/screens/profilescreen/keycard_widget.dart';
import 'package:gymply/screens/profilescreen/metadataform_widget.dart';
import 'package:gymply/screens/profilescreen/onboarding_widget.dart';
import 'package:gymply/screens/profilescreen/profileheader_widget.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ndk/ndk.dart';
import 'package:signals/signals_flutter.dart';

class ProfileScreen extends SignalWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Watch Nostr keys and metadata from service.
    final String? npub = nostrService.sNpub.value;
    final bool hasNsec = nostrService.sNsec.value;
    final Metadata? metadata = nostrService.sMetadata.value;
    final Set<String> blockedPubkeys = nostrService.sBlockedPubkeys.value;
    final Set<String> followedPubkeys = nostrService.sFollowedPubkeys.value;
    final Map<String, Metadata> feedMetadata = nostrService.sFeedMetadata.value;

    return Scaffold(
      appBar: AppBar(title: const Text('PROFILE'), centerTitle: true),
      body: SingleChildScrollView(
        child: Column(
          children: <Widget>[
            // Banner and Avatar.
            ProfileHeader(metadata: metadata),

            Column(
              children: <Widget>[
                if (npub == null)
                  const NostrOnboarding()
                else
                  _ProfileWidget(
                    npub: npub,
                    hasNsec: hasNsec,
                    metadata: metadata,
                    blockedPubkeys: blockedPubkeys,
                    followedCount: followedPubkeys.length,
                    feedMetadata: feedMetadata,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileWidget extends StatelessWidget {
  const _ProfileWidget({
    required this.npub,
    required this.hasNsec,
    required this.metadata,
    required this.blockedPubkeys,
    required this.followedCount,
    required this.feedMetadata,
  });

  final String npub;
  final bool hasNsec;
  final Metadata? metadata;
  final Set<String> blockedPubkeys;
  final int followedCount;
  final Map<String, Metadata> feedMetadata;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 48),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 40),
          Text(
            'NOSTR PROFILE',
            style: theme.textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const Divider(),

          // If only npub is set, show Card.
          if (!hasNsec)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(
                  children: <Widget>[
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        Icon(IconUtils.eye, color: theme.colorScheme.primary),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Read-only Mode Active',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'You can see the GYMPLY. feed, but you cannot post '
                      'your workouts or react to other users. Import your '
                      'nsec to enable posting.',
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () async {
                              await ModalService.showModal(
                                context: context,
                                child: const ImportKeysModal(),
                              );
                            },
                            icon: const Icon(IconUtils.secretKey),
                            label: const Text('Import Private Key (nsec)'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          // If nsec is set, show MetaDataForm.
          MetaDataForm(metadata: metadata, canSign: hasNsec),
          const SizedBox(height: 16),

          // Compact button to view/manage NIP-02 followed users in a modal
          // sheet so large follow lists never clutter the profile screen.
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(
                IconUtils.people,
                color: theme.colorScheme.secondary,
              ),
              title: Text(
                'Following ($followedCount)',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'View followed Nostr users prioritized in your feed',
              ),
              trailing: const Icon(IconUtils.chevronRight),
              onTap: () async {
                await ModalService.showModal(
                  context: context,
                  child: const FollowingModal(),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'NOSTR KEYS',
            style: theme.textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const Divider(),

          // npub card.
          KeyCard(
            label: 'PUBLIC KEY (npub)',
            keyValue: npub,
            icon: IconUtils.publicKey,
            isSensitive: false,
          ),
          const SizedBox(height: 8),

          // nsec card.
          if (hasNsec)
            KeyCard(
              label: 'PRIVATE KEY (nsec)',
              onFetchValue: nostrService.getNsec,
              icon: IconUtils.secretKey,
              isSensitive: true,
            ),

          const SizedBox(height: 8),

          if (blockedPubkeys.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            Text(
              'BLOCKED USERS',
              style: theme.textTheme.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const Divider(),
            ...blockedPubkeys.map((String pubkey) {
              final Metadata? blockedMeta = feedMetadata[pubkey];
              final String displayName = NostrFeedHelper.displayName(
                pubkey,
                metadata: blockedMeta,
              );
              final String blockedNpub = Nip19.encodePubKey(pubkey);

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    IconUtils.block,
                    color: theme.colorScheme.error,
                  ),
                  title: Text(
                    displayName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    blockedNpub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      await nostrService.unblockUser(
                        pubkey,
                        displayName: displayName,
                      );
                    },
                    child: const Text('UNBLOCK'),
                  ),
                ),
              );
            }),
            const SizedBox(height: 16),
          ],

          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    await nostrService.logout();
                  },
                  icon: const Icon(IconUtils.logout),
                  label: const Text('Logout and delete keys from device'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
        ],
      ),
        ),
      ),
    );
  }
}
