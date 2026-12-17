import 'dart:async';

import 'package:gymply/modals/comment_modal.dart';
import 'package:gymply/modals/userdetail_modal.dart';
import 'package:gymply/models/nostractivity_model.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/services/textformat_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:gymply/widgets/nostravatar_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ndk/ndk.dart';
import 'package:signals/signals_flutter.dart';

/// Modal sheet displaying unread GYMPLY-relevant Nostr activity (new
/// followers, likes on your workouts, and replies on your workouts).
///
/// Tapping any entry opens the corresponding [UserDetailModal] or
/// [CommentModal] on top of this sheet so the user can handle multiple items
/// before dismissing the activity sheet.
class ActivityModal extends SignalWidget {
  /// Creates the [ActivityModal].
  const ActivityModal({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<NostrActivityItem> items = nostrService.sUnreadActivity.value;
    final Map<String, Metadata> metadataMap = nostrService.sFeedMetadata.value;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // Fixed Header.
        Row(
          children: <Widget>[
            const SizedBox(width: 48),
            Expanded(
              child: Text(
                'ACTIVITY (${items.length})',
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

        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Text('No new activity.'),
          )
        else
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: items.length,
              itemBuilder: (BuildContext context, int index) {
                final NostrActivityItem item = items[index];
                return _ActivityTile(item: item, metadataMap: metadataMap);
              },
            ),
          ),
      ],
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.item, required this.metadataMap});

  final NostrActivityItem item;
  final Map<String, Metadata> metadataMap;

  String _nameFor(String pubkey) {
    final Metadata? meta = metadataMap[pubkey];
    if (meta == null) {
      unawaited(nostrService.resolveMetadataIfNeeded(pubkey));
    }
    return NostrFeedHelper.displayName(pubkey, metadata: meta);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String primaryName = _nameFor(item.actorPubkey);
    final Metadata? primaryMeta = metadataMap[item.actorPubkey];
    final String timestamp = item.createdAt.formatWorkoutDate();

    switch (item.type) {
      case NostrActivityType.follower:
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () async {
              await ModalService.showModal(
                context: context,
                child: UserDetailModal(
                  likers: <(String, Metadata?)>[
                    (item.actorPubkey, primaryMeta),
                  ],
                ),
              );
            },
            leading: NostrAvatar(avatarUrl: primaryMeta?.picture),
            title: Text(
              '$primaryName started following you',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(timestamp, style: theme.textTheme.labelSmall),
            trailing: Icon(
              IconUtils.userAdd,
              color: theme.colorScheme.secondary,
              size: 20,
            ),
          ),
        );

      case NostrActivityType.likes:
        final int totalLikers = item.actorPubkeys.length;
        final String title = totalLikers <= 1
            ? '$primaryName liked your workout'
            : totalLikers == 2
            ? '$primaryName & 1 other liked your workout'
            : '$primaryName & ${totalLikers - 1} others liked your workout';

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () async {
              final List<(String, Metadata?)> likers = item.actorPubkeys
                  .map((String pk) => (pk, metadataMap[pk]))
                  .toList();
              await ModalService.showModal(
                context: context,
                child: UserDetailModal(likers: likers),
              );
            },
            leading: _WorkoutThumbnail(
              imageUrl: item.workoutImageUrl,
              theme: theme,
            ),
            title: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(timestamp, style: theme.textTheme.labelSmall),
            trailing: Icon(
              IconUtils.like,
              color: theme.colorScheme.secondary,
              size: 20,
            ),
          ),
        );

      case NostrActivityType.comment:
      case NostrActivityType.reply:
        final String commentPreview = item.commentText ?? '';
        final bool isReply = item.type == NostrActivityType.reply;
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () async {
              if (item.workoutEvent != null && item.workoutImageUrl != null) {
                final String workoutAuthorPk = item.workoutEvent!.pubKey;
                final Metadata? workoutAuthorMeta =
                    metadataMap[workoutAuthorPk] ??
                    (workoutAuthorPk == nostrService.currentPubkeyHex
                        ? nostrService.sMetadata.value
                        : null);
                await ModalService.showModal(
                  context: context,
                  child: CommentModal(
                    event: item.workoutEvent!,
                    imageUrl: item.workoutImageUrl!,
                    authorMetadata: workoutAuthorMeta,
                    initialReplyToId: item.sourceEventIds.isNotEmpty
                        ? item.sourceEventIds.first
                        : null,
                    initialReplyToName: primaryName,
                    initialReplyToPubKey: item.actorPubkey,
                  ),
                );
              } else {
                await ModalService.showModal(
                  context: context,
                  child: UserDetailModal(
                    likers: <(String, Metadata?)>[
                      (item.actorPubkey, primaryMeta),
                    ],
                  ),
                );
              }
            },
            leading: _WorkoutThumbnail(
              imageUrl: item.workoutImageUrl,
              theme: theme,
            ),
            title: Text(
              isReply
                  ? '$primaryName replied to you'
                  : '$primaryName commented',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (commentPreview.isNotEmpty)
                  Text(
                    commentPreview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                Text(timestamp, style: theme.textTheme.labelSmall),
              ],
            ),
            trailing: Icon(
              IconUtils.message,
              color: theme.colorScheme.secondary,
              size: 20,
            ),
          ),
        );
    }
  }
}

class _WorkoutThumbnail extends StatelessWidget {
  const _WorkoutThumbnail({required this.imageUrl, required this.theme});

  final String? imageUrl;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    if (!isValidHttpUrl(imageUrl)) {
      return CircleAvatar(
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        child: Icon(
          IconUtils.dumbbell,
          color: theme.colorScheme.secondary,
          size: 20,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        imageUrl!,
        width: 44,
        height: 44,
        fit: BoxFit.cover,
        errorBuilder: (BuildContext context, Object error, StackTrace? stack) {
          return Container(
            width: 44,
            height: 44,
            color: theme.colorScheme.surfaceContainerHighest,
            child: Icon(
              IconUtils.dumbbell,
              color: theme.colorScheme.secondary,
              size: 20,
            ),
          );
        },
      ),
    );
  }
}
