import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart'; // For SHA-256 calculation
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:gymply/models/nostractivity_model.dart';
import 'package:gymply/services/connectivity_service.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:logger/logger.dart';
import 'package:ndk/ndk.dart' hide Logger; // Hide conflicting Logger from NDK
import 'package:ndk/shared/nips/nip01/bip340.dart';
import 'package:ndk/shared/nips/nip01/key_pair.dart';
import 'package:signals/signals_flutter.dart';

class NostrService {
  // Singleton pattern.
  factory NostrService() {
    return _instance;
  }

  NostrService._internal();

  static final NostrService _instance = NostrService._internal();

  // Initialize FlutterSecureStorage for npub/nsec.
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final Logger _logger = Logger();
  Ndk? _ndkInstance;

  // Getter for Ndk with lazy initialization.
  Ndk get _ndk {
    _ndkInstance ??= Ndk(
      NdkConfig(
        bootstrapRelays: _defaultRelays,
        cache: MemCacheManager(),
        eventVerifier: Bip340EventVerifier(),
        // Reduce default query timeout to avoid long hangs on slow relays.
        defaultQueryTimeout: const Duration(seconds: 5),
      ),
    );
    return _ndkInstance!;
  }

  // Custom Kind for GYMPLY workout posts. This number was chosen randomly,
  // now GYMPLY sticks with it.
  static const int kGymplyWorkoutKind = 6742;

  // NIP-02 Contact List event kind.
  static const int kContactListKind = 3;

  // NIP-56 Reporting event kind.
  static const int kReportEventKind = 1984;

  // Local persistence keys for user-level feed moderation, follows & activity.
  static const String _kBlockedPubkeysKey = 'nostr_blocked_pubkeys';
  static const String _kHiddenEventsKey = 'nostr_hidden_events';
  static const String _kFollowedPubkeysKey = 'nostr_followed_pubkeys';
  static const String _kKnownFollowersKey = 'nostr_known_followers';
  static const String _kSeenActivityEventsKey = 'nostr_seen_activity_events';
  static const String _kLastActivityCheckKey = 'nostr_last_activity_check';
  static const String _kActivityBaselineOwnerKey =
      'nostr_activity_baseline_owner';
  static const int _kMaxAuthorsPerFilter = 150;
  static const int _kMaxSeenActivityIds = 500;

  // Static list of 6 reliable public Nostr relays.
  final List<String> _defaultRelays = <String>[
    'wss://relay.primal.net',
    'wss://nos.lol',
    'wss://relay.damus.io',
    'wss://nostr.mom',
    'wss://nostr.bitcoiner.social',
    'wss://relay.snort.social',
  ];

  // Dedicated Nostr profile indexer relays (kind 0, 3, 10002).
  // Queried as a fast fallback whenever general feed relays do not store an
  // author's kind-0 profile metadata (e.g. profiles archived on purplepag.es).
  final List<String> _metadataIndexerRelays = <String>[
    'wss://purplepag.es',
    'wss://user.kindpag.es',
    'wss://indexer.coracle.social',
  ];

  // Static list of reliable Blossom servers for image hosting.
  final List<String> _defaultBlossomServers = <String>[
    'https://blossom.primal.net',
    'https://blossom.nostr.build',
    'https://files.sovbit.host',
  ];

  // --- SIGNALS ---

  // String Signal to track npub.
  final Signal<String?> sNpub = Signal<String?>(
    null,
    options: const SignalOptions<String?>(name: 'sNpub'),
  );
  // ONLY track if nsec is available, this is a SECRET, DO NOT TRACK.
  final Signal<bool> sNsec = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sNsec'),
  );

  // Metadata Signal for own profile metadata.
  final Signal<Metadata?> sMetadata = Signal<Metadata?>(
    null,
    options: const SignalOptions<Metadata?>(name: 'sMetadata'),
  );

  // Signal<List<Nip01Event>> for Feed Events.
  final Signal<List<Nip01Event>> sFeedEvents = Signal<List<Nip01Event>>(
    <Nip01Event>[],
    options: const SignalOptions<List<Nip01Event>>(name: 'sFeedEvents'),
  );

  // Signal for Metadata Map (pubkey -> Metadata).
  final Signal<Map<String, Metadata>> sFeedMetadata =
      Signal<Map<String, Metadata>>(
        <String, Metadata>{},
        options: const SignalOptions<Map<String, Metadata>>(
          name: 'sFeedMetadata',
        ),
      );

  // Signal for Comments of the currently opened WorkoutNote.
  final Signal<List<Nip01Event>> sActiveWorkoutComments =
      Signal<List<Nip01Event>>(
        <Nip01Event>[],
        options: const SignalOptions<List<Nip01Event>>(
          name: 'sActiveWorkoutComments',
        ),
      );

  // Signal to keep track of reactions to every WorkoutNote on screen.
  final Signal<Map<String, Set<String>>> sFeedReactions =
      Signal<Map<String, Set<String>>>(
        <String, Set<String>>{},
        options: const SignalOptions<Map<String, Set<String>>>(
          name: 'sFeedReactions',
        ),
      );

  // Signal to keep track of comments to every WorkoutNote on screen.
  final Signal<Map<String, Set<String>>> sFeedComments =
      Signal<Map<String, Set<String>>>(
        <String, Set<String>>{},
        options: const SignalOptions<Map<String, Set<String>>>(
          name: 'sFeedComments',
        ),
      );

  // Bool Signal to track feed loading state.
  final Signal<bool> sLoadingFeed = Signal<bool>(
    false,
    options: const SignalOptions<bool>(name: 'sLoadingFeed'),
  );

  // Set of locally blocked Nostr author pubkeys (hex).
  final Signal<Set<String>> sBlockedPubkeys = Signal<Set<String>>(
    <String>{},
    options: const SignalOptions<Set<String>>(name: 'sBlockedPubkeys'),
  );

  // Set of locally reported/hidden Nostr event IDs.
  final Signal<Set<String>> sHiddenEventIds = Signal<Set<String>>(
    <String>{},
    options: const SignalOptions<Set<String>>(name: 'sHiddenEventIds'),
  );

  // Set of followed Nostr pubkeys (hex) synced via NIP-02 (kind 3).
  final Signal<Set<String>> sFollowedPubkeys = Signal<Set<String>>(
    <String>{},
    options: const SignalOptions<Set<String>>(name: 'sFollowedPubkeys'),
  );

  // Pubkeys with an in-flight follow/unfollow broadcast (prevents double-taps).
  final Signal<Set<String>> sFollowBusyPubkeys = Signal<Set<String>>(
    <String>{},
    options: const SignalOptions<Set<String>>(name: 'sFollowBusyPubkeys'),
  );

  // Unread in-app GYMPLY Nostr activity (followers, workout likes & replies).
  final Signal<List<NostrActivityItem>> sUnreadActivity =
      Signal<List<NostrActivityItem>>(
        <NostrActivityItem>[],
        options: const SignalOptions<List<NostrActivityItem>>(
          name: 'sUnreadActivity',
        ),
      );

  // --- SUBSCRIPTIONS & INTERNAL STATE ---

  StreamSubscription<Nip01Event>? _feedSubscription;
  final List<StreamSubscription<Nip01Event>> _followingFeedSubscriptions =
      <StreamSubscription<Nip01Event>>[];
  StreamSubscription<Nip01Event>? _reactionSubscription;
  StreamSubscription<Nip01Event>? _commentSubscription;
  Timer? _engagementDebounce;

  Nip01Event? _latestContactListEvent;
  final Set<String> _metadataInFlight = <String>{};
  final Map<String, Nip01Event> _ownWorkoutsById = <String, Nip01Event>{};

  // Persisted activity baseline state so only genuinely new activity alerts.
  String? _activityBaselineOwner;
  int _lastActivityCheck = 0;
  Set<String> _knownFollowerPubkeys = <String>{};
  Set<String> _seenActivityEventIds = <String>{};
  bool _isCheckingActivity = false;
  DateTime? _lastActivityPollAt;

  // --- METHODS ---

  // Initialize Nostr service (ndk package).
  Future<void> init() async {
    // Set npub/nsec Signals from FlutterSecureStorage.
    final String? npub = await _storage.read(key: 'nostr_npub');
    final String? nsec = await _storage.read(key: 'nostr_nsec');

    // Set Signals, keep nsec SECRET.
    sNpub.value = npub;
    sNsec.value = nsec != null;

    // Load locally blocked users, cached follows, and activity baseline.
    await _loadModerationLists();
    await _loadFollowAndActivityState();

    // Reactive effect to handle login/metadata when online.
    effect(() async {
      final bool online = sIsOnline.value;
      final String? currentNpub = sNpub.value;

      // Only initialize NDK if we have an account and are online.
      if (online && currentNpub != null) {
        final String pubkeyHex = Nip19.decode(currentNpub);

        // Only login if NDK doesn't have the account yet.
        if (_ndkInstance == null || !_ndk.accounts.hasAccount(pubkeyHex)) {
          final String? currentNsec = await getNsec();
          await _loginToNdk(currentNpub, currentNsec);
          _logger.i('NostrService: Logged in reactively (Online: $online)');
        }

        // Fetch metadata silently in background.
        if (sMetadata.value == null) {
          await fetchMetadata(silent: true);
        }

        // Refresh NIP-02 contact list and check for new in-app activity.
        unawaited(fetchFollowedPubkeys());
        unawaited(checkForNewActivity());
      }
    });

    _logger.i('NostrService: Initialized (Keys: ${npub != null})');
  }

  // Login to Nostr with npub/nsec.
  Future<void> _loginToNdk(String npub, String? nsec) async {
    final String pubkeyHex = Nip19.decode(npub);

    // If npub already exists in NDK, remove it first.
    // Fixes 'npub already present'.
    if (_ndk.accounts.hasAccount(pubkeyHex)) {
      _ndk.accounts.removeAccount(pubkey: pubkeyHex);
    }

    if (nsec != null) {
      // Login with nsec.
      final String privkeyHex = Nip19.decode(nsec);
      _ndk.accounts.loginPrivateKey(pubkey: pubkeyHex, privkey: privkeyHex);
    } else {
      // Login with npub.
      _ndk.accounts.loginPublicKey(pubkey: pubkeyHex);
    }
  }

  // Load profile for a specific pubkey (hex or npub), falling back to
  // dedicated Nostr profile indexer relays (e.g. purplepag.es) if general
  // feed relays do not hold a kind-0 profile event for this author.
  Future<Metadata?> getMetadataForPubkey(
    String pubkey, {
    bool silent = false,
  }) async {
    final String hex = pubkey.startsWith('npub')
        ? Nip19.decode(pubkey)
        : pubkey;
    try {
      // 1. Try NDK cache + general relays first.
      Metadata? meta;
      try {
        meta = await _ndk.metadata
            .loadMetadata(hex)
            .timeout(const Duration(seconds: 5));
      } on Object catch (e) {
        _logger.w('Primary metadata lookup failed for $pubkey: $e');
      }

      if (_hasUsableProfileMetadata(meta)) {
        return meta;
      }

      // 2. Fallback to dedicated profile indexer relays (kind 0).
      final Metadata? indexedMeta = await _fetchMetadataFromIndexers(hex);
      return indexedMeta ?? meta;
    } on Object catch (e) {
      // Log error.
      _logger.w('Failed to load metadata for $pubkey: $e');

      // Show toast to user if not silent.
      if (!silent) {
        ToastService.showError(title: 'Error Loading Metadata', subtitle: '$e');
      }

      return null;
    }
  }

  bool _hasUsableProfileMetadata(Metadata? meta) {
    if (meta == null) return false;
    final bool hasName =
        (meta.name?.trim().isNotEmpty ?? false) ||
        (meta.displayName?.trim().isNotEmpty ?? false);
    final bool hasPicture = meta.picture?.trim().isNotEmpty ?? false;
    return hasName || hasPicture;
  }

  // Queries dedicated profile indexer relays directly for the newest kind-0
  // metadata event of [pubkeyHex].
  Future<Metadata?> _fetchMetadataFromIndexers(String pubkeyHex) async {
    try {
      final List<Nip01Event> events = await _ndk.requests
          .query(
            name: 'gymply-metadata-indexer',
            explicitRelays: _metadataIndexerRelays,
            cacheRead: false,
            timeout: const Duration(seconds: 4),
            filter: Filter(
              kinds: <int>[Metadata.kKind],
              authors: <String>[pubkeyHex],
              limit: 3,
            ),
          )
          .future
          .timeout(const Duration(seconds: 5));

      Nip01Event? newest;
      for (final Nip01Event event in events) {
        if (event.kind != Metadata.kKind || event.pubKey != pubkeyHex) {
          continue;
        }
        if (newest == null || event.createdAt > newest.createdAt) {
          newest = event;
        }
      }
      if (newest == null) return null;
      return Metadata.fromEvent(newest);
    } on Object catch (e) {
      _logger.w('Indexer metadata fallback failed for $pubkeyHex: $e');
      return null;
    }
  }

  // Load OWN metadata and keep sFeedMetadata in sync so own posts render
  // immediately without a duplicate metadata round-trip.
  Future<void> fetchMetadata({bool silent = false}) async {
    if (sNpub.value == null) return;

    // Use npub to load metadata.
    final Metadata? meta = await getMetadataForPubkey(
      sNpub.value!,
      silent: silent,
    );
    if (meta != null) {
      // Set Signal with fetched metadata.
      sMetadata.value = meta;
      final String myPubkey = currentPubkeyHex;
      if (myPubkey.isNotEmpty) {
        final Map<String, Metadata> newMap = Map<String, Metadata>.from(
          sFeedMetadata.value,
        );
        newMap[myPubkey] = meta;
        sFeedMetadata.value = newMap;
      }

      // Log success.
      _logger.i('Metadata fetched successfully: $meta');
    }
  }

  // Publish WorkoutNote using Waterfall Strategy (polite to Nostr servers).
  Future<void> publishWorkoutNote({required Uint8List imageBytes}) async {
    if (!sNsec.value) throw Exception('No Private Key found.');

    // Prepare Waterfall List: Start with more open servers, Primal as fallback.
    final List<String> waterfallServers = List<String>.from(
      _defaultBlossomServers,
    );
    // Shuffle secondary servers to distribute load, but keep list stable
    // for this specific attempt.
    final String firstChoice = waterfallServers.removeAt(0);
    waterfallServers
      ..shuffle()
      ..insert(0, firstChoice);

    BlobUploadResult? success;

    // Iterate through servers one by one until one succeeds.
    for (final String serverUrl in waterfallServers) {
      try {
        _logger.i('NostrService: Attempting upload to $serverUrl');
        final List<BlobUploadResult> results = await _ndk.blossom.uploadBlob(
          data: imageBytes,
          serverUrls: <String>[serverUrl],
          contentType: 'image/png',
        );

        if (results.isNotEmpty) {
          final BlobUploadResult result = results.first;
          if (result.success && result.descriptor != null) {
            success = result;
            _logger.i('NostrService: Successfully uploaded to $serverUrl');
            break;
          } else {
            _logger.w(
              'NostrService: Server $serverUrl returned failure. '
              'Message: ${result.error}',
            );
          }
        } else {
          _logger.w('NostrService: Server $serverUrl returned empty results.');
        }
      } on Object catch (e) {
        // If the error message is "STATUS: 201", it actually succeeded.
        // This is a workaround for a bug in the ndk package (v0.8.1).
        if (e.toString().contains('STATUS: 201')) {
          _logger.i(
            'NostrService: Successfully uploaded to $serverUrl (Handled 201)',
          );

          // Since the ndk package didn't return the descriptor, we reconstruct
          // the URL using the Blossom standard: server_url/sha256_hash.png
          final String hash = sha256.convert(imageBytes).toString();
          success = BlobUploadResult(
            serverUrl: serverUrl,
            success: true,
            descriptor: BlobDescriptor(
              url: '$serverUrl/$hash.png',
              sha256: hash,
              size: imageBytes.length,
              type: 'image/png',
              uploaded: DateTime.now(),
            ),
          );
          break;
        }

        // Log detailed error.
        _logger.w('NostrService: Upload failed for $serverUrl: $e');
      }
    }

    // If none of servers returns success, operation fails.
    if (success == null) {
      // Log error (NOW it's an error).
      _logger.e('Image upload failed across all servers.');

      // Show toast to user.
      ToastService.showError(
        title: 'Image Upload Failed',
        subtitle: 'None of the Nostr Blossom servers accepted the upload.',
      );

      // Throw.
      throw Exception('Image upload failed.');
    }

    final String imageUrl = success.descriptor!.url;

    // Log which server was used.
    _logger.i('Image uploaded successfully to: $imageUrl');

    // Create Nip01Event. Specifically use kGymplyWorkoutKind, and GYMPLY tags.
    final Nip01Event event = Nip01Event(
      pubKey: Nip19.decode(sNpub.value!),
      kind: kGymplyWorkoutKind,
      content: jsonEncode(<String, dynamic>{
        'image': imageUrl,
        'app': 'GYMPLY.',
      }),
      createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      tags: <List<String>>[
        <String>['t', 'gymply'],
      ],
    );

    // Broadcast event to relays (UI caller shows the single 'Posted to Feed!'
    // confirmation toast so users never see duplicate toasts).
    unawaited(
      _ndk.broadcast.broadcast(nostrEvent: event).broadcastDoneFuture.then((_) {
        _logger.i('Workout post broadcast confirmed by relays.');
      }),
    );

    // Instant UI injection (no need to refresh feed) and cache as own workout.
    _ownWorkoutsById[event.id] = event;
    sFeedEvents.value = NostrFeedHelper.sortFeedEvents(
      <Nip01Event>[event, ...sFeedEvents.value],
      followedPubkeys: sFollowedPubkeys.value,
      myPubkey: currentPubkeyHex,
    );
  }

  // Publish a Comment (Kind 1).
  Future<void> sendComment({
    required String content,
    required String rootId,
    required String rootAuthorPubKey,
    String? replyToId,
    String? replyToPubKey,
  }) async {
    if (!sNsec.value) throw Exception('No Private Key found.');

    final Nip01Event event = Nip01Event(
      pubKey: Nip19.decode(sNpub.value!),
      kind: 1,
      content: content,
      createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      tags: <List<String>>[
        <String>['e', rootId, '', 'root'],
        <String>['p', rootAuthorPubKey],
        if (replyToId != null) <String>['e', replyToId, '', 'reply'],
        if (replyToPubKey != null) <String>['p', replyToPubKey],
        <String>['t', 'gymply'],
      ],
    );

    // --- OPTIMISTIC UI UPDATES ---

    // 1. Update Active Modal List.
    if (!sActiveWorkoutComments.value.any((Nip01Event e) => e.id == event.id)) {
      final List<Nip01Event> newList =
          <Nip01Event>[...sActiveWorkoutComments.value, event]..sort(
            (Nip01Event a, Nip01Event b) => a.createdAt.compareTo(b.createdAt),
          );
      sActiveWorkoutComments.value = newList;
    }

    // 2. Update Feed Counter.
    final Map<String, Set<String>> currentComments = sFeedComments.value;
    final Set<String> eventComments = Set<String>.from(
      currentComments[rootId] ?? <String>{},
    );

    if (eventComments.add(event.id)) {
      final Map<String, Set<String>> newMap = Map<String, Set<String>>.from(
        currentComments,
      );
      newMap[rootId] = eventComments;
      sFeedComments.value = newMap;
    }

    // --- BROADCAST ---

    try {
      await _ndk.broadcast.broadcast(nostrEvent: event).broadcastDoneFuture;

      // Fetch metadata for the commenter (me).
      await resolveMetadataIfNeeded(event.pubKey);

      _logger.i('Comment broadcasted successfully');
    } on Object catch (e) {
      _logger.e('Failed to send comment: $e');
      ToastService.showError(title: 'Comment Failed', subtitle: '$e');
    }
  }

  // Delete a Comment.
  Future<void> deleteComment(String commentId, String workoutId) async {
    if (!sNsec.value) return;

    // --- OPTIMISTIC UI UPDATES ---

    // 1. Remove from Modal List.
    final List<Nip01Event> modalComments = List<Nip01Event>.from(
      sActiveWorkoutComments.value,
    )..removeWhere((Nip01Event e) => e.id == commentId);
    sActiveWorkoutComments.value = modalComments;

    // 2. Decrement Feed Counter.
    final Map<String, Set<String>> currentComments = sFeedComments.value;
    if (currentComments.containsKey(workoutId)) {
      final Set<String> eventComments = Set<String>.from(
        currentComments[workoutId]!,
      );
      if (eventComments.remove(commentId)) {
        final Map<String, Set<String>> newMap = Map<String, Set<String>>.from(
          currentComments,
        );
        if (eventComments.isEmpty) {
          newMap.remove(workoutId);
        } else {
          newMap[workoutId] = eventComments;
        }
        sFeedComments.value = newMap;
      }
    }

    // --- BROADCAST DELETION (Kind 5) ---

    final Nip01Event deletionEvent = Nip01Event(
      pubKey: Nip19.decode(sNpub.value!),
      kind: 5,
      content: 'Comment deleted in GYMPLY.',
      createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      tags: <List<String>>[
        <String>['e', commentId],
        <String>['k', '1'],
      ],
    );

    try {
      await _ndk.broadcast
          .broadcast(nostrEvent: deletionEvent)
          .broadcastDoneFuture;
      _logger.i('Comment deletion broadcasted');
    } on Object catch (e) {
      _logger.e('Failed to delete comment: $e');
    }
  }

  // Sends 'Like' (Kind 7, NIP-25) to a WorkoutNote or Comment, tagging the
  // target event's author pubkey so other Nostr clients also notify them.
  Future<void> sendLike(
    String eventId, {
    required String targetPubkey,
    String? rootId,
  }) async {
    if (!sNsec.value) return;

    final String myPubkey = Nip19.decode(sNpub.value!);

    // Optimistic UI update: Add 'like' immediately.
    final Map<String, Set<String>> reactions = Map<String, Set<String>>.from(
      sFeedReactions.value,
    );
    final Set<String> eventLikes = Set<String>.from(
      reactions[eventId] ?? <String>{},
    );

    // Return if already liked.
    if (eventLikes.contains(myPubkey)) return;

    eventLikes.add(myPubkey);
    reactions[eventId] = eventLikes;
    sFeedReactions.value = reactions;

    // Create Kind 7 'Like' event (NIP-25).
    final Nip01Event event = Nip01Event(
      pubKey: myPubkey,
      kind: 7,
      content: '+',
      createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      tags: <List<String>>[
        <String>['e', eventId],
        <String>['p', targetPubkey],
        if (rootId != null && rootId != eventId)
          <String>['e', rootId, '', 'root'],
      ],
    );

    // Broadcast to relays.
    try {
      await _ndk.broadcast.broadcast(nostrEvent: event).broadcastDoneFuture;

      // Log success.
      _logger.i("'Like' Reaction broadcasted for event: $eventId");
    } on Object catch (e) {
      // Log error.
      _logger.e('Failed to send reaction: $e');

      // Show toast to user.
      ToastService.showError(title: "Reaction 'Like' Failed", subtitle: '$e');
    }
  }

  // Delete WorkoutNote by sending Kind 5 (Event Deletion) event.
  Future<void> deleteWorkoutNote(String eventId) async {
    // Only users with a private key (nsec) can delete their own events.
    if (!sNsec.value) return;

    // Optimistic UI update: Remove from sFeedEvents, own-workout cache, and
    // any unread activity referencing this deleted workout.
    _ownWorkoutsById.remove(eventId);
    final List<Nip01Event> events = List<Nip01Event>.from(sFeedEvents.value)
      ..removeWhere((Nip01Event e) {
        return e.id == eventId;
      });
    sFeedEvents.value = events;
    final List<NostrActivityItem> remainingActivity = sUnreadActivity.value
        .where((NostrActivityItem item) => item.workoutEventId != eventId)
        .toList();
    if (remainingActivity.length != sUnreadActivity.value.length) {
      sUnreadActivity.value = remainingActivity;
    }

    // Refresh reaction subscription to exclude the deleted event.
    _updateEngagementSubscription();

    // Create Kind 5 deletion event.
    final Nip01Event deletionEvent = Nip01Event(
      pubKey: Nip19.decode(sNpub.value!),
      kind: 5,
      content: 'Deleted by user in GYMPLY.',
      createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      tags: <List<String>>[
        <String>['e', eventId],
        <String>['k', '$kGymplyWorkoutKind'],
      ],
    );

    // Broadcast to relays.
    try {
      await _ndk.broadcast
          .broadcast(nostrEvent: deletionEvent)
          .broadcastDoneFuture;

      // Log success.
      _logger.i('Deletion request (Kind 5) broadcasted for event: $eventId');

      // Show toast to user.
      ToastService.showSuccess(
        title: 'Deletion Requested',
        subtitle: 'Nostr deletion event created',
      );
    } on Object catch (e) {
      // Log error.
      _logger.e('Failed to broadcast deletion request: $e');

      // Show toast to user.
      ToastService.showError(title: 'Deletion Request Failed', subtitle: '$e');
    }
  }

  // --- FEED LOGIC ---

  /// Hex public key of the currently signed-in Nostr account, or an empty
  /// string when signed out (never throws on malformed keys).
  String get currentPubkeyHex {
    final String? npub = sNpub.value;
    if (npub == null) return '';
    try {
      return Nip19.decode(npub);
    } on Object catch (_) {
      return '';
    }
  }

  // Re-sorts the in-memory feed so followed users and own posts stay on top.
  void _resortFeedEvents() {
    if (sFeedEvents.value.isEmpty) return;
    sFeedEvents.value = NostrFeedHelper.sortFeedEvents(
      sFeedEvents.value,
      followedPubkeys: sFollowedPubkeys.value,
      myPubkey: currentPubkeyHex,
    );
  }

  // Handles an incoming GYMPLY workout event from either the priority
  // (following + own) subscription or the global subscription.
  Future<void> _handleFeedEvent(Nip01Event event) async {
    // Skip posts from locally blocked users or reported events.
    if (sBlockedPubkeys.value.contains(event.pubKey) ||
        sHiddenEventIds.value.contains(event.id)) {
      return;
    }

    // Cache own workouts for activity resolution.
    if (currentPubkeyHex.isNotEmpty && event.pubKey == currentPubkeyHex) {
      _ownWorkoutsById[event.id] = event;
    }

    // Duplicate Check: Process only unique IDs.
    if (!sFeedEvents.value.any((Nip01Event e) => e.id == event.id)) {
      sFeedEvents.value = NostrFeedHelper.sortFeedEvents(
        <Nip01Event>[event, ...sFeedEvents.value],
        followedPubkeys: sFollowedPubkeys.value,
        myPubkey: currentPubkeyHex,
      );

      // Fetch user's name/avatar and refresh listeners.
      unawaited(resolveMetadataIfNeeded(event.pubKey));

      // Debounce the engagement subscription update.
      _engagementDebounce?.cancel();
      _engagementDebounce = Timer(
        const Duration(seconds: 2),
        _updateEngagementSubscription,
      );
    }

    // Loading State Cleanup.
    if (sLoadingFeed.value && sFeedEvents.value.isNotEmpty) {
      sLoadingFeed.value = false;
    }
  }

  Future<void> _cancelFollowingFeedSubscriptions() async {
    for (final StreamSubscription<Nip01Event> sub
        in _followingFeedSubscriptions) {
      await sub.cancel();
    }
    _followingFeedSubscriptions.clear();
  }

  // Subscribes specifically to workouts from followed users (plus own
  // workouts) so they are always fetched even when older than the latest 50
  // global posts.
  void _startFollowingFeedSubscriptions() {
    if (!sIsOnline.value) return;
    final String myPubkey = currentPubkeyHex;
    final Set<String> priorityAuthors = Set<String>.from(
      sFollowedPubkeys.value,
    );
    if (myPubkey.isNotEmpty) {
      priorityAuthors.add(myPubkey);
    }
    priorityAuthors.removeAll(sBlockedPubkeys.value);
    if (priorityAuthors.isEmpty) return;

    final List<String> authorList = priorityAuthors.toList();
    for (int i = 0; i < authorList.length; i += _kMaxAuthorsPerFilter) {
      final int end = (i + _kMaxAuthorsPerFilter).clamp(0, authorList.length);
      final List<String> chunk = authorList.sublist(i, end);
      final StreamSubscription<Nip01Event> sub = _ndk.requests
          .subscription(
            name: 'gymply-following-feed-$i',
            filter: Filter(
              kinds: <int>[kGymplyWorkoutKind],
              authors: chunk,
              limit: 50,
            ),
          )
          .stream
          .listen(
            (Nip01Event event) {
              unawaited(_handleFeedEvent(event));
            },
            onError: (Object e) {
              _logger.e('NostrService: Following feed subscription error: $e');
            },
          );
      _followingFeedSubscriptions.add(sub);
    }
  }

  // Set up Nostr subscriptions for GYMPLY workout events (priority + global).
  void startFeedSubscriptions() {
    // Prevent multiple simultaneous subscriptions.
    if (_feedSubscription != null) return;

    // Don't start if offline.
    if (!sIsOnline.value) return;

    // Set Signal.
    sLoadingFeed.value = true;

    // 1. Start priority subscription for followed users + own workouts.
    _startFollowingFeedSubscriptions();

    // 2. Request global subscription for Kind 6742 (GYMPLY Workouts): 50 max.
    _feedSubscription = _ndk.requests
        .subscription(
          name: 'gymply-global-feed',
          filter: Filter(kinds: <int>[kGymplyWorkoutKind], limit: 50),
        )
        .stream
        .listen(
          (Nip01Event event) {
            unawaited(_handleFeedEvent(event));
          },
          onError: (Object e) {
            _logger.e('NostrService: Feed subscription error: $e');
          },
        );

    // If no events are found after 5 seconds, stop the spinner.
    Future<void>.delayed(const Duration(seconds: 5), () {
      if (sLoadingFeed.value) {
        sLoadingFeed.value = false;
      }
    });
  }

  // Update subscription for reactions and comments to match currently
  // visible posts.
  void _updateEngagementSubscription() {
    // Cancel previous subscription to prevent duplicate listeners.
    unawaited(_reactionSubscription?.cancel());

    // Gather IDs of all WorkoutNotes currently in our feed signal.
    final List<String> eventIds = sFeedEvents.value.map((Nip01Event e) {
      return e.id;
    }).toList();

    // No posts, no subscription.
    if (eventIds.isEmpty) return;

    // Request subscription for Kind 7 (Reactions) and Kind 1 (Comments)
    // filtered by event IDs.
    _reactionSubscription = _ndk.requests
        .subscription(
          name: 'gymply-engagement',
          filter: Filter(kinds: <int>[1, 7], eTags: eventIds),
        )
        .stream
        .listen((Nip01Event event) {
          // Skip engagement from blocked users or hidden events.
          if (sBlockedPubkeys.value.contains(event.pubKey) ||
              sHiddenEventIds.value.contains(event.id)) {
            return;
          }

          // Find 'e' tag to id which WorkoutNote this event belongs to.
          final List<String> eTag = event.tags.firstWhere(
            (List<String> t) {
              return t.length >= 2 && t[0] == 'e';
            },
            orElse: () {
              return <String>[];
            },
          );

          if (eTag.isEmpty) return;
          final String targetEventId = eTag[1];

          // Handle Reactions (Kind 7).
          if (event.kind == 7 &&
              (event.content == '+' || event.content.isEmpty)) {
            final Map<String, Set<String>> reactions =
                Map<String, Set<String>>.from(sFeedReactions.value);
            final Set<String> eventLikes = Set<String>.from(
              reactions[targetEventId] ?? <String>{},
            )..add(event.pubKey);

            reactions[targetEventId] = eventLikes;
            sFeedReactions.value = reactions;

            // Fetch metadata for the person who liked.
            unawaited(resolveMetadataIfNeeded(event.pubKey));
          }
          // Handle Comments (Kind 1).
          else if (event.kind == 1) {
            final Map<String, Set<String>> currentComments =
                sFeedComments.value;
            final Set<String> eventComments = Set<String>.from(
              currentComments[targetEventId] ?? <String>{},
            );

            if (eventComments.add(event.id)) {
              final Map<String, Set<String>> newMap =
                  Map<String, Set<String>>.from(currentComments);
              newMap[targetEventId] = eventComments;
              sFeedComments.value = newMap;
            }
          }
        });
  }

  // Subscribe to comments for a specific post.
  void startCommentSubscription(String eventId) {
    unawaited(_commentSubscription?.cancel());
    sActiveWorkoutComments.value = <Nip01Event>[];

    _commentSubscription = _ndk.requests
        .subscription(
          name: 'gymply-comments-$eventId',
          filter: Filter(kinds: <int>[1, 7], eTags: <String>[eventId]),
        )
        .stream
        .listen((Nip01Event event) async {
          // Skip comments and reactions from blocked users or hidden events.
          if (sBlockedPubkeys.value.contains(event.pubKey) ||
              sHiddenEventIds.value.contains(event.id)) {
            return;
          }

          // Handle Comments (Kind 1).
          if (event.kind == 1) {
            if (!sActiveWorkoutComments.value.any(
              (Nip01Event e) => e.id == event.id,
            )) {
              final List<Nip01Event> newList =
                  <Nip01Event>[...sActiveWorkoutComments.value, event]..sort(
                    (Nip01Event a, Nip01Event b) =>
                        a.createdAt.compareTo(b.createdAt),
                  );
              sActiveWorkoutComments.value = newList;
              await resolveMetadataIfNeeded(event.pubKey);
            }
          }
          // Handle Reactions (Kind 7) to comments.
          else if (event.kind == 7 &&
              (event.content == '+' || event.content.isEmpty)) {
            final List<String> eTag = event.tags.firstWhere(
              (List<String> t) => t.length >= 2 && t[0] == 'e',
              orElse: () => <String>[],
            );

            if (eTag.isNotEmpty) {
              final String targetId = eTag[1];
              final Map<String, Set<String>> reactions =
                  Map<String, Set<String>>.from(sFeedReactions.value);
              final Set<String> eventLikes = Set<String>.from(
                reactions[targetId] ?? <String>{},
              )..add(event.pubKey);

              if (reactions[targetId]?.length != eventLikes.length) {
                reactions[targetId] = eventLikes;
                sFeedReactions.value = reactions;
              }
            }
          }
        });
  }

  void stopCommentSubscription() {
    unawaited(_commentSubscription?.cancel());
    _commentSubscription = null;
    sActiveWorkoutComments.value = <Nip01Event>[];
  }

  // Lazily resolve profile metadata for a pubkey without duplicate requests
  // or user-facing error toasts (safe for scrolling large Following lists).
  Future<void> resolveMetadataIfNeeded(String pubkey) async {
    if (pubkey.isEmpty ||
        sFeedMetadata.value.containsKey(pubkey) ||
        _metadataInFlight.contains(pubkey) ||
        !sIsOnline.value) {
      return;
    }

    _metadataInFlight.add(pubkey);
    try {
      final Metadata? meta = await getMetadataForPubkey(pubkey, silent: true);
      if (meta != null) {
        final Map<String, Metadata> newMap = Map<String, Metadata>.from(
          sFeedMetadata.value,
        );
        newMap[pubkey] = meta;
        sFeedMetadata.value = newMap;
      }
    } on Object catch (e) {
      _logger.w('Could not resolve metadata for $pubkey: $e');
    } finally {
      _metadataInFlight.remove(pubkey);
    }
  }

  // Kill subscriptions.
  // Initiate `.cancel()` and null the fields synchronously BEFORE awaiting so
  // an immediate remount (such as a foldable switching phone <-> tablet
  // scaffold trees) can start fresh subscriptions without racing with teardown.
  Future<void> stopFeedSubscriptions() async {
    _engagementDebounce?.cancel();
    final Future<void>? cancelFeed = _feedSubscription?.cancel();
    final Future<void>? cancelReaction = _reactionSubscription?.cancel();
    final List<Future<void>> cancelFollowing = _followingFeedSubscriptions
        .map((StreamSubscription<Nip01Event> sub) => sub.cancel())
        .toList();
    _feedSubscription = null;
    _reactionSubscription = null;
    _followingFeedSubscriptions.clear();

    await cancelFeed;
    await Future.wait(cancelFollowing);
    await cancelReaction;
  }

  // Refresh Feed.
  Future<void> refreshFeed() async {
    sFeedEvents.value = <Nip01Event>[];
    sFeedReactions.value = <String, Set<String>>{};
    sFeedComments.value = <String, Set<String>>{};
    await stopFeedSubscriptions();
    startFeedSubscriptions();
    unawaited(checkForNewActivity(force: true));
  }

  // --- OTHERS ---

  // Publishe NIP-65 Relay List (Kind 10002).
  // This tells other Nostr clients where to find GYMPLY posts and where to
  // send messages (replies/likes).
  Future<void> publishRelayList() async {
    // Only users with an nsec (private key) can sign and publish their
    // relay list.
    if (!sNsec.value) return;

    final String myPubkey = Nip19.decode(sNpub.value!);

    // Construct the NIP-65 tags.
    // Standard format: ['r', 'wss://relay.url', 'read'|'write' (optional)].
    // By omitting the 3rd parameter, we signal that these relays are for BOTH.
    final List<List<String>> tags = _defaultRelays.map((String url) {
      return <String>['r', url];
    }).toList();

    final Nip01Event relayListEvent = Nip01Event(
      pubKey: myPubkey,
      kind: 10002,
      content: '',
      createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      tags: tags,
    );

    try {
      // Broadcast NIP-65 relay list to both GYMPLY's default relays and
      // dedicated profile indexers (purplepag.es, user.kindpag.es, etc.) so
      // newly generated accounts remain globally discoverable.
      await _ndk.broadcast
          .broadcast(
            nostrEvent: relayListEvent,
            specificRelays: <String>{
              ..._defaultRelays,
              ..._metadataIndexerRelays,
            },
          )
          .broadcastDoneFuture;
      _logger.i('NIP-65 Relay list successfully published to the network.');
    } on Object catch (e) {
      // We log this as a warning but don't interrupt the user, as the app
      // will still function using bootstrap defaults.
      _logger.w('Relay list publication deferred: $e');
    }
  }

  Future<void> updateMetadata(Metadata metadata) async {
    // Illegal action.
    if (sNpub.value == null) return;

    // Broadcast metadata update to the user's write relays + bootstrap relays.
    final Metadata updated = await _ndk.metadata.broadcastMetadata(metadata);

    // Mirror the kind-0 profile to dedicated profile indexers (purplepag.es,
    // user.kindpag.es, indexer.coracle.social) so brand-new GYMPLY accounts
    // are archived permanently even if large relays spam-filter 0-follower
    // profiles.
    unawaited(
      _ndk.broadcast
          .broadcast(
            nostrEvent: updated.toEvent(),
            specificRelays: _metadataIndexerRelays,
          )
          .broadcastDoneFuture
          .then(
            (_) {},
            onError: (Object e) {
              _logger.w('Profile indexer mirror skipped: $e');
            },
          ),
    );

    // Best Practice: Also broadcast relay list (NIP-65) whenever profile is
    // updated to ensure global discoverability.
    unawaited(publishRelayList());

    // Set Signals (keep sFeedMetadata in sync with own updated profile).
    sMetadata.value = updated;
    final String myPubkey = currentPubkeyHex;
    if (myPubkey.isNotEmpty) {
      final Map<String, Metadata> newMap = Map<String, Metadata>.from(
        sFeedMetadata.value,
      );
      newMap[myPubkey] = updated;
      sFeedMetadata.value = newMap;
    }

    // Log success.
    _logger.i('Metadata updated successfully');

    // Show toast to user.
    ToastService.showSuccess(
      title: 'Metadata Updated',
      subtitle: 'Your profile has been updated',
    );
  }

  // Create NEW Nostr user.
  Future<bool> generateKeys() async {
    try {
      // Create new key pair (npub & nsec).
      final KeyPair keyPair = Bip340.generatePrivateKey();

      // Write to FlutterSecureStorage.
      await _storage.write(key: 'nostr_npub', value: keyPair.publicKeyBech32);
      await _storage.write(key: 'nostr_nsec', value: keyPair.privateKeyBech32);

      // Set Signals.
      sNpub.value = keyPair.publicKeyBech32;
      sNsec.value = true;

      // Reset follow/activity state for newly generated account.
      await _resetFollowAndActivityState();

      // Login to NDK with new keys.
      await _loginToNdk(sNpub.value!, keyPair.privateKeyBech32);

      // Fetch OWN metadata.
      await fetchMetadata();

      // One-time relay list publication for new users.
      unawaited(publishRelayList());
      unawaited(fetchFollowedPubkeys());
      unawaited(checkForNewActivity(force: true));

      // Log success.
      _logger.i('Keys generated successfully');

      // Show toast to user.
      ToastService.showSuccess(
        title: 'Keys Generated',
        subtitle: 'You now have complete access to Nostr',
      );

      return true;
    } on Object catch (e) {
      // Log error.
      _logger.e('Error generating keys: $e');

      // Show toast to user.
      ToastService.showError(title: 'Error Generating Keys', subtitle: '$e');

      return false;
    }
  }

  // Import existing Nostr user.
  Future<bool> useExistingKeys(String input) async {
    final String cleanInput = input.trim();

    try {
      // User input is nsec.
      if (Nip19.isPrivateKey(cleanInput)) {
        final String privHex = Nip19.decode(cleanInput);
        final String pubHex = Bip340.getPublicKey(privHex);
        final String npub = Nip19.encodePubKey(pubHex);

        // Store in FlutterSecureStorage.
        await _storage.write(key: 'nostr_npub', value: npub);
        await _storage.write(key: 'nostr_nsec', value: cleanInput);

        // Set Signals.
        sNpub.value = npub;
        sNsec.value = true;
      }
      // User input is npub.
      else if (Nip19.isPubkey(cleanInput)) {
        // Store in FlutterSecureStorage.
        await _storage.write(key: 'nostr_npub', value: cleanInput);
        await _storage.delete(key: 'nostr_nsec');

        // Set Signals.
        sNpub.value = cleanInput;
        sNsec.value = false;
      } else {
        return false;
      }

      // Reset cached follow/activity state when switching accounts.
      await _resetFollowAndActivityState();

      // Login to NDK.
      await _loginToNdk(sNpub.value!, sNsec.value ? cleanInput : null);

      // Fetch OWN metadata.
      await fetchMetadata();

      // One-time relay list publication for new users.
      unawaited(publishRelayList());
      unawaited(fetchFollowedPubkeys());
      unawaited(checkForNewActivity(force: true));

      // Log success.
      _logger.i('Keys imported successfully');

      // Show toast to user.
      ToastService.showSuccess(
        title: 'Keys Imported',
        subtitle: 'You now have complete access to Nostr',
      );

      return true;
    } on Object catch (e) {
      // Log error.
      _logger.e('Error using existing keys: $e');

      // Show toast to user.
      ToastService.showError(title: 'Error Importing Keys', subtitle: '$e');

      return false;
    }
  }

  // Delete keys from device (removes Feed tab).
  Future<void> logout() async {
    // Delete keys from FlutterSecureStorage.
    await _storage.delete(key: 'nostr_npub');
    await _storage.delete(key: 'nostr_nsec');
    await _resetFollowAndActivityState();

    // Logout from NDK.
    _ndk.accounts.logout();

    // Set Signals.
    sNpub.value = null;
    sNsec.value = false;
    sMetadata.value = null;
    sFeedEvents.value = <Nip01Event>[];
    sFeedMetadata.value = <String, Metadata>{};
    sFeedReactions.value = <String, Set<String>>{};
    sFeedComments.value = <String, Set<String>>{};

    // Kill subscriptions.
    await stopFeedSubscriptions();
  }

  // --- STORAGE HELPERS ---

  // Reads a JSON-encoded string list from secure storage as a Set, returning
  // an empty set when absent or malformed.
  Future<Set<String>> _readStringSet(String key) async {
    try {
      final String? raw = await _storage.read(key: key);
      if (raw == null || raw.isEmpty) return <String>{};
      final dynamic decoded = jsonDecode(raw);
      if (decoded is List<dynamic>) {
        return decoded.whereType<String>().toSet();
      }
    } on Object catch (e) {
      _logger.w('NostrService: Failed to read $key: $e');
    }
    return <String>{};
  }

  // Persists an iterable of strings as a JSON array in secure storage.
  Future<void> _writeStringSet(String key, Iterable<String> values) async {
    try {
      await _storage.write(key: key, value: jsonEncode(values.toList()));
    } on Object catch (e) {
      _logger.w('NostrService: Failed to persist $key: $e');
    }
  }

  // --- FOLLOWS (NIP-02 KIND 3) & IN-APP ACTIVITY ---

  Future<void> _loadFollowAndActivityState() async {
    sFollowedPubkeys.value = await _readStringSet(_kFollowedPubkeysKey);
    _knownFollowerPubkeys = await _readStringSet(_kKnownFollowersKey);
    _seenActivityEventIds = await _readStringSet(_kSeenActivityEventsKey);
    try {
      _activityBaselineOwner = await _storage.read(
        key: _kActivityBaselineOwnerKey,
      );
      final String? rawLastCheck = await _storage.read(
        key: _kLastActivityCheckKey,
      );
      _lastActivityCheck = int.tryParse(rawLastCheck ?? '') ?? 0;
    } on Object catch (e) {
      _logger.w('NostrService: Failed to load activity metadata: $e');
    }
  }

  Future<void> _resetFollowAndActivityState() async {
    sFollowedPubkeys.value = <String>{};
    sFollowBusyPubkeys.value = <String>{};
    sUnreadActivity.value = <NostrActivityItem>[];
    _latestContactListEvent = null;
    _ownWorkoutsById.clear();
    _activityBaselineOwner = null;
    _lastActivityCheck = 0;
    _knownFollowerPubkeys = <String>{};
    _seenActivityEventIds = <String>{};
    _lastActivityPollAt = null;
    await _storage.delete(key: _kFollowedPubkeysKey);
    await _storage.delete(key: _kKnownFollowersKey);
    await _storage.delete(key: _kSeenActivityEventsKey);
    await _storage.delete(key: _kLastActivityCheckKey);
    await _storage.delete(key: _kActivityBaselineOwnerKey);
  }

  Future<void> _persistActivityState() async {
    try {
      if (_activityBaselineOwner != null) {
        await _storage.write(
          key: _kActivityBaselineOwnerKey,
          value: _activityBaselineOwner,
        );
      }
      await _storage.write(
        key: _kLastActivityCheckKey,
        value: '$_lastActivityCheck',
      );
    } on Object catch (e) {
      _logger.w('NostrService: Failed to persist activity metadata: $e');
    }
    await _writeStringSet(_kKnownFollowersKey, _knownFollowerPubkeys);
    // Bound seen activity event IDs so secure storage stays compact.
    final List<String> boundedSeen =
        _seenActivityEventIds.length > _kMaxSeenActivityIds
        ? _seenActivityEventIds
              .skip(_seenActivityEventIds.length - _kMaxSeenActivityIds)
              .toList()
        : _seenActivityEventIds.toList();
    _seenActivityEventIds = boundedSeen.toSet();
    await _writeStringSet(_kSeenActivityEventsKey, boundedSeen);
  }

  /// Returns `true` if the signed-in user currently follows [pubkey] (hex).
  bool isFollowing(String pubkey) {
    return sFollowedPubkeys.value.contains(pubkey);
  }

  // Queries relays for the newest NIP-02 (kind 3) contact list event of
  // [pubkeyHex], returning `null` if none is found.
  Future<Nip01Event?> _fetchLatestContactListEvent(String pubkeyHex) async {
    try {
      final List<Nip01Event> events = await _ndk.requests
          .query(
            name: 'gymply-contact-list',
            cacheRead: false,
            timeout: const Duration(seconds: 5),
            filter: Filter(
              kinds: <int>[kContactListKind],
              authors: <String>[pubkeyHex],
              limit: 5,
            ),
          )
          .future
          .timeout(const Duration(seconds: 6));

      Nip01Event? newest;
      for (final Nip01Event event in events) {
        if (event.kind != kContactListKind || event.pubKey != pubkeyHex) {
          continue;
        }
        if (newest == null || event.createdAt > newest.createdAt) {
          newest = event;
        }
      }
      if (newest != null) {
        _latestContactListEvent = newest;
      }
      return newest;
    } on Object catch (e) {
      _logger.w('NostrService: Failed to fetch kind-3 contact list: $e');
      return null;
    }
  }

  /// Syncs the user's NIP-02 (`kind 3`) follow list from relays and updates
  /// feed prioritization accordingly. Works in both `nsec` and read-only
  /// `npub` mode.
  Future<void> fetchFollowedPubkeys() async {
    if (!sIsOnline.value || sNpub.value == null) return;
    final String myPubkey = currentPubkeyHex;
    if (myPubkey.isEmpty) return;

    final Nip01Event? latest = await _fetchLatestContactListEvent(myPubkey);
    if (latest == null) return;

    final Set<String> fetched = NostrFeedHelper.extractContactPubkeys(
      latest,
      excludePubkey: myPubkey,
    );
    final bool changed =
        fetched.length != sFollowedPubkeys.value.length ||
        !fetched.containsAll(sFollowedPubkeys.value);

    sFollowedPubkeys.value = fetched;
    await _writeStringSet(_kFollowedPubkeysKey, fetched);

    if (changed) {
      _resortFeedEvents();
      if (_feedSubscription != null) {
        await _cancelFollowingFeedSubscriptions();
        _startFollowingFeedSubscriptions();
      }
    }
    _logger.i('NostrService: Synced ${fetched.length} NIP-02 follows.');
  }

  /// Follows [pubkey] (hex) by safely fetching the latest NIP-02 (`kind 3`)
  /// contact list, adding only the target `p`-tag while preserving all
  /// existing contacts/tags/content, and broadcasting the updated event.
  Future<void> followUser(
    String pubkey, {
    String? displayName,
    bool silent = false,
  }) async {
    await _updateFollowRelation(
      pubkey,
      follow: true,
      displayName: displayName,
      silent: silent,
    );
  }

  /// Unfollows [pubkey] (hex) via a lossless NIP-02 (`kind 3`) update.
  Future<void> unfollowUser(
    String pubkey, {
    String? displayName,
    bool silent = false,
  }) async {
    await _updateFollowRelation(
      pubkey,
      follow: false,
      displayName: displayName,
      silent: silent,
    );
  }

  Future<void> _updateFollowRelation(
    String pubkey, {
    required bool follow,
    String? displayName,
    bool silent = false,
  }) async {
    if (!sNsec.value || sNpub.value == null) return;
    final String myPubkey = currentPubkeyHex;
    if (myPubkey.isEmpty || pubkey.isEmpty || pubkey == myPubkey) return;
    if (follow && sFollowedPubkeys.value.contains(pubkey)) return;
    if (!follow && !sFollowedPubkeys.value.contains(pubkey)) return;
    if (sFollowBusyPubkeys.value.contains(pubkey)) return;

    sFollowBusyPubkeys.value = Set<String>.from(sFollowBusyPubkeys.value)
      ..add(pubkey);

    final Set<String> previousFollowed = sFollowedPubkeys.value;
    bool appliedOptimistically = false;

    try {
      // Always fetch the latest kind-3 from relays first so we never clobber
      // contacts added from other Nostr clients (Primal, Damus, Amethyst).
      Nip01Event? baseEvent = await _fetchLatestContactListEvent(myPubkey);
      baseEvent ??= _latestContactListEvent;

      // Safety guard: if we know the user already follows people locally,
      // never publish a brand-new kind-3 without the full base list.
      if (baseEvent == null && previousFollowed.isNotEmpty) {
        if (!silent) {
          ToastService.showError(
            title: 'Sync Failed',
            subtitle: 'Could not load your Nostr follow list. Try again.',
          );
        }
        return;
      }

      final List<List<String>> updatedTags =
          NostrFeedHelper.mergeContactListTags(
            baseEvent?.tags ?? <List<String>>[],
            targetPubkey: pubkey,
            follow: follow,
          );

      final int nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final int previousCreatedAt = baseEvent?.createdAt ?? 0;
      final int createdAt = nowSec > previousCreatedAt
          ? nowSec
          : previousCreatedAt + 1;

      final Nip01Event updatedEvent = Nip01Event(
        pubKey: myPubkey,
        kind: kContactListKind,
        content: baseEvent?.content ?? '',
        createdAt: createdAt,
        tags: updatedTags,
      );

      // Update local state immediately for snappy UX (rolled back on error).
      final Set<String> updatedSet = Set<String>.from(previousFollowed);
      if (follow) {
        updatedSet.add(pubkey);
      } else {
        updatedSet.remove(pubkey);
      }
      sFollowedPubkeys.value = updatedSet;
      appliedOptimistically = true;
      await _writeStringSet(_kFollowedPubkeysKey, updatedSet);
      _resortFeedEvents();

      // Broadcast lossless NIP-02 update.
      await _ndk.broadcast
          .broadcast(nostrEvent: updatedEvent)
          .broadcastDoneFuture;
      _latestContactListEvent = updatedEvent;

      // Refresh followed feed subscription or fetch newly followed author's
      // recent GYMPLY workouts right away.
      if (follow) {
        unawaited(_fetchRecentWorkoutsForAuthor(pubkey));
      }
      if (_feedSubscription != null) {
        await _cancelFollowingFeedSubscriptions();
        _startFollowingFeedSubscriptions();
      }

      if (!silent) {
        final String label = displayName ?? NostrFeedHelper.displayName(pubkey);
        ToastService.showSuccess(
          title: follow ? 'Following' : 'Unfollowed',
          subtitle: follow
              ? 'Posts from $label will appear at the top of your feed.'
              : 'You are no longer following $label.',
        );
      }
    } on Object catch (e) {
      // Roll back optimistic state so UI stays consistent with relays.
      if (appliedOptimistically) {
        sFollowedPubkeys.value = previousFollowed;
        await _writeStringSet(_kFollowedPubkeysKey, previousFollowed);
        _resortFeedEvents();
      }
      _logger.e('NostrService: Follow update failed for $pubkey: $e');
      if (!silent) {
        ToastService.showError(
          title: follow ? 'Follow Failed' : 'Unfollow Failed',
          subtitle: '$e',
        );
      }
    } finally {
      sFollowBusyPubkeys.value = Set<String>.from(sFollowBusyPubkeys.value)
        ..remove(pubkey);
    }
  }

  Future<void> _fetchRecentWorkoutsForAuthor(String authorPubkey) async {
    if (!sIsOnline.value) return;
    try {
      final List<Nip01Event> events = await _ndk.requests
          .query(
            name: 'gymply-author-workouts',
            timeout: const Duration(seconds: 5),
            filter: Filter(
              kinds: <int>[kGymplyWorkoutKind],
              authors: <String>[authorPubkey],
              limit: 20,
            ),
          )
          .future
          .timeout(const Duration(seconds: 6));
      for (final Nip01Event event in events) {
        await _handleFeedEvent(event);
      }
    } on Object catch (e) {
      _logger.w('NostrService: Could not fetch workouts for $authorPubkey: $e');
    }
  }

  /// Checks Nostr relays for new GYMPLY-relevant activity (new followers,
  /// likes on your GYMPLY workouts, and comments on your GYMPLY workouts).
  ///
  /// Runs silently in-app only when a Nostr account is signed in and online.
  /// Establishes a clean baseline on the very first run so historical events
  /// never trigger a flood of alerts.
  Future<void> checkForNewActivity({bool force = false}) async {
    if (!sIsOnline.value || sNpub.value == null || _isCheckingActivity) return;
    final String myPubkey = currentPubkeyHex;
    if (myPubkey.isEmpty) return;

    // Rate-limit automatic checks when switching apps rapidly.
    final DateTime now = DateTime.now();
    if (!force &&
        _lastActivityPollAt != null &&
        now.difference(_lastActivityPollAt!) < const Duration(seconds: 30)) {
      return;
    }

    _isCheckingActivity = true;
    _lastActivityPollAt = now;

    try {
      final bool isFirstBaseline = _activityBaselineOwner != myPubkey;
      final int nowSec = now.millisecondsSinceEpoch ~/ 1000;
      // Use a small 5-minute clock-skew overlap on incremental checks;
      // _seenActivityEventIds and _knownFollowerPubkeys prevent duplicates.
      final int? querySince = isFirstBaseline || _lastActivityCheck <= 0
          ? null
          : (_lastActivityCheck - 300).clamp(0, nowSec);

      // 1. Fetch user's own GYMPLY workout posts (kind 6742).
      final List<Nip01Event> ownWorkouts = await _ndk.requests
          .query(
            name: 'gymply-own-workouts',
            timeout: const Duration(seconds: 5),
            filter: Filter(
              kinds: <int>[kGymplyWorkoutKind],
              authors: <String>[myPubkey],
              limit: 50,
            ),
          )
          .future
          .timeout(const Duration(seconds: 6));

      for (final Nip01Event workout in ownWorkouts) {
        if (NostrFeedHelper.extractWorkoutImageUrl(workout) != null) {
          _ownWorkoutsById[workout.id] = workout;
        }
      }

      // 2. Fetch GYMPLY-only likes (kind 7) and comments (kind 1) strictly
      // referencing our own kind-6742 workout event IDs.
      List<Nip01Event> engagementEvents = <Nip01Event>[];
      if (_ownWorkoutsById.isNotEmpty) {
        engagementEvents = await _ndk.requests
            .query(
              name: 'gymply-activity-engagement',
              cacheRead: false,
              timeout: const Duration(seconds: 5),
              filter: Filter(
                kinds: <int>[1, 7],
                eTags: _ownWorkoutsById.keys.toList(),
                since: querySince,
                limit: 100,
              ),
            )
            .future
            .timeout(const Duration(seconds: 6));
      }

      // 3. Fetch kind-3 contact lists referencing myPubkey to detect new
      // followers (anti-spam filtered via _knownFollowerPubkeys).
      final List<Nip01Event> followerEvents = await _ndk.requests
          .query(
            name: 'gymply-activity-followers',
            cacheRead: false,
            timeout: const Duration(seconds: 5),
            filter: Filter(
              kinds: <int>[kContactListKind],
              pTags: <String>[myPubkey],
              since: querySince,
              limit: 200,
            ),
          )
          .future
          .timeout(const Duration(seconds: 6));

      // 4. Fetch GYMPLY.-tagged replies mentioning myPubkey so the user is
      // also notified when someone replies to their comment on another user's
      // workout post.
      final List<Nip01Event> replyMentionEvents = await _ndk.requests
          .query(
            name: 'gymply-activity-replies',
            cacheRead: false,
            timeout: const Duration(seconds: 5),
            filter: Filter(
              kinds: <int>[1],
              pTags: <String>[myPubkey],
              tTags: <String>['gymply'],
              since: querySince,
              limit: 50,
            ),
          )
          .future
          .timeout(const Duration(seconds: 6));

      // First run for this account: record baseline silently with 0 alerts.
      if (isFirstBaseline) {
        _activityBaselineOwner = myPubkey;
        _lastActivityCheck = nowSec;
        _knownFollowerPubkeys = <String>{
          for (final Nip01Event e in followerEvents)
            if (e.kind == kContactListKind && e.pubKey != myPubkey) e.pubKey,
        };
        _seenActivityEventIds = <String>{
          for (final Nip01Event e in engagementEvents) e.id,
          for (final Nip01Event e in replyMentionEvents) e.id,
        };
        sUnreadActivity.value = <NostrActivityItem>[];
        await _persistActivityState();
        _logger.i(
          'NostrService: Activity baseline initialized '
          '(${_knownFollowerPubkeys.length} followers, '
          '${_seenActivityEventIds.length} engagement events).',
        );
        return;
      }

      // Resolve parent GYMPLY. workouts for replies on other users' posts so
      // tapping the notification opens CommentModal directly on that workout.
      final Map<String, Nip01Event> workoutsById = <String, Nip01Event>{
        ..._ownWorkoutsById,
        for (final Nip01Event feedEvent in sFeedEvents.value)
          feedEvent.id: feedEvent,
      };
      final Set<String> missingWorkoutIds = <String>{};
      for (final Nip01Event reply in replyMentionEvents) {
        if (reply.pubKey == myPubkey ||
            _seenActivityEventIds.contains(reply.id) ||
            sBlockedPubkeys.value.contains(reply.pubKey) ||
            sHiddenEventIds.value.contains(reply.id)) {
          continue;
        }
        final String? rootId = NostrFeedHelper.extractRootWorkoutId(reply);
        if (rootId != null && !workoutsById.containsKey(rootId)) {
          missingWorkoutIds.add(rootId);
        }
      }
      if (missingWorkoutIds.isNotEmpty) {
        final List<Nip01Event> parentWorkouts = await _ndk.requests
            .query(
              name: 'gymply-activity-parent-workouts',
              timeout: const Duration(seconds: 5),
              filter: Filter(
                ids: missingWorkoutIds.toList(),
                kinds: <int>[kGymplyWorkoutKind],
              ),
            )
            .future
            .timeout(const Duration(seconds: 6));
        for (final Nip01Event workout in parentWorkouts) {
          if (NostrFeedHelper.extractWorkoutImageUrl(workout) != null) {
            workoutsById[workout.id] = workout;
          }
        }
      }

      // Build and merge fresh unread activity items without clobbering items
      // the user has not explicitly dismissed yet.
      final List<NostrActivityItem> freshItems =
          NostrFeedHelper.buildActivityItems(
            myPubkey: myPubkey,
            ownWorkoutsById: _ownWorkoutsById,
            engagementEvents: engagementEvents,
            followerEvents: followerEvents,
            knownFollowerPubkeys: _knownFollowerPubkeys,
            seenEventIds: _seenActivityEventIds,
            blockedPubkeys: sBlockedPubkeys.value,
            hiddenEventIds: sHiddenEventIds.value,
            replyMentionEvents: replyMentionEvents,
            workoutsById: workoutsById,
          );

      final List<NostrActivityItem> merged =
          NostrFeedHelper.mergeUnreadActivity(
            sUnreadActivity.value,
            freshItems,
          );
      sUnreadActivity.value = merged;

      // Resolve metadata in background for all actors and parent workout
      // authors so ActivityModal and CommentModal render names & avatars.
      for (final NostrActivityItem item in merged) {
        for (final String pk in item.actorPubkeys) {
          unawaited(resolveMetadataIfNeeded(pk));
        }
        if (item.workoutEvent != null) {
          unawaited(resolveMetadataIfNeeded(item.workoutEvent!.pubKey));
        }
      }
    } on Object catch (e) {
      _logger.w('NostrService: Activity check failed: $e');
    } finally {
      _isCheckingActivity = false;
    }
  }

  /// Marks all currently unread in-app activity items as read and persists the
  /// updated baseline so they will not reappear.
  Future<void> markAllActivityAsRead() async {
    final List<NostrActivityItem> current = sUnreadActivity.value;
    if (current.isEmpty) return;

    for (final NostrActivityItem item in current) {
      if (item.type == NostrActivityType.follower) {
        _knownFollowerPubkeys.add(item.actorPubkey);
      }
      _seenActivityEventIds.addAll(item.sourceEventIds);
    }

    _lastActivityCheck = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    sUnreadActivity.value = <NostrActivityItem>[];
    await _persistActivityState();
  }

  // --- MODERATION (LOCAL BLOCK & NIP-56 REPORT) ---

  Future<void> _loadModerationLists() async {
    sBlockedPubkeys.value = await _readStringSet(_kBlockedPubkeysKey);
    sHiddenEventIds.value = await _readStringSet(_kHiddenEventsKey);
  }

  // Returns true if the given hex pubkey is currently blocked locally.
  bool isUserBlocked(String pubkey) {
    return sBlockedPubkeys.value.contains(pubkey);
  }

  // Block a Nostr user locally and immediately hide their posts and comments.
  Future<void> blockUser(
    String pubkey, {
    String? displayName,
    bool silent = false,
  }) async {
    if (currentPubkeyHex.isNotEmpty && currentPubkeyHex == pubkey) return;

    final Set<String> updated = Set<String>.from(sBlockedPubkeys.value)
      ..add(pubkey);
    sBlockedPubkeys.value = updated;
    await _writeStringSet(_kBlockedPubkeysKey, updated);

    // Immediately purge posts and comments by this user from active signals.
    final List<Nip01Event> filteredFeed = sFeedEvents.value
        .where((Nip01Event e) => e.pubKey != pubkey)
        .toList();
    if (filteredFeed.length != sFeedEvents.value.length) {
      sFeedEvents.value = filteredFeed;
      _updateEngagementSubscription();
    }

    final List<Nip01Event> filteredComments = sActiveWorkoutComments.value
        .where((Nip01Event e) => e.pubKey != pubkey)
        .toList();
    if (filteredComments.length != sActiveWorkoutComments.value.length) {
      sActiveWorkoutComments.value = filteredComments;
    }

    // Purge blocked user from unread activity (including multi-liker groups)
    // and silently unfollow them if currently followed.
    sUnreadActivity.value = NostrFeedHelper.purgeBlockedActor(
      sUnreadActivity.value,
      pubkey,
    );
    if (sNsec.value && isFollowing(pubkey)) {
      unawaited(unfollowUser(pubkey, displayName: displayName, silent: true));
    }

    _logger.i('NostrService: Blocked user $pubkey');

    if (!silent) {
      final String label = displayName ?? NostrFeedHelper.displayName(pubkey);
      ToastService.showSuccess(
        title: 'User Blocked',
        subtitle: 'Posts and comments from $label are now hidden.',
      );
    }
  }

  // Unblock a previously blocked Nostr user.
  Future<void> unblockUser(String pubkey, {String? displayName}) async {
    if (!sBlockedPubkeys.value.contains(pubkey)) return;

    final Set<String> updated = Set<String>.from(sBlockedPubkeys.value)
      ..remove(pubkey);
    sBlockedPubkeys.value = updated;
    await _writeStringSet(_kBlockedPubkeysKey, updated);

    _logger.i('NostrService: Unblocked user $pubkey');

    final String label = displayName ?? NostrFeedHelper.displayName(pubkey);
    ToastService.showSuccess(
      title: 'User Unblocked',
      subtitle: 'Content from $label is no longer hidden.',
    );

    if (_feedSubscription != null) {
      unawaited(refreshFeed());
    }
  }

  // Report objectionable content locally (always hides immediately) and
  // optionally broadcast a NIP-56 report event (Kind 1984) to relays.
  Future<void> reportContent({
    required String eventId,
    required String authorPubkey,
    required String reason,
    String? authorName,
    bool alsoBlockAuthor = false,
  }) async {
    final Set<String> updatedHidden = Set<String>.from(sHiddenEventIds.value)
      ..add(eventId);
    sHiddenEventIds.value = updatedHidden;
    await _writeStringSet(_kHiddenEventsKey, updatedHidden);

    // Immediately remove the reported post or comment from UI and activity.
    final List<Nip01Event> filteredFeed = sFeedEvents.value
        .where((Nip01Event e) => e.id != eventId)
        .toList();
    if (filteredFeed.length != sFeedEvents.value.length) {
      sFeedEvents.value = filteredFeed;
      _updateEngagementSubscription();
    }

    final List<Nip01Event> filteredComments = sActiveWorkoutComments.value
        .where((Nip01Event e) => e.id != eventId)
        .toList();
    if (filteredComments.length != sActiveWorkoutComments.value.length) {
      sActiveWorkoutComments.value = filteredComments;
    }

    final List<NostrActivityItem> filteredActivity = sUnreadActivity.value
        .where(
          (NostrActivityItem item) => !item.sourceEventIds.contains(eventId),
        )
        .toList();
    if (filteredActivity.length != sUnreadActivity.value.length) {
      sUnreadActivity.value = filteredActivity;
    }

    // Remove reported comment ID from feed comment counters if present.
    bool commentsMapChanged = false;
    final Map<String, Set<String>> updatedCommentsMap = <String, Set<String>>{};
    for (final MapEntry<String, Set<String>> entry
        in sFeedComments.value.entries) {
      if (entry.value.contains(eventId)) {
        commentsMapChanged = true;
        final Set<String> remaining = Set<String>.from(entry.value)
          ..remove(eventId);
        if (remaining.isNotEmpty) {
          updatedCommentsMap[entry.key] = remaining;
        }
      } else {
        updatedCommentsMap[entry.key] = entry.value;
      }
    }
    if (commentsMapChanged) {
      sFeedComments.value = updatedCommentsMap;
    }

    if (alsoBlockAuthor) {
      await blockUser(authorPubkey, displayName: authorName, silent: true);
    }

    // Best-effort NIP-56 report broadcast when signed in with nsec and online.
    if (sNsec.value && sIsOnline.value && sNpub.value != null) {
      try {
        final Nip01Event reportEvent = Nip01Event(
          pubKey: Nip19.decode(sNpub.value!),
          kind: kReportEventKind,
          content: 'Reported in GYMPLY.: $reason',
          createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
          tags: <List<String>>[
            <String>['e', eventId, reason],
            <String>['p', authorPubkey, reason],
          ],
        );
        unawaited(
          _ndk.broadcast
              .broadcast(nostrEvent: reportEvent)
              .broadcastDoneFuture
              .then((_) {
                _logger.i('NIP-56 report broadcasted for event: $eventId');
              })
              .catchError((Object e) {
                _logger.w('NIP-56 report broadcast skipped: $e');
              }),
        );
      } on Object catch (e) {
        _logger.w('NostrService: Could not build NIP-56 report event: $e');
      }
    }

    ToastService.showSuccess(
      title: alsoBlockAuthor ? 'Reported & User Blocked' : 'Content Reported',
      subtitle: alsoBlockAuthor
          ? 'This content and user have been hidden from your feed.'
          : 'This content has been hidden from your feed.',
    );
  }

  // Get nsec from secure storage.
  Future<String?> getNsec() async {
    return await _storage.read(key: 'nostr_nsec');
  }
}

// Globalize NostrService.
final NostrService nostrService = NostrService();
