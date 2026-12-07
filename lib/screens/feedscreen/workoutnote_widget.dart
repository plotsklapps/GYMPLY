import 'dart:convert';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:gymply/modals/comment_modal.dart';
import 'package:gymply/modals/reportcontent_modal.dart';
import 'package:gymply/modals/userdetail_modal.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/services/textformat_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ndk/ndk.dart';
import 'package:signals/signals_flutter.dart';

class WorkoutNote extends SignalWidget {
  const WorkoutNote({
    required this.event,
    required this.likes,
    super.key,
    this.metadata,
  });

  final Nip01Event event;
  final Metadata? metadata;
  final Set<String> likes;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    final Map<String, Metadata> metadataMap = nostrService.sFeedMetadata.value;

    // List of people who liked this post.
    final List<(String, Metadata?)> likers = likes.map((String pk) {
      return (pk, metadataMap[pk]);
    }).toList();

    // Parse content.
    Map<String, dynamic> content = <String, dynamic>{};
    try {
      final dynamic decoded = jsonDecode(event.content);
      if (decoded is Map<String, dynamic>) {
        content = decoded;
      }
    } on Object catch (_) {
      return const SizedBox.shrink();
    }

    final String? imageUrl = content['image'] as String?;
    if (imageUrl == null || content['app'] != 'GYMPLY.') {
      return const SizedBox.shrink();
    }

    // Fetch identity.
    final String name =
        metadata?.name ?? 'User ${event.pubKey.substring(0, 8)}';
    final String? avatar = metadata?.picture;

    // Check ownership and reaction state.
    final String? myNpub = nostrService.sNpub.value;
    final String myPubkey = myNpub != null ? Nip19.decode(myNpub) : '';
    final bool isMine = event.pubKey == myPubkey;
    final bool hasLiked = likes.contains(myPubkey);

    final Map<String, Set<String>> commentsMap =
        nostrService.sFeedComments.value;
    final Set<String> commentIds = commentsMap[event.id] ?? <String>{};

    return Card(
      margin: const EdgeInsets.only(bottom: 24),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Header: author info.
          InkWell(
            onTap: () async {
              await ModalService.showModal(
                context: context,
                child: UserDetailModal(
                  likers: <(String, Metadata?)>[(event.pubKey, metadata)],
                ),
              );
            },
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                backgroundImage: isValidHttpUrl(avatar)
                    ? NetworkImage(avatar!)
                    : null,
                child: isValidHttpUrl(avatar)
                    ? null
                    : SvgPicture.asset(
                        'assets/icons/gymplyIcon.svg',
                        width: 40,
                        height: 40,
                        colorFilter: ColorFilter.mode(
                          theme.colorScheme.secondary,
                          BlendMode.srcIn,
                        ),
                      ),
              ),
              title: Text(
                name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                event.createdAt.formatWorkoutDate(),
                style: theme.textTheme.labelSmall,
              ),
              trailing: PopupMenuButton<String>(
                icon: const Icon(IconUtils.more),
                onSelected: (String value) async {
                  if (value == 'delete') {
                    await nostrService.deleteWorkoutNote(event.id);
                  } else if (value == 'report') {
                    if (!context.mounted) return;
                    await ModalService.showModal(
                      context: context,
                      child: ReportContentModal(
                        eventId: event.id,
                        authorPubkey: event.pubKey,
                        authorName: name,
                      ),
                    );
                  } else if (value == 'block') {
                    if (!context.mounted) return;
                    final bool? confirmed = await showDialog<bool>(
                      context: context,
                      builder: (BuildContext dialogContext) {
                        return AlertDialog(
                          title: Text('Block $name?'),
                          content: const Text(
                            'All posts and comments from this user will '
                            'immediately be hidden from your feed. You can '
                            'unblock users anytime in your Nostr Profile.',
                          ),
                          actions: <Widget>[
                            TextButton(
                              onPressed: () {
                                Navigator.pop(dialogContext, false);
                              },
                              child: const Text('CANCEL'),
                            ),
                            FilledButton(
                              onPressed: () {
                                Navigator.pop(dialogContext, true);
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: theme.colorScheme.error,
                                foregroundColor: theme.colorScheme.onError,
                              ),
                              child: const Text('BLOCK USER'),
                            ),
                          ],
                        );
                      },
                    );
                    if (confirmed ?? false) {
                      await nostrService.blockUser(
                        event.pubKey,
                        displayName: name,
                      );
                    }
                  }
                },
                itemBuilder: (BuildContext context) {
                  if (isMine) {
                    return <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            const Text('Delete'),
                            const SizedBox(width: 4),
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: Center(
                                child: Icon(
                                  IconUtils.delete,
                                  color: theme.colorScheme.error,
                                  size: 20,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ];
                  }
                  return <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: 'report',
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          const Text('Report Post'),
                          const SizedBox(width: 12),
                          Icon(
                            IconUtils.flag,
                            color: theme.colorScheme.secondary,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'block',
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Text(
                            'Block User',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                          const SizedBox(width: 12),
                          Icon(
                            IconUtils.block,
                            color: theme.colorScheme.error,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ];
                },
              ),
            ),
          ),

          // Body: Workout Image.
          Image.network(
            imageUrl,
            fit: BoxFit.cover,
            width: double.infinity,
            loadingBuilder:
                (
                  BuildContext context,
                  Widget child,
                  ImageChunkEvent? loadingProgress,
                ) {
                  if (loadingProgress == null) return child;
                  return Container(
                    height: 300,
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: const Center(child: CircularProgressIndicator()),
                  );
                },
            errorBuilder:
                (BuildContext context, Object error, StackTrace? stack) =>
                    Container(
                      height: 200,
                      color: theme.colorScheme.errorContainer,
                      child: const Center(child: Text('Image failed to load')),
                    ),
          ),

          // Footer: Actions.
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
            child: Row(
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(IconUtils.message),
                      onPressed: () async {
                        await ModalService.showModal(
                          context: context,
                          child: CommentModal(
                            event: event,
                            imageUrl: imageUrl,
                            authorMetadata: metadata,
                          ),
                        );
                      },
                    ),
                    if (commentIds.isNotEmpty)
                      Text(
                        '${commentIds.length}',
                        style: theme.textTheme.labelLarge,
                      ),
                  ],
                ),

                const Spacer(),

                // Like button.
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      icon: Icon(
                        hasLiked ? IconUtils.like : IconUtils.heart,
                        color: hasLiked ? theme.colorScheme.secondary : null,
                      ),
                      onPressed: () async {
                        await nostrService.sendLike(event.id);
                      },
                    ),
                    if (likes.isNotEmpty) ...<Widget>[
                      Text(
                        '${likes.length}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: hasLiked ? theme.colorScheme.secondary : null,
                          fontWeight: hasLiked
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: InkWell(
                          onTap: () async {
                            // Show 'likers' modal.
                            await ModalService.showModal(
                              context: context,
                              child: UserDetailModal(likers: likers),
                            );
                          },
                          // Stack of 'likers' avatars.
                          child: SizedBox(
                            height: 24,
                            width:
                                24 +
                                (likers.length > 1
                                        ? (likers.length > 5
                                              ? 4
                                              : likers.length - 1)
                                        : 0) *
                                    14.0,
                            child: Stack(
                              children: List<Widget>.generate(
                                likers.length > 5 ? 5 : likers.length,
                                (int i) {
                                  final String? avatarUrl =
                                      likers[i].$2?.picture;
                                  return Positioned(
                                    left: i * 14.0,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: theme.cardColor,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: CircleAvatar(
                                        radius: 11,
                                        backgroundColor: theme
                                            .colorScheme
                                            .surfaceContainerHighest,
                                        backgroundImage:
                                            isValidHttpUrl(avatarUrl)
                                            ? NetworkImage(avatarUrl!)
                                            : null,
                                        child: isValidHttpUrl(avatarUrl)
                                            ? null
                                            : SvgPicture.asset(
                                                'assets/icons/gymplyIcon.svg',
                                                width: 22,
                                                height: 22,
                                                colorFilter: ColorFilter.mode(
                                                  theme.colorScheme.secondary,
                                                  BlendMode.srcIn,
                                                ),
                                              ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
