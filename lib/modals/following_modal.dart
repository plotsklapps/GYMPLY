import 'dart:async';

import 'package:gymply/modals/userdetail_modal.dart';
import 'package:gymply/models/nostractivity_model.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:gymply/widgets/nostravatar_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ndk/ndk.dart';
import 'package:signals/signals_flutter.dart';

/// Modal sheet displaying the signed-in user's NIP-02 (`kind 3`) followed
/// accounts with lazy metadata loading, search filtering, and quick unfollow.
class FollowingModal extends SignalStatefulWidget {
  /// Creates the [FollowingModal].
  const FollowingModal({super.key});

  @override
  State<FollowingModal> createState() {
    return _FollowingModalState();
  }
}

class _FollowingModalState extends State<FollowingModal> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<String> followedPubkeys = nostrService.sFollowedPubkeys.value
        .toList();
    final Map<String, Metadata> metadataMap = nostrService.sFeedMetadata.value;
    final Set<String> busyPubkeys = nostrService.sFollowBusyPubkeys.value;
    final bool hasNsec = nostrService.sNsec.value;

    final String cleanQuery = _query.trim().toLowerCase();
    final List<String> visiblePubkeys = cleanQuery.isEmpty
        ? followedPubkeys
        : followedPubkeys.where((String pubkey) {
            final Metadata? meta = metadataMap[pubkey];
            final String name = (meta?.name ?? '').toLowerCase();
            final String displayName = (meta?.displayName ?? '').toLowerCase();
            final String nip05 = (meta?.nip05 ?? '').toLowerCase();
            final String npub = Nip19.encodePubKey(pubkey).toLowerCase();
            return name.contains(cleanQuery) ||
                displayName.contains(cleanQuery) ||
                nip05.contains(cleanQuery) ||
                npub.contains(cleanQuery);
          }).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // Fixed Header.
        Row(
          children: <Widget>[
            const SizedBox(width: 48),
            Expanded(
              child: Text(
                'FOLLOWING (${followedPubkeys.length})',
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

        // Compact search bar for longer follow lists.
        if (followedPubkeys.length > 5) ...<Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: TextField(
              controller: _searchController,
              onChanged: (String value) {
                setState(() {
                  _query = value;
                });
              },
              decoration: InputDecoration(
                hintText: 'Search followed users...',
                prefixIcon: const Icon(IconUtils.search),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _query = '';
                          });
                        },
                        icon: const Icon(IconUtils.close, size: 18),
                      )
                    : null,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        ],

        // Scrollable lazy list.
        if (followedPubkeys.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(IconUtils.people, size: 40, color: Colors.grey),
                SizedBox(height: 12),
                Text('You are not following anyone yet.'),
                SizedBox(height: 4),
                Text(
                  'Follow users from the GYMPLY. feed to see their workouts '
                  'first.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          )
        else if (visiblePubkeys.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Text('No matching users found.'),
          )
        else
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: visiblePubkeys.length,
              itemBuilder: (BuildContext context, int index) {
                final String pubkey = visiblePubkeys[index];
                final Metadata? meta = metadataMap[pubkey];

                // Lazily resolve profile metadata only when this row enters
                // the viewport so 500+ follows never flood relays.
                if (meta == null) {
                  unawaited(nostrService.resolveMetadataIfNeeded(pubkey));
                }

                final String name = NostrFeedHelper.displayName(
                  pubkey,
                  metadata: meta,
                );
                final String? avatar = meta?.picture;
                final String subtitle = (meta?.nip05?.isNotEmpty ?? false)
                    ? meta!.nip05!
                    : Nip19.encodePubKey(pubkey);
                final bool isBusy = busyPubkeys.contains(pubkey);

                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    onTap: () async {
                      await ModalService.showModal(
                        context: context,
                        child: UserDetailModal(
                          likers: <(String, Metadata?)>[(pubkey, meta)],
                        ),
                      );
                    },
                    leading: NostrAvatar(avatarUrl: avatar),
                    title: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall,
                    ),
                    trailing: hasNsec
                        ? (isBusy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : TextButton(
                                  onPressed: () async {
                                    await nostrService.unfollowUser(
                                      pubkey,
                                      displayName: name,
                                    );
                                  },
                                  child: const Text('UNFOLLOW'),
                                ))
                        : null,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
