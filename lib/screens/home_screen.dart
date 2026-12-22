import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:gymply/modals/quitgymply_modal.dart';
import 'package:gymply/modals/weeklysummary_modal.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/screens/exercisescreen/exercise_screen.dart';
import 'package:gymply/screens/feedscreen/feed_screen.dart';
import 'package:gymply/screens/statisticsscreen/statistics_screen.dart';
import 'package:gymply/screens/workout_screen.dart';
import 'package:gymply/services/cloudsync_service.dart';
import 'package:gymply/services/display_service.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/navigation_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/services/settings_service.dart';
import 'package:gymply/signals/workouthistory_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:gymply/theme/icons.dart';
import 'package:gymply/widgets/homeaction_bar.dart';
import 'package:gymply/widgets/resttimer_widget.dart';
import 'package:gymply/widgets/totaltimer_widget.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

/// Primary app shell hosting the workout timers, tabbed content screens
/// (Feed, Statistics, Workout, Exercises), and action bar.
///
/// Automatically adapts across three screen classes:
/// - Standard slab phones: classic bottom action bar.
/// - Closed "passport" foldables (iPhone Duo, Samsung Galaxy Z Fold 8):
///   vertical right-hand action rail replacing the bottom bar.
/// - Unfolded foldables, tablets, and desktop/PWA (`width >= 600dp`):
///   split-pane layout in both portrait and landscape orientations.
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

  // Nested Navigator hosted inside the left content pane of passport-style
  // foldable cover screens so every modal bottom sheet, dialog, and pushed
  // screen opens strictly beside the always-visible right sidebar.
  final GlobalKey<NavigatorState> _passportNavigatorKey =
      GlobalKey<NavigatorState>();
  BuildContext? _passportRouteContext;

  /// Returns the nested passport content context when active and mounted,
  /// falling back to [fallbackContext] on standard phone & tablet layouts.
  BuildContext _activeModalContext(BuildContext fallbackContext) {
    final BuildContext? nestedContext = _passportRouteContext;
    if (nestedContext != null && nestedContext.mounted) {
      return nestedContext;
    }
    return fallbackContext;
  }

  /// Dismisses any currently open modal sheet/dialog inside the passport
  /// nested navigator before launching another sidebar action so sheets
  /// never stack on top of each other.
  BuildContext _prepareSidebarModalContext(BuildContext fallbackContext) {
    final NavigatorState? nestedNav = _passportNavigatorKey.currentState;
    if (nestedNav != null) {
      nestedNav.popUntil((Route<dynamic> route) => route is! PopupRoute);
    }
    return _activeModalContext(fallbackContext);
  }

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
            context: _activeModalContext(context),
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

  AppBar _buildCompactAppBar(
    ThemeData theme, {
    required bool showFeed,
    required bool hasUnreadActivity,
  }) {
    return AppBar(
      toolbarHeight: 160,
      title: const Row(
        children: <Widget>[
          Expanded(child: TotalTimerWidget()),
          SizedBox(width: 8),
          Expanded(child: RestTimerWidget()),
        ],
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(32),
        child: _buildTabBar(
          theme,
          showFeed: showFeed,
          hasUnreadActivity: hasUnreadActivity,
        ),
      ),
    );
  }

  Widget _buildPhoneScaffold(
    ThemeData theme, {
    required bool showFeed,
    required bool hasUnreadActivity,
    required bool isSyncSpinnerVisible,
  }) {
    return Scaffold(
      appBar: _buildCompactAppBar(
        theme,
        showFeed: showFeed,
        hasUnreadActivity: hasUnreadActivity,
      ),
      body: _buildTabBarView(showFeed: showFeed),
      bottomNavigationBar: HomeActionBar(
        axis: Axis.horizontal,
        isSyncSpinnerVisible: isSyncSpinnerVisible,
      ),
    );
  }

  Widget _buildPassportCoverScaffold(
    BuildContext context,
    ThemeData theme, {
    required bool isSyncSpinnerVisible,
    required double maxWidth,
  }) {
    final MediaQueryData mediaQuery = MediaQuery.of(context);
    final double railWidth = HomeActionBar.sideRailWidth(
      theme,
      mediaQuery.padding,
    );
    final double contentWidth = math.max(0, maxWidth - railWidth);

    return Scaffold(
      body: Row(
        children: <Widget>[
          // Shrunk left viewport hosting its own nested Navigator so every
          // screen, modal bottom sheet, and dialog opens cleanly inside this
          // area while keeping the right sidebar permanently visible.
          Expanded(
            child: MediaQuery(
              data: mediaQuery.copyWith(
                size: Size(contentWidth, mediaQuery.size.height),
                padding: mediaQuery.padding.copyWith(right: 0),
                viewPadding: mediaQuery.viewPadding.copyWith(right: 0),
              ),
              child: ClipRect(
                child: Navigator(
                  key: _passportNavigatorKey,
                  onGenerateRoute: (RouteSettings settings) {
                    return MaterialPageRoute<void>(
                      settings: settings,
                      builder: (BuildContext routeContext) {
                        return _PassportHomeContent(
                          onContextReady: (BuildContext ctx) {
                            _passportRouteContext = ctx;
                          },
                          buildPage:
                              (
                                ThemeData activeTheme, {
                                required bool showFeed,
                                required bool hasUnreadActivity,
                              }) {
                                final bool effectiveShowFeed =
                                    showFeed && _tabController.length == 4;
                                return Scaffold(
                                  appBar: _buildCompactAppBar(
                                    activeTheme,
                                    showFeed: effectiveShowFeed,
                                    hasUnreadActivity: hasUnreadActivity,
                                  ),
                                  body: _buildTabBarView(
                                    showFeed: effectiveShowFeed,
                                  ),
                                );
                              },
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ),
          HomeActionBar(
            axis: Axis.vertical,
            isSyncSpinnerVisible: isSyncSpinnerVisible,
            mediaPadding: mediaQuery.padding,
            resolveModalContext: _prepareSidebarModalContext,
          ),
        ],
      ),
    );
  }

  Widget _buildTabletScaffold(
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
                bottomNavigationBar: HomeActionBar(
                  axis: Axis.horizontal,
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

        // On passport foldables, pop nested modals/screens first before
        // prompting to quit the app.
        final NavigatorState? nestedNav = _passportNavigatorKey.currentState;
        if (nestedNav != null && nestedNav.canPop()) {
          nestedNav.pop();
          return;
        }

        final bool confirm = await ModalService.showModal(
          context: _activeModalContext(context),
          child: const QuitGymplyModal(),
        );

        if (confirm) {
          await SystemNavigator.pop();
        }
      },
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final EdgeInsets mediaPadding = MediaQuery.paddingOf(context);
          final Size viewportSize = Size(
            constraints.maxWidth,
            constraints.maxHeight,
          );

          // 1. Unfolded foldables (portrait & landscape >= 600dp), tablets,
          //    and desktop/PWA windows -> split-pane layout.
          if (constraints.maxWidth >= DisplayService.tabletBreakpoint) {
            return _buildTabletScaffold(
              theme,
              showFeed: showFeed,
              hasUnreadActivity: hasUnreadActivity,
              isSyncSpinnerVisible: isSyncSpinnerVisible,
              maxWidth: constraints.maxWidth,
            );
          }

          // 2. Closed "passport" foldable cover screens (iPhone Duo, Samsung
          //    Galaxy Z Fold 8) -> vertical right-hand action rail.
          if (DisplayService.isPassportCoverScreen(
            viewportSize,
            mediaPadding,
          )) {
            return _buildPassportCoverScaffold(
              context,
              theme,
              isSyncSpinnerVisible: isSyncSpinnerVisible,
              maxWidth: constraints.maxWidth,
            );
          }

          // 3. Standard slab phones -> classic bottom-bar phone layout.
          return _buildPhoneScaffold(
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

/// Reactive root widget rendered inside the nested passport-cover [Navigator].
///
/// Because `Navigator.onGenerateRoute` builds its initial route only once,
/// wrapping the home tabs in a [SignalWidget] ensures theme, Feed tab
/// visibility (`cShowFeed`), and unread activity badge (`sUnreadActivity`)
/// updates rebuild cleanly inside the nested route.
class _PassportHomeContent extends SignalWidget {
  const _PassportHomeContent({
    required this.onContextReady,
    required this.buildPage,
  });

  final ValueChanged<BuildContext> onContextReady;
  final Widget Function(
    ThemeData theme, {
    required bool showFeed,
    required bool hasUnreadActivity,
  })
  buildPage;

  @override
  Widget build(BuildContext context) {
    onContextReady(context);
    final ThemeData theme = Theme.of(context);
    final bool showFeed = cShowFeed.value;
    final bool hasUnreadActivity =
        nostrService.sUnreadActivity.value.isNotEmpty;
    return buildPage(
      theme,
      showFeed: showFeed,
      hasUnreadActivity: hasUnreadActivity,
    );
  }
}
