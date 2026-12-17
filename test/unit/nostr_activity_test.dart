import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymply/models/nostractivity_model.dart';
import 'package:ndk/ndk.dart';

Nip01Event _makeEvent({
  required String pubKey,
  required int kind,
  required int createdAt,
  String content = '',
  List<List<String>> tags = const <List<String>>[],
}) {
  return Nip01Event(
    pubKey: pubKey,
    kind: kind,
    tags: tags,
    content: content,
    createdAt: createdAt,
  );
}

String _gymplyContent(String imageUrl) {
  return jsonEncode(<String, dynamic>{'image': imageUrl, 'app': 'GYMPLY.'});
}

void main() {
  const String me =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  const String friend1 =
      'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
  const String friend2 =
      'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';
  const String stranger =
      'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd';

  group('NostrFeedHelper.displayName', () {
    test('prefers trimmed metadata name and falls back to short hex key', () {
      expect(
        NostrFeedHelper.displayName(
          friend1,
          metadata: Metadata(pubKey: friend1, name: '  Alex  '),
        ),
        'Alex',
      );
      expect(
        NostrFeedHelper.displayName(
          friend1,
          metadata: Metadata(pubKey: friend1, name: '   '),
        ),
        'User bbbbbbbb',
      );
      expect(NostrFeedHelper.displayName(friend1), 'User bbbbbbbb');
    });
  });

  group('NostrFeedHelper.sortFeedEvents', () {
    const int day = 24 * 60 * 60;
    const int now = 100 * day;

    test('puts freshly posted own workout at the very top', () {
      final Nip01Event strangerNew = _makeEvent(
        pubKey: stranger,
        kind: 6742,
        createdAt: now - 300,
      );
      final Nip01Event friendRecent = _makeEvent(
        pubKey: friend1,
        kind: 6742,
        createdAt: now - 2 * day,
      );
      final Nip01Event meJustNow = _makeEvent(
        pubKey: me,
        kind: 6742,
        createdAt: now - 10,
      );

      final List<Nip01Event> sorted = NostrFeedHelper.sortFeedEvents(
        <Nip01Event>[strangerNew, friendRecent, meJustNow],
        followedPubkeys: <String>{friend1},
        myPubkey: me,
        nowSeconds: now,
      );

      expect(
        sorted.map((Nip01Event e) => e.id).toList(),
        <String>[meJustNow.id, friendRecent.id, strangerNew.id],
      );
    });

    test(
      'prioritizes followed posts from the last 7 days and blends older '
      'own and older followed posts chronologically with the community',
      () {
        final Nip01Event strangerToday = _makeEvent(
          pubKey: stranger,
          kind: 6742,
          createdAt: now - 3600,
        );
        final Nip01Event friendThreeDaysAgo = _makeEvent(
          pubKey: friend1,
          kind: 6742,
          createdAt: now - 3 * day,
        );
        final Nip01Event meFiveDaysAgo = _makeEvent(
          pubKey: me,
          kind: 6742,
          createdAt: now - 5 * day,
        );
        final Nip01Event friendTenDaysAgo = _makeEvent(
          pubKey: friend2,
          kind: 6742,
          createdAt: now - 10 * day,
        );

        final List<Nip01Event> sorted = NostrFeedHelper.sortFeedEvents(
          <Nip01Event>[
            strangerToday,
            meFiveDaysAgo,
            friendThreeDaysAgo,
            friendTenDaysAgo,
          ],
          followedPubkeys: <String>{friend1, friend2},
          myPubkey: me,
          nowSeconds: now,
        );

        // Only friend1 (<= 7d) is in the priority tier; strangerToday,
        // meFiveDaysAgo (> 24h), and friendTenDaysAgo (> 7d) blend
        // chronologically so older personal posts never bury community posts.
        expect(
          sorted.map((Nip01Event e) => e.id).toList(),
          <String>[
            friendThreeDaysAgo.id,
            strangerToday.id,
            meFiveDaysAgo.id,
            friendTenDaysAgo.id,
          ],
        );
      },
    );
  });

  group('NostrFeedHelper.mergeContactListTags', () {
    test('preserves existing relay hints, petnames, and non-p tags', () {
      final List<List<String>> existing = <List<String>>[
        <String>['p', friend1, 'wss://relay.primal.net', 'Alice'],
        <String>['t', 'fitness'],
        <String>['a', '30000:abc:list'],
      ];

      final List<List<String>> followed = NostrFeedHelper.mergeContactListTags(
        existing,
        targetPubkey: friend2,
        follow: true,
      );

      expect(followed, <List<String>>[
        <String>['p', friend1, 'wss://relay.primal.net', 'Alice'],
        <String>['t', 'fitness'],
        <String>['a', '30000:abc:list'],
        <String>['p', friend2],
      ]);

      // Adding the same pubkey again is idempotent.
      final List<List<String>> deduplicated =
          NostrFeedHelper.mergeContactListTags(
            followed,
            targetPubkey: friend1,
            follow: true,
          );
      expect(deduplicated.length, 4);

      // Unfollowing removes only the target p-tag.
      final List<List<String>> unfollowed =
          NostrFeedHelper.mergeContactListTags(
            followed,
            targetPubkey: friend1,
            follow: false,
          );
      expect(unfollowed, <List<String>>[
        <String>['t', 'fitness'],
        <String>['a', '30000:abc:list'],
        <String>['p', friend2],
      ]);
    });
  });

  group('NostrFeedHelper activity aggregation & moderation', () {
    test(
      'groups GYMPLY workout likes, ignores non-GYMPLY events, and filters '
      'known followers to prevent kind-3 update spam',
      () {
        final Nip01Event myWorkout = _makeEvent(
          pubKey: me,
          kind: 6742,
          createdAt: 1000,
          content: _gymplyContent('https://blossom.primal.net/workout1.png'),
        );

        final Nip01Event seenComment = _makeEvent(
          pubKey: friend2,
          kind: 1,
          createdAt: 1350,
          content: 'Old comment',
          tags: <List<String>>[
            <String>['e', myWorkout.id, '', 'root'],
          ],
        );

        final List<Nip01Event> engagement = <Nip01Event>[
          // Two likes on our GYMPLY workout -> grouped into 1 likes item.
          _makeEvent(
            pubKey: friend1,
            kind: 7,
            createdAt: 1100,
            content: '+',
            tags: <List<String>>[
              <String>['e', myWorkout.id],
            ],
          ),
          _makeEvent(
            pubKey: friend2,
            kind: 7,
            createdAt: 1200,
            tags: <List<String>>[
              <String>['e', myWorkout.id],
            ],
          ),
          // Own like -> ignored.
          _makeEvent(
            pubKey: me,
            kind: 7,
            createdAt: 1250,
            content: '+',
            tags: <List<String>>[
              <String>['e', myWorkout.id],
            ],
          ),
          // Non-GYMPLY note like -> ignored.
          _makeEvent(
            pubKey: stranger,
            kind: 7,
            createdAt: 1260,
            content: '+',
            tags: <List<String>>[
              <String>['e', 'some-primal-note'],
            ],
          ),
          // Comment on our GYMPLY workout -> included.
          _makeEvent(
            pubKey: friend1,
            kind: 1,
            createdAt: 1300,
            content: 'Beast mode!',
            tags: <List<String>>[
              <String>['e', myWorkout.id, '', 'root'],
            ],
          ),
          // Already-seen comment -> ignored.
          seenComment,
        ];

        final List<Nip01Event> followerEvents = <Nip01Event>[
          // Known follower updated their kind-3 -> MUST NOT trigger spam.
          _makeEvent(
            pubKey: friend1,
            kind: 3,
            createdAt: 1400,
            tags: <List<String>>[
              <String>['p', me],
              <String>['p', stranger],
            ],
          ),
          // Brand new follower -> included.
          _makeEvent(
            pubKey: friend2,
            kind: 3,
            createdAt: 1500,
            tags: <List<String>>[
              <String>['p', me],
            ],
          ),
          // Blocked user following -> ignored.
          _makeEvent(
            pubKey: stranger,
            kind: 3,
            createdAt: 1600,
            tags: <List<String>>[
              <String>['p', me],
            ],
          ),
        ];

        final List<NostrActivityItem> items =
            NostrFeedHelper.buildActivityItems(
              myPubkey: me,
              ownWorkoutsById: <String, Nip01Event>{myWorkout.id: myWorkout},
              engagementEvents: engagement,
              followerEvents: followerEvents,
              knownFollowerPubkeys: <String>{friend1},
              seenEventIds: <String>{seenComment.id},
              blockedPubkeys: <String>{stranger},
              hiddenEventIds: <String>{},
            );

        expect(items.length, 3);
        expect(items[0].type, NostrActivityType.follower);
        expect(items[0].actorPubkey, friend2);

        expect(items[1].type, NostrActivityType.comment);
        expect(items[1].actorPubkey, friend1);
        expect(items[1].commentText, 'Beast mode!');
        expect(
          items[1].workoutImageUrl,
          'https://blossom.primal.net/workout1.png',
        );

        expect(items[2].type, NostrActivityType.likes);
        expect(items[2].actorPubkeys, <String>[friend2, friend1]);

        expect(
          NostrFeedHelper.buildActivitySummary(items),
          '2 likes • 1 reply • 1 new follower',
        );
      },
    );

    test(
      'mergeUnreadActivity combines grouped likes and purgeBlockedActor '
      'prunes blocked users even inside multi-liker groups',
      () {
        const NostrActivityItem existingLike = NostrActivityItem(
          id: 'likes:w1',
          type: NostrActivityType.likes,
          createdAt: 100,
          actorPubkey: friend1,
          actorPubkeys: <String>[friend1],
          sourceEventIds: <String>['e1'],
          workoutEventId: 'w1',
        );
        const NostrActivityItem incomingLike = NostrActivityItem(
          id: 'likes:w1',
          type: NostrActivityType.likes,
          createdAt: 200,
          actorPubkey: stranger,
          actorPubkeys: <String>[stranger],
          sourceEventIds: <String>['e2'],
          workoutEventId: 'w1',
        );

        final List<NostrActivityItem> merged =
            NostrFeedHelper.mergeUnreadActivity(
              <NostrActivityItem>[existingLike],
              <NostrActivityItem>[incomingLike],
            );

        expect(merged.length, 1);
        expect(merged.first.actorPubkey, stranger);
        expect(merged.first.actorPubkeys, <String>[stranger, friend1]);
        expect(merged.first.sourceEventIds, <String>['e1', 'e2']);

        // Blocking stranger removes them from the group without losing friend1.
        final List<NostrActivityItem> afterBlock =
            NostrFeedHelper.purgeBlockedActor(merged, stranger);
        expect(afterBlock.length, 1);
        expect(afterBlock.first.actorPubkey, friend1);
        expect(afterBlock.first.actorPubkeys, <String>[friend1]);

        // Blocking the last remaining liker drops the item completely.
        expect(
          NostrFeedHelper.purgeBlockedActor(afterBlock, friend1),
          isEmpty,
        );
      },
    );

    test(
      'surfaces GYMPLY replies to our comment on another user workout while '
      'ignoring non-GYMPLY replies',
      () {
        final Nip01Event friendWorkout = _makeEvent(
          pubKey: friend1,
          kind: 6742,
          createdAt: 1000,
          content: _gymplyContent('https://blossom.primal.net/friend_w.png'),
        );
        final Nip01Event myComment = _makeEvent(
          pubKey: me,
          kind: 1,
          createdAt: 1100,
          content: 'Awesome session!',
          tags: <List<String>>[
            <String>['e', friendWorkout.id, '', 'root'],
            <String>['p', friend1],
            <String>['t', 'gymply'],
          ],
        );
        // Workout author replies back to our comment -> included as reply!
        final Nip01Event authorReply = _makeEvent(
          pubKey: friend1,
          kind: 1,
          createdAt: 1200,
          content: 'Thanks mate!',
          tags: <List<String>>[
            <String>['e', friendWorkout.id, '', 'root'],
            <String>['p', friend1],
            <String>['e', myComment.id, '', 'reply'],
            <String>['p', me],
            <String>['t', 'gymply'],
          ],
        );
        // Non-GYMPLY reply tagging me -> ignored!
        final Nip01Event externalReply = _makeEvent(
          pubKey: stranger,
          kind: 1,
          createdAt: 1250,
          content: 'Random Primal reply',
          tags: <List<String>>[
            <String>['e', 'other-root', '', 'root'],
            <String>['e', 'other-comment', '', 'reply'],
            <String>['p', me],
          ],
        );

        final List<NostrActivityItem> items =
            NostrFeedHelper.buildActivityItems(
              myPubkey: me,
              ownWorkoutsById: const <String, Nip01Event>{},
              engagementEvents: const <Nip01Event>[],
              followerEvents: const <Nip01Event>[],
              knownFollowerPubkeys: const <String>{},
              seenEventIds: const <String>{},
              blockedPubkeys: const <String>{},
              hiddenEventIds: const <String>{},
              replyMentionEvents: <Nip01Event>[authorReply, externalReply],
              workoutsById: <String, Nip01Event>{
                friendWorkout.id: friendWorkout,
              },
            );

        expect(items.length, 1);
        expect(items.first.type, NostrActivityType.reply);
        expect(items.first.actorPubkey, friend1);
        expect(items.first.commentText, 'Thanks mate!');
        expect(items.first.workoutEvent?.id, friendWorkout.id);
        expect(NostrFeedHelper.buildActivitySummary(items), '1 reply');
      },
    );
  });

  group('NostrFeedHelper.orderThreadedComments', () {
    test(
      'places replies directly beneath their parent comment and resolves '
      'reply target pubkey',
      () {
        final Nip01Event workout = _makeEvent(
          pubKey: me,
          kind: 6742,
          createdAt: 1000,
        );
        final Nip01Event commentA = _makeEvent(
          pubKey: friend1,
          kind: 1,
          createdAt: 1100,
          content: 'Great lift!',
          tags: <List<String>>[
            <String>['e', workout.id, '', 'root'],
            <String>['p', me],
          ],
        );
        final Nip01Event commentB = _makeEvent(
          pubKey: friend2,
          kind: 1,
          createdAt: 1200,
          content: 'Solid volume!',
          tags: <List<String>>[
            <String>['e', workout.id, '', 'root'],
            <String>['p', me],
          ],
        );
        // Reply to commentA posted AFTER commentB -> must group under commentA!
        final Nip01Event replyToA = _makeEvent(
          pubKey: me,
          kind: 1,
          createdAt: 1300,
          content: 'Thanks!',
          tags: <List<String>>[
            <String>['e', workout.id, '', 'root'],
            <String>['p', me],
            <String>['e', commentA.id, '', 'reply'],
            <String>['p', friend1],
          ],
        );

        final List<ThreadedComment> ordered =
            NostrFeedHelper.orderThreadedComments(
              <Nip01Event>[commentA, commentB, replyToA],
              rootWorkoutId: workout.id,
              rootAuthorPubkey: me,
            );

        expect(
          ordered.map((ThreadedComment t) => t.event.id).toList(),
          <String>[commentA.id, replyToA.id, commentB.id],
        );
        expect(ordered[0].isReply, isFalse);
        expect(ordered[1].isReply, isTrue);
        expect(ordered[1].replyToEventId, commentA.id);
        expect(ordered[1].replyToPubkey, friend1);
        expect(ordered[2].isReply, isFalse);
      },
    );
  });
}
