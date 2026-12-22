import 'dart:convert';

import 'package:ndk/ndk.dart';

/// Category of an in-app GYMPLY. Nostr activity notification.
enum NostrActivityType {
  /// Another Nostr user added the signed-in user to their NIP-02 contact list.
  follower,

  /// One or more users liked one of the signed-in user's GYMPLY. workouts.
  likes,

  /// Another user commented on one of the signed-in user's GYMPLY. workouts.
  comment,

  /// Another user (or the workout author) replied directly to one of the
  /// signed-in user's comments on a GYMPLY. workout.
  reply,
}

/// Immutable value object representing one unread entry in the Activity modal.
///
/// Likes on the same workout are grouped into a single [NostrActivityItem]
/// whose [actorPubkeys] list holds every unique liker (newest first), while
/// comments and new followers each map 1-to-1 to their own item.
class NostrActivityItem {
  /// Creates a [NostrActivityItem].
  const NostrActivityItem({
    required this.id,
    required this.type,
    required this.createdAt,
    required this.actorPubkey,
    this.actorPubkeys = const <String>[],
    this.sourceEventIds = const <String>[],
    this.workoutEventId,
    this.workoutEvent,
    this.workoutImageUrl,
    this.commentText,
  });

  /// Stable deduplication key (e.g. `likes:<workoutId>`, `comment:<id>`,
  /// `follower:<pubkey>`).
  final String id;

  /// Category of this activity item.
  final NostrActivityType type;

  /// Unix timestamp (seconds) of the newest underlying Nostr event.
  final int createdAt;

  /// Primary actor hex pubkey (follower, commenter, or most recent liker).
  final String actorPubkey;

  /// All unique actor hex pubkeys represented by this entry (newest first).
  final List<String> actorPubkeys;

  /// Underlying Nostr event IDs committed to the seen-set when marked read.
  final List<String> sourceEventIds;

  /// Event ID of the signed-in user's `kind 6742` workout, when applicable.
  final String? workoutEventId;

  /// Cached `kind 6742` workout event so `CommentModal` opens immediately even
  /// when the workout is older than the latest global feed window.
  final Nip01Event? workoutEvent;

  /// Parsed Blossom image URL of the associated workout, if available.
  final String? workoutImageUrl;

  /// Trimmed comment body for [NostrActivityType.comment] entries.
  final String? commentText;
}

/// A NIP-01 `kind 1` comment enriched with NIP-10 reply linkage for threaded
/// rendering inside `CommentModal`.
class ThreadedComment {
  /// Creates a [ThreadedComment].
  const ThreadedComment({
    required this.event,
    this.replyToEventId,
    this.replyToPubkey,
  });

  /// Underlying NIP-01 `kind 1` comment event.
  final Nip01Event event;

  /// Event ID of the parent comment being replied to, or `null` if top-level.
  final String? replyToEventId;

  /// Hex pubkey of the author being replied to, if resolved.
  final String? replyToPubkey;

  /// Whether this comment replies to another comment rather than the workout.
  bool get isReply => replyToEventId != null;
}

/// Pure, stateless domain helpers for GYMPLY.'s Nostr feed, NIP-02 contact
/// lists, in-app activity aggregation, and NIP-10 comment threading.
///
/// Kept free of Flutter widgets and network I/O so every rule can be verified
/// deterministically in unit tests.
abstract final class NostrFeedHelper {
  /// Returns a human-readable display label for [pubkey], preferring
  /// `metadata.name`, then `metadata.displayName`, and falling back to a
  /// shortened hex key when neither is set.
  static String displayName(String pubkey, {Metadata? metadata}) {
    final String? name = metadata?.name?.trim();
    if (name != null && name.isNotEmpty) {
      return name;
    }
    final String? displayName = metadata?.displayName?.trim();
    if (displayName != null && displayName.isNotEmpty) {
      return displayName;
    }
    final String shortKey = pubkey.substring(0, pubkey.length.clamp(0, 8));
    return 'User $shortKey';
  }

  /// Extracts the Blossom workout image URL from a GYMPLY. `kind 6742` event,
  /// returning `null` if the JSON payload is invalid or belongs to another app.
  static String? extractWorkoutImageUrl(Nip01Event event) {
    try {
      final dynamic decoded = jsonDecode(event.content);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['app'] != 'GYMPLY.') return null;
      final dynamic image = decoded['image'];
      if (image is String && image.isNotEmpty) {
        return image;
      }
    } on Object catch (_) {
      return null;
    }
    return null;
  }

  /// Duration (7 days) during which followed users' workouts stay prioritized
  /// at the top of the feed before blending into chronological order.
  static const int kFollowedPriorityWindowSeconds = 7 * 24 * 60 * 60;

  /// Duration (24 hours) during which the user's own freshly posted workout
  /// shares the top priority tier with recent followed posts, ensuring a
  /// just-posted workout always lands at #1 without burying the community
  /// feed under weeks of older personal posts.
  static const int kOwnPriorityWindowSeconds = 24 * 60 * 60;

  /// Sorts GYMPLY. feed events into two chronological tiers:
  /// 1. Priority tier (newest first):
  ///    - Posts from [followedPubkeys] created within the last 7 days.
  ///    - Posts from [myPubkey] created within the last 24 hours.
  /// 2. Community tier (newest first):
  ///    - All other GYMPLY. posts (unfollowed users plus older personal and
  ///      older followed posts) ordered strictly by `createdAt` descending.
  static List<Nip01Event> sortFeedEvents(
    Iterable<Nip01Event> events, {
    required Set<String> followedPubkeys,
    required String myPubkey,
    int? nowSeconds,
  }) {
    final int now =
        nowSeconds ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final int followedCutoff = now - kFollowedPriorityWindowSeconds;
    final int ownCutoff = now - kOwnPriorityWindowSeconds;

    bool isPriority(Nip01Event e) {
      if (followedPubkeys.contains(e.pubKey) && e.createdAt >= followedCutoff) {
        return true;
      }
      if (myPubkey.isNotEmpty &&
          e.pubKey == myPubkey &&
          e.createdAt >= ownCutoff) {
        return true;
      }
      return false;
    }

    final List<Nip01Event> sorted = List<Nip01Event>.from(events)
      ..sort((Nip01Event a, Nip01Event b) {
        final bool aPriority = isPriority(a);
        final bool bPriority = isPriority(b);
        if (aPriority != bPriority) {
          return aPriority ? -1 : 1;
        }
        return b.createdAt.compareTo(a.createdAt);
      });
    return sorted;
  }

  /// Losslessly adds or removes a `p`-tag for [targetPubkey] on an existing
  /// NIP-02 (`kind 3`) tag list.
  ///
  /// Every unrelated contact tag (including relay hints and petnames) and
  /// non-`p` tag (`t`, `a`, `e`, etc.) is copied verbatim so updates from
  /// GYMPLY. never clobber data written by other Nostr clients.
  static List<List<String>> mergeContactListTags(
    List<List<String>> existingTags, {
    required String targetPubkey,
    required bool follow,
  }) {
    final List<List<String>> result = <List<String>>[];
    bool alreadyPresent = false;

    for (final List<String> tag in existingTags) {
      final bool isTargetPTag =
          tag.length >= 2 && tag[0] == 'p' && tag[1] == targetPubkey;
      if (isTargetPTag) {
        if (follow && !alreadyPresent) {
          result.add(List<String>.from(tag));
          alreadyPresent = true;
        }
        continue;
      }
      result.add(List<String>.from(tag));
    }

    if (follow && !alreadyPresent) {
      result.add(<String>['p', targetPubkey]);
    }

    return result;
  }

  /// Extracts all unique hex pubkeys referenced by `p`-tags in a `kind 3`
  /// contact list event, optionally excluding [excludePubkey].
  static Set<String> extractContactPubkeys(
    Nip01Event contactListEvent, {
    String excludePubkey = '',
  }) {
    final Set<String> pubkeys = <String>{};
    for (final List<String> tag in contactListEvent.tags) {
      if (tag.length >= 2 && tag[0] == 'p') {
        final String pk = tag[1].trim();
        if (pk.isNotEmpty && pk != excludePubkey) {
          pubkeys.add(pk);
        }
      }
    }
    return pubkeys;
  }

  /// Builds a concise single-line summary for the Feed activity banner, e.g.
  /// `"2 likes • 1 reply • 1 new follower"`.
  static String buildActivitySummary(List<NostrActivityItem> items) {
    int likeCount = 0;
    int commentCount = 0;
    int followerCount = 0;

    for (final NostrActivityItem item in items) {
      switch (item.type) {
        case NostrActivityType.likes:
          likeCount += item.actorPubkeys.isNotEmpty
              ? item.actorPubkeys.length
              : 1;
        case NostrActivityType.comment:
        case NostrActivityType.reply:
          commentCount++;
        case NostrActivityType.follower:
          followerCount++;
      }
    }

    final String followerLabel = followerCount == 1
        ? 'new follower'
        : 'new followers';
    final List<String> parts = <String>[
      if (likeCount > 0) '$likeCount ${likeCount == 1 ? 'like' : 'likes'}',
      if (commentCount > 0)
        '$commentCount ${commentCount == 1 ? 'reply' : 'replies'}',
      if (followerCount > 0) '$followerCount $followerLabel',
    ];

    return parts.join(' • ');
  }

  /// Extracts the root workout event ID referenced by a GYMPLY. comment or
  /// reply (`['e', id, ..., 'root']`, falling back to the first `e`-tag).
  static String? extractRootWorkoutId(Nip01Event event) {
    String? firstETag;
    for (final List<String> tag in event.tags) {
      if (tag.length >= 2 && tag[0] == 'e' && tag[1].isNotEmpty) {
        firstETag ??= tag[1];
        if (tag.length >= 4 && tag[3] == 'root') {
          return tag[1];
        }
      }
    }
    return firstETag;
  }

  /// Builds deduplicated, grouped [NostrActivityItem] entries from raw relay
  /// events for the signed-in user.
  ///
  /// - Likes (`kind 7`) and comments (`kind 1`) in [engagementEvents] are
  ///   strictly matched against [ownWorkoutsById] so non-GYMPLY. Nostr
  ///   activity is never surfaced.
  /// - Replies in [replyMentionEvents] (GYMPLY.-tagged `kind 1` events that
  ///   tag [myPubkey] and include a NIP-10 `reply` marker) are matched against
  ///   [workoutsById] so users also get alerted when someone replies to their
  ///   comment on another user's workout.
  /// - Likes on the same workout collapse into one grouped entry.
  /// - Followers (`kind 3`) already present in [knownFollowerPubkeys] are
  ///   ignored so existing followers updating their contact list never trigger
  ///   false "new follower" alerts.
  static List<NostrActivityItem> buildActivityItems({
    required String myPubkey,
    required Map<String, Nip01Event> ownWorkoutsById,
    required Iterable<Nip01Event> engagementEvents,
    required Iterable<Nip01Event> followerEvents,
    required Set<String> knownFollowerPubkeys,
    required Set<String> seenEventIds,
    required Set<String> blockedPubkeys,
    required Set<String> hiddenEventIds,
    Iterable<Nip01Event> replyMentionEvents = const <Nip01Event>[],
    Map<String, Nip01Event> workoutsById = const <String, Nip01Event>{},
  }) {
    final List<NostrActivityItem> items = <NostrActivityItem>[];
    final Map<String, List<Nip01Event>> likesByWorkout =
        <String, List<Nip01Event>>{};
    final Set<String> processedCommentIds = <String>{};

    for (final Nip01Event event in engagementEvents) {
      if (event.pubKey == myPubkey ||
          blockedPubkeys.contains(event.pubKey) ||
          hiddenEventIds.contains(event.id) ||
          seenEventIds.contains(event.id)) {
        continue;
      }

      final String? targetWorkoutId = _findTargetWorkoutId(
        event,
        ownWorkoutsById,
      );
      if (targetWorkoutId == null) continue;

      if (event.kind == 7 && (event.content == '+' || event.content.isEmpty)) {
        likesByWorkout
            .putIfAbsent(targetWorkoutId, () => <Nip01Event>[])
            .add(event);
      } else if (event.kind == 1 && processedCommentIds.add(event.id)) {
        final Nip01Event workout = ownWorkoutsById[targetWorkoutId]!;
        final bool isDirectReplyToMe = _isReplyTaggingPubkey(event, myPubkey);
        items.add(
          NostrActivityItem(
            id: '${isDirectReplyToMe ? 'reply' : 'comment'}:${event.id}',
            type: isDirectReplyToMe
                ? NostrActivityType.reply
                : NostrActivityType.comment,
            createdAt: event.createdAt,
            actorPubkey: event.pubKey,
            actorPubkeys: <String>[event.pubKey],
            sourceEventIds: <String>[event.id],
            workoutEventId: targetWorkoutId,
            workoutEvent: workout,
            workoutImageUrl: extractWorkoutImageUrl(workout),
            commentText: event.content.trim(),
          ),
        );
      }
    }

    // Handle replies to the user's comments on other users' GYMPLY. workouts.
    for (final Nip01Event event in replyMentionEvents) {
      if (event.kind != 1 ||
          event.pubKey == myPubkey ||
          blockedPubkeys.contains(event.pubKey) ||
          hiddenEventIds.contains(event.id) ||
          seenEventIds.contains(event.id) ||
          processedCommentIds.contains(event.id)) {
        continue;
      }

      // Must be a GYMPLY.-tagged NIP-10 reply addressing myPubkey.
      final bool isGymplyTagged = event.tags.any(
        (List<String> t) =>
            t.length >= 2 && t[0] == 't' && t[1].toLowerCase() == 'gymply',
      );
      if (!isGymplyTagged || !_isReplyTaggingPubkey(event, myPubkey)) {
        continue;
      }

      final String? rootWorkoutId = extractRootWorkoutId(event);
      if (rootWorkoutId == null) continue;
      final Nip01Event? workout =
          workoutsById[rootWorkoutId] ?? ownWorkoutsById[rootWorkoutId];
      if (workout == null) continue;
      final String? imageUrl = extractWorkoutImageUrl(workout);
      if (imageUrl == null) continue;

      processedCommentIds.add(event.id);
      items.add(
        NostrActivityItem(
          id: 'reply:${event.id}',
          type: NostrActivityType.reply,
          createdAt: event.createdAt,
          actorPubkey: event.pubKey,
          actorPubkeys: <String>[event.pubKey],
          sourceEventIds: <String>[event.id],
          workoutEventId: rootWorkoutId,
          workoutEvent: workout,
          workoutImageUrl: imageUrl,
          commentText: event.content.trim(),
        ),
      );
    }

    // Collapse likes per workout into one grouped entry ordered newest first.
    for (final MapEntry<String, List<Nip01Event>> entry
        in likesByWorkout.entries) {
      final List<Nip01Event> likes = entry.value
        ..sort(
          (Nip01Event a, Nip01Event b) => b.createdAt.compareTo(a.createdAt),
        );
      final List<String> uniqueLikers = <String>[];
      final List<String> eventIds = <String>[];
      for (final Nip01Event like in likes) {
        eventIds.add(like.id);
        if (!uniqueLikers.contains(like.pubKey)) {
          uniqueLikers.add(like.pubKey);
        }
      }
      if (uniqueLikers.isEmpty) continue;

      final Nip01Event workout = ownWorkoutsById[entry.key]!;
      items.add(
        NostrActivityItem(
          id: 'likes:${entry.key}',
          type: NostrActivityType.likes,
          createdAt: likes.first.createdAt,
          actorPubkey: uniqueLikers.first,
          actorPubkeys: uniqueLikers,
          sourceEventIds: eventIds,
          workoutEventId: entry.key,
          workoutEvent: workout,
          workoutImageUrl: extractWorkoutImageUrl(workout),
        ),
      );
    }

    // Keep only the newest kind-3 per genuinely new follower pubkey.
    final Map<String, Nip01Event> newFollowersByPubkey = <String, Nip01Event>{};
    for (final Nip01Event event in followerEvents) {
      if (event.kind != 3 ||
          event.pubKey == myPubkey ||
          blockedPubkeys.contains(event.pubKey) ||
          knownFollowerPubkeys.contains(event.pubKey)) {
        continue;
      }
      final bool followsMe = event.tags.any(
        (List<String> t) => t.length >= 2 && t[0] == 'p' && t[1] == myPubkey,
      );
      if (!followsMe) continue;

      final Nip01Event? existing = newFollowersByPubkey[event.pubKey];
      if (existing == null || event.createdAt > existing.createdAt) {
        newFollowersByPubkey[event.pubKey] = event;
      }
    }

    for (final Nip01Event followerEvent in newFollowersByPubkey.values) {
      items.add(
        NostrActivityItem(
          id: 'follower:${followerEvent.pubKey}',
          type: NostrActivityType.follower,
          createdAt: followerEvent.createdAt,
          actorPubkey: followerEvent.pubKey,
          actorPubkeys: <String>[followerEvent.pubKey],
          sourceEventIds: <String>[followerEvent.id],
        ),
      );
    }

    items.sort(
      (NostrActivityItem a, NostrActivityItem b) =>
          b.createdAt.compareTo(a.createdAt),
    );
    return items;
  }

  /// Merges [incoming] unread activity items into [existing] unread items
  /// without dropping items the user has not dismissed yet, combining grouped
  /// likes for the same workout cleanly.
  static List<NostrActivityItem> mergeUnreadActivity(
    List<NostrActivityItem> existing,
    List<NostrActivityItem> incoming,
  ) {
    final Map<String, NostrActivityItem> merged = <String, NostrActivityItem>{
      for (final NostrActivityItem item in existing) item.id: item,
    };

    for (final NostrActivityItem item in incoming) {
      final NostrActivityItem? previous = merged[item.id];
      if (previous != null && item.type == NostrActivityType.likes) {
        final List<String> combinedActors = <String>[
          ...item.actorPubkeys,
          ...previous.actorPubkeys.where(
            (String pk) => !item.actorPubkeys.contains(pk),
          ),
        ];
        final List<String> combinedEventIds = <String>{
          ...previous.sourceEventIds,
          ...item.sourceEventIds,
        }.toList();
        merged[item.id] = NostrActivityItem(
          id: item.id,
          type: NostrActivityType.likes,
          createdAt: item.createdAt > previous.createdAt
              ? item.createdAt
              : previous.createdAt,
          actorPubkey: combinedActors.first,
          actorPubkeys: combinedActors,
          sourceEventIds: combinedEventIds,
          workoutEventId: item.workoutEventId,
          workoutEvent: item.workoutEvent ?? previous.workoutEvent,
          workoutImageUrl: item.workoutImageUrl ?? previous.workoutImageUrl,
        );
      } else {
        merged[item.id] = item;
      }
    }

    return merged.values.toList()
      ..sort(
        (NostrActivityItem a, NostrActivityItem b) =>
            b.createdAt.compareTo(a.createdAt),
      );
  }

  /// Removes all traces of a blocked [pubkey] from [items], including pruning
  /// them out of multi-liker grouped [NostrActivityType.likes] entries.
  static List<NostrActivityItem> purgeBlockedActor(
    List<NostrActivityItem> items,
    String pubkey,
  ) {
    final List<NostrActivityItem> cleaned = <NostrActivityItem>[];
    for (final NostrActivityItem item in items) {
      if (item.type == NostrActivityType.likes) {
        final List<String> remaining = item.actorPubkeys
            .where((String pk) => pk != pubkey)
            .toList();
        if (remaining.isEmpty) continue;
        cleaned.add(
          remaining.length == item.actorPubkeys.length
              ? item
              : NostrActivityItem(
                  id: item.id,
                  type: item.type,
                  createdAt: item.createdAt,
                  actorPubkey: remaining.first,
                  actorPubkeys: remaining,
                  sourceEventIds: item.sourceEventIds,
                  workoutEventId: item.workoutEventId,
                  workoutEvent: item.workoutEvent,
                  workoutImageUrl: item.workoutImageUrl,
                ),
        );
      } else if (item.actorPubkey != pubkey) {
        cleaned.add(item);
      }
    }
    return cleaned;
  }

  /// Groups NIP-10 replies directly underneath their parent comment (using a
  /// single clean level of indentation) while preserving chronological order
  /// among top-level comments and within each reply group.
  static List<ThreadedComment> orderThreadedComments(
    Iterable<Nip01Event> comments, {
    required String rootWorkoutId,
    required String rootAuthorPubkey,
  }) {
    final List<Nip01Event> sorted = List<Nip01Event>.from(comments)
      ..sort(
        (Nip01Event a, Nip01Event b) => a.createdAt.compareTo(b.createdAt),
      );

    final Map<String, Nip01Event> byId = <String, Nip01Event>{
      for (final Nip01Event c in sorted) c.id: c,
    };

    String? extractReplyEventId(Nip01Event event) {
      for (final List<String> tag in event.tags) {
        if (tag.length >= 4 &&
            tag[0] == 'e' &&
            tag[3] == 'reply' &&
            tag[1] != rootWorkoutId) {
          return tag[1];
        }
      }
      return null;
    }

    String? extractReplyPubkey(Nip01Event event, String? replyEventId) {
      if (replyEventId != null && byId.containsKey(replyEventId)) {
        return byId[replyEventId]!.pubKey;
      }
      // Fallback when the parent comment is not loaded: pick the first p-tag
      // that differs from the workout author (or the last p-tag otherwise).
      String? fallback;
      for (final List<String> tag in event.tags) {
        if (tag.length >= 2 && tag[0] == 'p' && tag[1].isNotEmpty) {
          fallback = tag[1];
          if (tag[1] != rootAuthorPubkey) {
            return tag[1];
          }
        }
      }
      return fallback;
    }

    // Walk up parent links (cycle-safe) so replies-to-replies stay grouped
    // under the same top-level comment without deep visual staircasing.
    String? findTopLevelParentId(String startReplyId) {
      String currentId = startReplyId;
      final Set<String> visited = <String>{};
      while (visited.add(currentId)) {
        final Nip01Event? parent = byId[currentId];
        if (parent == null) return null;
        final String? grandParentId = extractReplyEventId(parent);
        if (grandParentId == null || !byId.containsKey(grandParentId)) {
          return parent.id;
        }
        currentId = grandParentId;
      }
      return null;
    }

    final List<Nip01Event> topLevel = <Nip01Event>[];
    final Map<String, List<ThreadedComment>> repliesByRootComment =
        <String, List<ThreadedComment>>{};
    final List<ThreadedComment> orphanReplies = <ThreadedComment>[];

    for (final Nip01Event comment in sorted) {
      final String? replyToId = extractReplyEventId(comment);
      if (replyToId == null) {
        topLevel.add(comment);
        continue;
      }

      final ThreadedComment entry = ThreadedComment(
        event: comment,
        replyToEventId: replyToId,
        replyToPubkey: extractReplyPubkey(comment, replyToId),
      );
      final String? rootParentId = findTopLevelParentId(replyToId);
      if (rootParentId != null) {
        repliesByRootComment
            .putIfAbsent(rootParentId, () => <ThreadedComment>[])
            .add(entry);
      } else {
        orphanReplies.add(entry);
      }
    }

    final List<ThreadedComment> ordered = <ThreadedComment>[];
    for (final Nip01Event parent in topLevel) {
      ordered.add(ThreadedComment(event: parent));
      final List<ThreadedComment>? replies = repliesByRootComment[parent.id];
      if (replies != null) {
        ordered.addAll(replies);
      }
    }
    ordered.addAll(orphanReplies);
    return ordered;
  }

  static bool _isReplyTaggingPubkey(Nip01Event event, String pubkey) {
    final bool hasReplyMarker = event.tags.any(
      (List<String> t) => t.length >= 4 && t[0] == 'e' && t[3] == 'reply',
    );
    if (!hasReplyMarker) return false;
    return event.tags.any(
      (List<String> t) => t.length >= 2 && t[0] == 'p' && t[1] == pubkey,
    );
  }

  static String? _findTargetWorkoutId(
    Nip01Event event,
    Map<String, Nip01Event> ownWorkoutsById,
  ) {
    for (final List<String> tag in event.tags) {
      if (tag.length >= 2 &&
          tag[0] == 'e' &&
          ownWorkoutsById.containsKey(tag[1])) {
        return tag[1];
      }
    }
    return null;
  }
}
