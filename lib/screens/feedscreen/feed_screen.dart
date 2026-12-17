import 'dart:async';

import 'package:gymply/modals/activity_modal.dart';
import 'package:gymply/models/nostractivity_model.dart';
import 'package:gymply/screens/feedscreen/workoutnote_widget.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ndk/ndk.dart' hide Logger;
import 'package:signals/signals_flutter.dart';

class FeedScreen extends SignalStatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() {
    return _FeedScreenState();
  }
}

class _FeedScreenState extends State<FeedScreen> {
  @override
  void initState() {
    super.initState();
    // Initialize the Nostr subscriptions.
    nostrService.startFeedSubscriptions();
  }

  // Handle pull-to-refresh logic.
  Future<void> _onRefresh() async {
    await nostrService.refreshFeed();
    // Brief delay to ensure UI feels responsive.
    await Future<void>.delayed(const Duration(milliseconds: 800));
  }

  @override
  void dispose() {
    // Kill the Nostr subscriptions.
    unawaited(nostrService.stopFeedSubscriptions());
    super.dispose();
  }

  Future<void> _openActivitySheet() async {
    await ModalService.showModal(
      context: context,
      child: const ActivityModal(),
    );
    // Only mark activity as read once the user explicitly closes the sheet,
    // allowing them to open multiple comments/profiles from inside it first.
    await nostrService.markAllActivityAsRead();
  }

  Widget _buildActivityBanner(
    ThemeData theme,
    List<NostrActivityItem> unreadActivity,
  ) {
    final String summary = NostrFeedHelper.buildActivitySummary(unreadActivity);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: theme.colorScheme.secondary.withValues(alpha: 0.6),
        ),
      ),
      child: InkWell(
        onTap: _openActivitySheet,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: <Widget>[
              Icon(
                IconUtils.notifications,
                color: theme.colorScheme.secondary,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  summary,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(
                IconUtils.chevronRight,
                color: theme.colorScheme.secondary,
                size: 20,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Dismiss',
                onPressed: () async {
                  await nostrService.markAllActivityAsRead();
                },
                icon: const Icon(IconUtils.close, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    // Watch Signals.
    final List<Nip01Event> events = nostrService.sFeedEvents.value;
    final Map<String, Metadata> metadataMap = nostrService.sFeedMetadata.value;
    final Map<String, Set<String>> reactionsMap =
        nostrService.sFeedReactions.value;
    final bool isLoading = nostrService.sLoadingFeed.value;
    final List<NostrActivityItem> unreadActivity =
        nostrService.sUnreadActivity.value;

    // Loading Spinner.
    if (isLoading && events.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('LOADING GYMPLY FEED...'),
          ],
        ),
      );
    }

    // Fallback for no posts (or relay issues).
    if (events.isEmpty) {
      return RefreshIndicator(
        onRefresh: _onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(),
          children: <Widget>[
            if (unreadActivity.isNotEmpty)
              _buildActivityBanner(theme, unreadActivity),
            SizedBox(height: MediaQuery.sizeOf(context).height * 0.25),
            const Center(
              child: Column(
                children: <Widget>[
                  Icon(IconUtils.feed, size: 48, color: Colors.grey),
                  SizedBox(height: 16),
                  Text('No GYMPLY posts found yet.'),
                  Text(
                    'Be the first to share a workout!',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final bool hasBanner = unreadActivity.isNotEmpty;

    // Feed of WorkoutNotes (with optional compact Activity banner on top).
    return RefreshIndicator(
      onRefresh: _onRefresh,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: events.length + (hasBanner ? 1 : 0),
        itemBuilder: (BuildContext context, int index) {
          if (hasBanner && index == 0) {
            return _buildActivityBanner(theme, unreadActivity);
          }
          final Nip01Event event = events[index - (hasBanner ? 1 : 0)];
          final Metadata? meta = metadataMap[event.pubKey];
          final Set<String> likes = reactionsMap[event.id] ?? <String>{};
          return WorkoutNote(event: event, metadata: meta, likes: likes);
        },
      ),
    );
  }
}
