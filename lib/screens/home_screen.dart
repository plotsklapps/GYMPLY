import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:gymply/modals/menu_modal.dart';
import 'package:gymply/modals/quitgymply_modal.dart';
import 'package:gymply/modals/saveworkout_modal.dart';
import 'package:gymply/modals/searchmodal/search_modal.dart';
import 'package:gymply/modals/startworkout_modal.dart';
import 'package:gymply/modals/weeklysummary_modal.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/screens/exercisescreen/exercise_screen.dart';
import 'package:gymply/screens/feedscreen/feed_screen.dart';
import 'package:gymply/screens/statisticsscreen/statistics_screen.dart';
import 'package:gymply/screens/workout_screen.dart';
import 'package:gymply/services/cloudsync_service.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/navigation_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/services/settings_service.dart';
import 'package:gymply/services/totaltimer_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/workouthistory_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:gymply/theme/icons.dart';
import 'package:gymply/widgets/resttimer_widget.dart';
import 'package:gymply/widgets/totaltimer_widget.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

/// Primary app shell hosting the workout timers, tabbed content screens
/// (Feed, Statistics, Workout, Exercises), and bottom action bar.
///
/// Automatically switches between a compact phone layout and a split-pane
/// tablet/foldable/desktop layout at 600dp width (covering unfolded book-style
/// foldables such as iPhone Duo at 669pt and Samsung Fold 8 at 924dp in both
/// portrait and landscape orientations).
class HomeScreen extends SignalStatefulWidget {
  /// Creates the main [HomeScreen].
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() {
    return _HomeScreenState();
  }
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  late TabController _tabController;
  late EffectCleanup _tabSubscription;
  late EffectCleanup _feedToggleSubscription;

  @override
  void initState() {
    super.initState();
    // Determine initial length based on whether we show the feed.
    final int initialLength = cShowFeed.value ? 4 : 3;
    _tabController = TabController(
      length: initialLength,
      vsync: this,
      initialIndex: sCurrentTab.value.clamp(0, initialLength - 1),
    );

    // Sync TabController with sCurrentTab Signal.
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        sCurrentTab.value = _tabController.index;
      }
    });

    // Listen to sCurrentTab changes (Manual navigation via code).
    _tabSubscription = sCurrentTab.subscribe((int index) {
      final int target = index.clamp(0, _tabController.length - 1);
      if (_tabController.index != target) {
        _tabController.animateTo(
          target,
          duration: const Duration(milliseconds: 1000),
          curve: Curves.easeInOut,
        );
      }
    });

    // Listen for Nostr login/logout to recreate the TabController.
    _feedToggleSubscription = cShowFeed.subscribe((bool showFeed) {
      final int newLength = showFeed ? 4 : 3;
      if (_tabController.length != newLength) {
        _recreateTabController(newLength);
      }
    });

    // Auto-check for weekly summary on new week start.
    _checkAndShowWeeklySummary();
  }

  void _checkAndShowWeeklySummary() {
    final DateTime now = DateTime.now();
    // Monday of the current week (Monday = 1, Sunday = 7).
    final DateTime currentWeekMonday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));

    // Previous week Monday & Sunday.
    final DateTime prevWeekMonday = currentWeekMonday.subtract(
      const Duration(days: 7),
    );
    final DateTime prevWeekSunday = prevWeekMonday.add(
      const Duration(days: 6, hours: 23, minutes: 59, seconds: 59),
    );

    // ISO week key for the previous week (e.g. "2026_W48").
    final int prevDayOfYear = int.parse(DateFormat('D').format(prevWeekMonday));
    final int prevWeekNumber =
        ((prevDayOfYear - prevWeekMonday.weekday + 10) / 7).floor();
    final String prevWeekKey = '${prevWeekMonday.year}_W$prevWeekNumber';

    if (sLastShownWeeklySummaryKey.value == prevWeekKey) {
      return;
    }

    final List<Workout> history = sWorkoutHistory.value;
    final List<Workout> prevWeekWorkouts = history.where((Workout w) {
      return w.dateTime.isAfter(
            prevWeekMonday.subtract(const Duration(seconds: 1)),
          ) &&
          w.dateTime.isBefore(prevWeekSunday.add(const Duration(seconds: 1)));
    }).toList();

    if (prevWeekWorkouts.isNotEmpty) {
      unawaited(settingsService.updateLastShownWeeklySummaryKey(prevWeekKey));

      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (mounted) {
          await ModalService.showModal(
            context: context,
            child: WeeklySummaryModal(
              startDate: prevWeekMonday,
              endDate: prevWeekSunday,
              workouts: prevWeekWorkouts,
            ),
          );
        }
      });
    }
  }

  void _recreateTabController(int newLength) {
    final int oldIndex = _tabController.index;
    _tabController.dispose();
    setState(() {
      _tabController = TabController(
        length: newLength,
        vsync: this,
        initialIndex: oldIndex.clamp(0, newLength - 1),
      );
      // Re-attach listener to the new controller.
      _tabController.addListener(() {
        if (!_tabController.indexIsChanging) {
          sCurrentTab.value = _tabController.index;
        }
      });
    });
  }

  @override
  void dispose() {
    _tabSubscription();
    _feedToggleSubscription();
    _tabController.dispose();
    super.dispose();
  }

  // Width threshold (dp/pt) separating compact phone/cover screens (<= 480dp)
  // from unfolded small foldables (iPhone Duo 669pt, Z Fold 673–924dp),
  // tablets (iPad Mini 744pt+), and desktop/PWA windows.
  static const double _tabletBreakpoint = 600;
  static const double _minSidebarWidth = 216;
  static const double _maxSidebarWidth = 360;

  TabBar _buildTabBar(
    ThemeData theme, {
    required bool showFeed,
    required bool hasUnreadActivity,
  }) {
    return TabBar(
      controller: _tabController,
      labelPadding: EdgeInsets.zero,
      tabs: <Widget>[
        if (showFeed)
          Tab(
            icon: Badge(
              isLabelVisible: hasUnreadActivity,
              backgroundColor: theme.colorScheme.secondary,
              child: const Icon(IconUtils.feed, size: 20),
            ),
          ),
        const Tab(icon: Icon(IconUtils.trendUp, size: 20)),
        const Tab(icon: Icon(IconUtils.dumbbell, size: 20)),
        const Tab(icon: Icon(IconUtils.edit, size: 20)),
      ],
    );
  }

  TabBarView _buildTabBarView({required bool showFeed}) {
    return TabBarView(
      controller: _tabController,
      children: <Widget>[
        if (showFeed) const FeedScreen(),
        const StatisticsScreen(),
        const WorkoutScreen(),
        const ExerciseScreen(),
      ],
    );
  }

  BottomAppBar _buildBottomAppBar(
    BuildContext context,
    ThemeData theme, {
    required bool isSyncSpinnerVisible,
  }) {
    return BottomAppBar(
      child: Row(
        children: <Widget>[
          FloatingActionButton(
            heroTag: 'menuFAB',
            elevation: 0,
            onPressed: () async {
              // Give a little bzzz.
              await HapticFeedback.mediumImpact();

              if (context.mounted) {
                // Open menu modal.
                await ModalService.showModal(
                  context: context,
                  child: const MenuModal(),
                );
              }
            },
            child: const Icon(IconUtils.chevronUp),
          ),
          const Spacer(),
          Text(
            'GYMPLY.',
            style: theme.textTheme.displaySmall?.copyWith(
              color: theme.colorScheme.secondary,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const Spacer(),
          FloatingActionButton(
            heroTag: 'saveFAB',
            elevation: 0,
            onPressed: () async {
              // Give a bigger bzzz.
              await HapticFeedback.mediumImpact();

              if (context.mounted) {
                await ModalService.showModal(
                  context: context,
                  child: const SaveWorkoutModal(),
                );
              }
            },
            // Swap the stop icon for a subtle 1-second circular spinner during
            // background Cloud Sync transfers without blocking tap interaction.
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: isSyncSpinnerVisible
                  ? SizedBox(
                      key: const ValueKey<String>('syncSpinner'),
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: theme.colorScheme.onPrimaryContainer,
                        backgroundColor: Colors.transparent,
                      ),
                    )
                  : const Icon(
                      IconUtils.stop,
                      key: ValueKey<String>('stopIcon'),
                    ),
            ),
          ),
          const SizedBox(width: 16),
          FloatingActionButton(
            heroTag: 'newFAB',
            elevation: 0,
            onPressed: () async {
              // Give a little bzzz.
              await HapticFeedback.mediumImpact();

              if (context.mounted) {
                final bool isTimerRunning = TotalTimer.sTotalTimerRunning.value;
                final Workout active = sActiveWorkout.value;
                final bool hasExercises = active.exercises.isNotEmpty;

                if (isTimerRunning || hasExercises || active.isRoutine) {
                  // Live session or active workout in progress: search
                  // and add exercises directly.
                  await showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    isScrollControlled: true,
                    constraints: const BoxConstraints(
                      maxWidth: ModalService.maxModalWidth,
                    ),
                    builder: (BuildContext context) {
                      return const SearchModal();
                    },
                  );
                } else {
                  // Stopped session & empty state: open 2-choice entry
                  // modal!
                  await ModalService.showModal(
                    context: context,
                    child: const StartWorkoutModal(),
                  );
                }
              }
            },
            child: const Icon(IconUtils.add),
          ),
        ],
      ),
    );
  }

  Widget _buildPhoneScaffold(
    BuildContext context,
    ThemeData theme, {
    required bool showFeed,
    required bool hasUnreadActivity,
    required bool isSyncSpinnerVisible,
  }) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 160,
        title: const Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: <Widget>[TotalTimerWidget(), RestTimerWidget()],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(32),
          child: _buildTabBar(
            theme,
            showFeed: showFeed,
            hasUnreadActivity: hasUnreadActivity,
          ),
        ),
      ),
      body: _buildTabBarView(showFeed: showFeed),
      bottomNavigationBar: _buildBottomAppBar(
        context,
        theme,
        isSyncSpinnerVisible: isSyncSpinnerVisible,
      ),
    );
  }

  Widget _buildTabletScaffold(
    BuildContext context,
    ThemeData theme, {
    required bool showFeed,
    required bool hasUnreadActivity,
    required bool isSyncSpinnerVisible,
    required double maxWidth,
  }) {
    final double sidebarWidth = (maxWidth / 3).clamp(
      _minSidebarWidth,
      _maxSidebarWidth,
    );

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: <Widget>[
            // Left 1/3 timer column (capped at 360px): TotalTimer centered in
            // the top half, RestTimer centered in the bottom half.
            SizedBox(
              width: sidebarWidth,
              child: const Column(
                children: <Widget>[
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: TotalTimerWidget(),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24),
                    child: Divider(height: 1),
                  ),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: RestTimerWidget(),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Full-height vertical divider separating timers from main UI.
            const VerticalDivider(width: 1, thickness: 1),

            // Right 2/3+ area: TabBar on top, content in center,
            // BottomAppBar at bottom.
            Expanded(
              child: Scaffold(
                appBar: PreferredSize(
                  preferredSize: const Size.fromHeight(48),
                  child: Material(
                    color:
                        theme.appBarTheme.backgroundColor ??
                        theme.colorScheme.surface,
                    child: _buildTabBar(
                      theme,
                      showFeed: showFeed,
                      hasUnreadActivity: hasUnreadActivity,
                    ),
                  ),
                ),
                body: _buildTabBarView(showFeed: showFeed),
                bottomNavigationBar: _buildBottomAppBar(
                  context,
                  theme,
                  isSyncSpinnerVisible: isSyncSpinnerVisible,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    // Read signals directly in build() (not inside LayoutBuilder's deferred
    // builder) so SignalStatefulWidget reliably tracks reactive updates.
    final bool showFeed = cShowFeed.value;
    final bool hasUnreadActivity =
        nostrService.sUnreadActivity.value.isNotEmpty;
    final bool isSyncSpinnerVisible = cloudSyncService.sShowSyncSpinner.value;

    return PopScope(
      canPop: kIsWeb || !Platform.isAndroid,
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;

        final bool confirm = await ModalService.showModal(
          context: context,
          child: const QuitGymplyModal(),
        );

        if (confirm) {
          await SystemNavigator.pop();
        }
      },
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // Trigger split-pane tablet layout whenever available width reaches
          // 600dp, including unfolded foldables held upright in portrait
          // (where width >= 600dp even though width < height).
          final bool useTabletLayout =
              constraints.maxWidth >= _tabletBreakpoint;
          if (useTabletLayout) {
            return _buildTabletScaffold(
              context,
              theme,
              showFeed: showFeed,
              hasUnreadActivity: hasUnreadActivity,
              isSyncSpinnerVisible: isSyncSpinnerVisible,
              maxWidth: constraints.maxWidth,
            );
          }
          return _buildPhoneScaffold(
            context,
            theme,
            showFeed: showFeed,
            hasUnreadActivity: hasUnreadActivity,
            isSyncSpinnerVisible: isSyncSpinnerVisible,
          );
        },
      ),
    );
  }
}
