import 'package:gymply/modals/reportcontent_modal.dart';
import 'package:gymply/models/nostractivity_model.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:gymply/widgets/nostravatar_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ndk/ndk.dart';
import 'package:signals/signals_flutter.dart';

class CommentModal extends SignalStatefulWidget {
  const CommentModal({
    required this.event,
    required this.imageUrl,
    required this.authorMetadata,
    this.initialReplyToId,
    this.initialReplyToName,
    this.initialReplyToPubKey,
    super.key,
  });

  final Nip01Event event;
  final String imageUrl;
  final Metadata? authorMetadata;
  final String? initialReplyToId;
  final String? initialReplyToName;
  final String? initialReplyToPubKey;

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
    _replyToId = widget.initialReplyToId;
    _replyToName = widget.initialReplyToName;
    _replyToPubKey = widget.initialReplyToPubKey;
    nostrService.startCommentSubscription(widget.event.id);
    if (_replyToId != null && nostrService.sNsec.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _focusNode.requestFocus();
        }
      });
    }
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

    final bool hasNsec = nostrService.sNsec.value;
    final String myPubKey = nostrService.currentPubkeyHex;
    final List<ThreadedComment> threadedComments =
        NostrFeedHelper.orderThreadedComments(
          comments,
          rootWorkoutId: widget.event.id,
          rootAuthorPubkey: widget.event.pubKey,
        );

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
                leading: NostrAvatar(avatarUrl: widget.authorMetadata?.picture),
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

              // Comments List (grouped with replies directly under their
              // parent comment so conversations stay crystal clear).
              ...threadedComments.map((ThreadedComment threaded) {
                final Nip01Event comment = threaded.event;
                final Metadata? meta = metadataMap[comment.pubKey];
                final String commenterName = NostrFeedHelper.displayName(
                  comment.pubKey,
                  metadata: meta,
                );
                final bool isCommentAuthor = comment.pubKey == myPubKey;
                final bool canReply = hasNsec && !isCommentAuthor;
                final bool isSelectedTarget = _replyToId == comment.id;
                final Set<String>? reactions = reactionsMap[comment.id];
                final bool isReply = threaded.isReply;
                final String? replyTargetPubkey = threaded.replyToPubkey;
                final String? replyTargetName = replyTargetPubkey == null
                    ? null
                    : NostrFeedHelper.displayName(
                        replyTargetPubkey,
                        metadata: metadataMap[replyTargetPubkey],
                      );

                return Container(
                  decoration: isSelectedTarget
                      ? BoxDecoration(
                          color: theme.colorScheme.secondary.withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        )
                      : null,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: canReply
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
                      padding: EdgeInsets.fromLTRB(
                        isReply ? 24 : 4,
                        6,
                        4,
                        6,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          if (isReply)
                            Container(
                              width: 2,
                              height: 40,
                              margin: const EdgeInsets.only(right: 12, top: 2),
                              color: theme.colorScheme.secondary.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          NostrAvatar(avatarUrl: meta?.picture, radius: 14),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: <Widget>[
                                    Flexible(
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          Flexible(
                                            child: Text(
                                              commenterName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.labelMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                            ),
                                          ),
                                          if (comment.pubKey ==
                                              widget.event.pubKey)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                left: 4,
                                              ),
                                              child: Text(
                                                '• AUTHOR',
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: theme
                                                          .colorScheme
                                                          .primary,
                                                    ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      comment.createdAt.formatWorkoutDate(),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: theme.colorScheme.primary,
                                          ),
                                    ),
                                  ],
                                ),
                                if (isReply && replyTargetName != null)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 2,
                                      bottom: 2,
                                    ),
                                    child: Text(
                                      '↳ Replying to @$replyTargetName',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: theme.colorScheme.secondary,
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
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
                                    // Reply to this specific comment.
                                    if (canReply)
                                      TextButton.icon(
                                        onPressed: () {
                                          setState(() {
                                            _replyToId = comment.id;
                                            _replyToName = commenterName;
                                            _replyToPubKey = comment.pubKey;
                                          });
                                          _focusNode.requestFocus();
                                        },
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 0,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        icon: const Icon(
                                          IconUtils.message,
                                          size: 14,
                                        ),
                                        label: const Text('Reply'),
                                      ),
                                  // Like possible for everyone.
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      IconButton(
                                        onPressed: () async {
                                          await nostrService.sendLike(
                                            comment.id,
                                            targetPubkey: comment.pubKey,
                                            rootId: widget.event.id,
                                          );
                                        },
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        icon:
                                            reactions?.contains(myPubKey) ??
                                                false
                                            ? Icon(
                                                IconUtils.like,
                                                color:
                                                    theme.colorScheme.secondary,
                                              )
                                            : const Icon(IconUtils.heart),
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
                ),
              );
              }),
            ],
          ),
        ),

        const Divider(),

        // --- FIXED FOOTER ---
        if (hasNsec) ...<Widget>[
          if (_replyToName != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    IconUtils.message,
                    size: 14,
                    color: theme.colorScheme.secondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Replying to @$_replyToName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.secondary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _replyToId = null;
                        _replyToName = null;
                        _replyToPubKey = null;
                      });
                    },
                    child: const Icon(IconUtils.reset, size: 18),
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
                  decoration: InputDecoration(
                    hintText: _replyToName != null
                        ? 'Reply to @$_replyToName...'
                        : 'Flex your thoughts...',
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
      ],
    );
  }
}
