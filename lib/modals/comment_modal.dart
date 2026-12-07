import 'package:flutter_svg/flutter_svg.dart';
import 'package:gymply/modals/reportcontent_modal.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/services/textformat_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ndk/ndk.dart';
import 'package:signals/signals_flutter.dart';

class CommentModal extends SignalStatefulWidget {
  const CommentModal({
    required this.event,
    required this.imageUrl,
    required this.authorMetadata,
    super.key,
  });

  final Nip01Event event;
  final String imageUrl;
  final Metadata? authorMetadata;

  @override
  State<CommentModal> createState() {
    return _CommentModalState();
  }
}

class _CommentModalState extends State<CommentModal> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String? _replyToId;
  String? _replyToName;
  String? _replyToPubKey;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    nostrService.startCommentSubscription(widget.event.id);
  }

  @override
  void dispose() {
    nostrService.stopCommentSubscription();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _sendComment() async {
    if (_controller.text.trim().isEmpty || _isSending) return;

    setState(() {
      _isSending = true;
    });

    try {
      await nostrService.sendComment(
        content: _controller.text.trim(),
        rootId: widget.event.id,
        rootAuthorPubKey: widget.event.pubKey,
        replyToId: _replyToId,
        replyToPubKey: _replyToPubKey,
      );

      _controller.clear();
      setState(() {
        _replyToId = null;
        _replyToName = null;
        _replyToPubKey = null;
      });
      _focusNode.unfocus();
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    // Watch Signals.
    final List<Nip01Event> comments = nostrService.sActiveWorkoutComments.value;
    final Map<String, Metadata> metadataMap = nostrService.sFeedMetadata.value;
    final Map<String, Set<String>> reactionsMap =
        nostrService.sFeedReactions.value;

    final String? myNpub = nostrService.sNpub.value;
    final String myPubKey = myNpub != null ? Nip19.decode(myNpub) : '';
    final bool isWorkoutAuthor = widget.event.pubKey == myPubKey;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // --- FIXED HEADER ---
        Row(
          children: <Widget>[
            const SizedBox(width: 48),
            Expanded(
              child: Text(
                'WORKOUT COMMENTS',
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
          child: ListView(
            shrinkWrap: true,
            children: <Widget>[
              // Mini Workout Header
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  backgroundImage:
                      isValidHttpUrl(widget.authorMetadata?.picture)
                      ? NetworkImage(widget.authorMetadata!.picture!)
                      : null,
                  child: isValidHttpUrl(widget.authorMetadata?.picture)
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
                  widget.authorMetadata?.name ?? 'Workout Poster',
                  style: theme.textTheme.bodyLarge,
                ),
                trailing: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    widget.imageUrl,
                    width: 48,
                    height: 48,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const Divider(),

              // No comments yet.
              if (comments.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 32, 16, 16),
                  child: Center(
                    child: Text(
                      'No comments yet. Be the first to comment on this '
                      'workout!',
                      style: TextStyle(color: theme.colorScheme.primary),
                    ),
                  ),
                ),

              // Comments List.
              ...comments.map((Nip01Event comment) {
                final Metadata? meta = metadataMap[comment.pubKey];
                final String commenterName =
                    meta?.name ?? 'User ${comment.pubKey.substring(0, 8)}';
                final bool isCommentAuthor = comment.pubKey == myPubKey;
                final Set<String>? reactions = reactionsMap[comment.id];

                // Check if comment is a reply.
                // Reply is any comment that tags another event as 'reply'.
                // Only indent ONCE for all replies to keep it readable.
                final bool isReply = comment.tags.any((List<String> t) {
                  return t.length >= 4 && t[0] == 'e' && t[3] == 'reply';
                });

                return InkWell(
                  onTap: isWorkoutAuthor
                      ? () {
                          setState(() {
                            _replyToId = comment.id;
                            _replyToName = commenterName;
                            _replyToPubKey = comment.pubKey;
                          });
                          _focusNode.requestFocus();
                        }
                      : null,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: 4,
                      bottom: 4,
                      left: isReply ? 24 : 0,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (isReply)
                          Container(
                            width: 2,
                            height: 32,
                            margin: const EdgeInsets.only(right: 12),
                            color: theme.colorScheme.outlineVariant,
                          ),
                        CircleAvatar(
                          radius: 14,
                          backgroundColor:
                              theme.colorScheme.surfaceContainerHighest,
                          backgroundImage: isValidHttpUrl(meta?.picture)
                              ? NetworkImage(meta!.picture!)
                              : null,
                          child: isValidHttpUrl(meta?.picture)
                              ? null
                              : SvgPicture.asset(
                                  'assets/icons/gymplyIcon.svg',
                                  width: 28,
                                  height: 28,
                                  colorFilter: ColorFilter.mode(
                                    theme.colorScheme.secondary,
                                    BlendMode.srcIn,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Text(
                                        commenterName,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                      if (comment.pubKey == widget.event.pubKey)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 4,
                                          ),
                                          child: Text(
                                            '• AUTHOR',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color:
                                                      theme.colorScheme.primary,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  Text(
                                    comment.createdAt.formatWorkoutDate(),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                comment.content,
                                style: theme.textTheme.bodySmall,
                              ),
                              Row(
                                children: <Widget>[
                                  // Delete ONLY possible if comment Author.
                                  if (isCommentAuthor)
                                    IconButton(
                                      onPressed: () async {
                                        await nostrService.deleteComment(
                                          comment.id,
                                          widget.event.id,
                                        );
                                      },
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      icon: Icon(
                                        IconUtils.delete,
                                        color: theme.colorScheme.error,
                                        size: 14,
                                      ),
                                    ),
                                  // Reply ONLY possible if workout Author.
                                  if (isWorkoutAuthor)
                                    IconButton(
                                      onPressed: () {
                                        setState(() {
                                          _replyToId = comment.id;
                                          _replyToName = commenterName;
                                          _replyToPubKey = comment.pubKey;
                                        });
                                        _focusNode.requestFocus();
                                      },
                                      icon: const Icon(IconUtils.message),
                                    ),
                                  // Like possible for everyone.
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      IconButton(
                                        onPressed: () async {
                                          await nostrService.sendLike(
                                            comment.id,
                                            rootId: widget.event.id,
                                          );
                                        },
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        icon:
                                            reactions?.contains(myPubKey) ??
                                                false
                                            ? const Icon(IconUtils.heart)
                                            : Icon(
                                                IconUtils.like,
                                                color:
                                                    theme.colorScheme.secondary,
                                              ),
                                      ),
                                      if (reactions?.isNotEmpty ?? false)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 4,
                                          ),
                                          child: Text(
                                            '${reactions!.length}',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color:
                                                      reactions.contains(
                                                        myPubKey,
                                                      )
                                                      ? theme
                                                            .colorScheme
                                                            .secondary
                                                      : theme
                                                            .colorScheme
                                                            .primary,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  if (!isCommentAuthor) ...<Widget>[
                                    const Spacer(),
                                    PopupMenuButton<String>(
                                      icon: Icon(
                                        IconUtils.more,
                                        size: 16,
                                        color: theme
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                      padding: EdgeInsets.zero,
                                      onSelected: (String value) async {
                                        if (value == 'report') {
                                          if (!context.mounted) return;
                                          await ModalService.showModal(
                                            context: context,
                                            child: ReportContentModal(
                                              eventId: comment.id,
                                              authorPubkey: comment.pubKey,
                                              authorName: commenterName,
                                              contentLabel: 'comment',
                                            ),
                                          );
                                        } else if (value == 'block') {
                                          await nostrService.blockUser(
                                            comment.pubKey,
                                            displayName: commenterName,
                                          );
                                        }
                                      },
                                      itemBuilder: (BuildContext context) {
                                        return <PopupMenuEntry<String>>[
                                          PopupMenuItem<String>(
                                            value: 'report',
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: <Widget>[
                                                const Text('Report Comment'),
                                                const SizedBox(width: 12),
                                                Icon(
                                                  IconUtils.flag,
                                                  color: theme
                                                      .colorScheme
                                                      .secondary,
                                                  size: 18,
                                                ),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem<String>(
                                            value: 'block',
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: <Widget>[
                                                Text(
                                                  'Block User',
                                                  style: TextStyle(
                                                    color:
                                                        theme.colorScheme.error,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Icon(
                                                  IconUtils.block,
                                                  color:
                                                      theme.colorScheme.error,
                                                  size: 18,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ];
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),

        const Divider(),

        // --- FIXED FOOTER ---
        if (_replyToName != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            color: theme.colorScheme.surfaceContainerHighest,
            child: Row(
              children: <Widget>[
                Text(
                  'Replying to @$_replyToName',
                  style: theme.textTheme.labelSmall,
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _replyToId = null;
                      _replyToName = null;
                      _replyToPubKey = null;
                    });
                  },
                  child: const Icon(IconUtils.reset),
                ),
              ],
            ),
          ),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                maxLength: 140,
                style: theme.textTheme.bodyMedium,
                decoration: const InputDecoration(
                  hintText: 'Flex your thoughts...',
                  border: InputBorder.none,
                  // Custom counter.
                  counterText: '',
                ),
                onChanged: (String value) {
                  setState(() {});
                },
              ),
            ),
            Column(
              children: <Widget>[
                Text(
                  '${_controller.text.length}/140',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: _controller.text.length >= 140
                        ? Colors.red
                        : Colors.grey,
                  ),
                ),
                IconButton(
                  onPressed: _controller.text.trim().isEmpty || _isSending
                      ? null
                      : _sendComment,
                  icon: // Prevent spamming send button.
                  _isSending
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(),
                        )
                      : Icon(
                          IconUtils.send,
                          color: _controller.text.trim().isEmpty
                              ? Colors.grey
                              : theme.colorScheme.primary,
                        ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
