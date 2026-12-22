import 'package:flutter_body_atlas/flutter_body_atlas.dart' as atlas;
import 'package:gymply/models/exercise_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/screens/statisticsscreen/exercisedetailcard_widget.dart';
import 'package:gymply/screens/statisticsscreen/monthstat_widget.dart';
import 'package:gymply/screens/statisticsscreen/prcard_widget.dart';
import 'package:gymply/screens/statisticsscreen/sectionheader_widget.dart';
import 'package:gymply/screens/statisticsscreen/stattile_widget.dart';
import 'package:gymply/services/atlas_mapper.dart';
import 'package:gymply/services/atlas_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/bodymetrics_signal.dart';
import 'package:gymply/signals/workouthistory_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

/// Converts [date] to a monotonic absolute quarter index (`year * 4 + q`,
/// where `q` is `0..3` for Q1..Q4).
int quarterIndexOf(DateTime date) => date.year * 4 + ((date.month - 1) ~/ 3);

/// Computes the inclusive `[minQuarter, maxQuarter]` bounds for the quarterly
/// workout heatmap on [StatisticsScreen]:
///
/// - **Past:** reaches back to the quarter of the very first recorded workout
///   (no matter how many years ago), and no earlier; defaults to the current
///   quarter when there is no prior history yet.
/// - **Future:** stops at the immediately following upcoming quarter
///   (`currentQuarter + 1`), allowing seamless swiping across year boundaries
///   (e.g. from Dec 2026 into Q1 2027) without scrolling through empty future
///   quarters.
({int minQuarter, int maxQuarter}) computeStatisticsQuarterRange({
  required DateTime now,
  required Iterable<DateTime> workoutDates,
}) {
  final int currentQuarter = quarterIndexOf(now);
  int minQuarter = currentQuarter;
  int maxQuarter = currentQuarter + 1;

  for (final DateTime date in workoutDates) {
    final int quarter = quarterIndexOf(date);
    if (quarter < minQuarter) minQuarter = quarter;
    if (quarter > maxQuarter) maxQuarter = quarter;
  }

  return (minQuarter: minQuarter, maxQuarter: maxQuarter);
}

class StatisticsScreen extends SignalStatefulWidget {
  const StatisticsScreen({@visibleForTesting this.nowOverride, super.key});

  /// Optional clock override for deterministic multi-year widget tests.
  final DateTime? nowOverride;

  @override
  State<StatisticsScreen> createState() {
    return _StatisticsScreenState();
  }
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  late final PageController _pageController;
  late int _visibleQuarter;
  late int _lastMinQuarter;

  DateTime get _now => widget.nowOverride ?? DateTime.now();

  Iterable<DateTime> _collectWorkoutDates(
    List<Workout> history,
    Workout activeWorkout,
  ) {
    final List<DateTime> dates = history
        .map((Workout w) => w.dateTime)
        .toList();
    if (activeWorkout.exercises.isNotEmpty && !activeWorkout.isRoutine) {
      dates.add(activeWorkout.dateTime);
    }
    return dates;
  }

  @override
  void initState() {
    super.initState();
    final DateTime now = _now;
    final ({int minQuarter, int maxQuarter}) range =
        computeStatisticsQuarterRange(
          now: now,
          workoutDates: _collectWorkoutDates(
            sWorkoutHistory.value,
            sActiveWorkout.value,
          ),
        );
    _visibleQuarter = quarterIndexOf(now);
    _lastMinQuarter = range.minQuarter;
    final int initialPage = (_visibleQuarter - range.minQuarter).clamp(
      0,
      range.maxQuarter - range.minQuarter,
    );
    _pageController = PageController(initialPage: initialPage);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<Workout> history = sWorkoutHistory.value;
    final Workout activeWorkout = sActiveWorkout.value;
    final double userWeight = sWeight.value;
    final double userWeightKg = sUseLbs.value
        ? userWeight / 2.20462
        : userWeight;
    final int userAge = sAge.value;
    final int userSex = sSex.value;

    final Set<String> workoutDateKeys = history.map((Workout w) {
      return w.dateKey;
    }).toSet();
    if (activeWorkout.exercises.isNotEmpty && !activeWorkout.isRoutine) {
      workoutDateKeys.add(activeWorkout.dateKey);
    }

    final Workout? currentWorkout = activeWorkout.exercises.isEmpty
        ? null
        : activeWorkout;

    final String weightUnit = sUseLbs.value ? 'lbs' : 'kg';

    final String avgWeight =
        currentWorkout?.avgWorkoutWeight.toStringAsFixed(1) ?? '0.0';
    final String cardioDist =
        currentWorkout?.totalCardioDistance.toStringAsFixed(1) ?? '0.0';
    final String cardioCals =
        currentWorkout
            ?.calculateTotalCardioCalories(
              userWeight: userWeightKg,
              userAge: userAge,
              userSex: userSex,
            )
            .toString() ??
        '0';
    final String stretchCals =
        currentWorkout
            ?.calculateTotalStretchCalories(
              userWeight: userWeightKg,
              userAge: userAge,
              userSex: userSex,
            )
            .toString() ??
        '0';

    final List<Map<String, dynamic>> workoutPRs = currentWorkout != null
        ? workoutService.getWorkoutPRs(currentWorkout)
        : <Map<String, dynamic>>[];

    final List<MuscleGroup> workedMuscles = <MuscleGroup>[];
    if (currentWorkout != null) {
      for (final WorkoutExercise ex in currentWorkout.exercises) {
        if (ex is StrengthExercise) {
          workedMuscles.add(ex.muscleGroup);
        }
      }
    }

    final Map<String, double> intensityMap = getAtlasIntensityMap(
      workedMuscles,
    );

    final Map<atlas.MuscleInfo, Color> atlasColors = atlasService
        .getAtlasColors(workedMuscles, theme.colorScheme);

    final ({int minQuarter, int maxQuarter}) quarterRange =
        computeStatisticsQuarterRange(
          now: _now,
          workoutDates: _collectWorkoutDates(history, activeWorkout),
        );
    final int quarterCount =
        quarterRange.maxQuarter - quarterRange.minQuarter + 1;

    // Keep the currently visible quarter anchored if older history is restored
    // or deleted (which shifts minQuarter).
    if (quarterRange.minQuarter != _lastMinQuarter) {
      _lastMinQuarter = quarterRange.minQuarter;
      final int targetPage = (_visibleQuarter - quarterRange.minQuarter).clamp(
        0,
        quarterCount - 1,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pageController.hasClients) {
          _pageController.jumpToPage(targetPage);
        }
      });
    }

    return Scaffold(
      body: Column(
        children: <Widget>[
          SizedBox(
            height: 108,
            child: PageView.builder(
              controller: _pageController,
              itemCount: quarterCount,
              onPageChanged: (int pageIndex) {
                _visibleQuarter = quarterRange.minQuarter + pageIndex;
              },
              itemBuilder: (BuildContext context, int pageIndex) {
                final int absoluteQuarter = quarterRange.minQuarter + pageIndex;
                final int year = absoluteQuarter ~/ 4;
                final int quarterInYear = absoluteQuarter % 4;
                return LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints box) {
                    // Use 32dp side margins on normal widths; tighten gently on
                    // narrow passport cover screens with Display Zoom enabled
                    // (e.g. Fold 8 zoomed to ~304dp left pane) so the 3x88dp
                    // MonthStat tiles never overflow horizontally.
                    final double horizontalPadding = box.maxWidth >= 340
                        ? 32
                        : (box.maxWidth >= 296 ? 12 : 4);
                    return Padding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        6,
                        horizontalPadding,
                        0,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: List<Widget>.generate(3, (
                          int monthInQuarter,
                        ) {
                          final int month =
                              (quarterInYear * 3) + monthInQuarter + 1;
                          return MonthStat(
                            date: DateTime(year, month),
                            workoutDateKeys: workoutDateKeys,
                            showYear: monthInQuarter == 0,
                          );
                        }),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          const Divider(),
          Expanded(
            child: currentWorkout == null
                ? const Center(child: Text('No workout recorded today.'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    children: <Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  currentWorkout.title,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  currentWorkout.formattedDate,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (workoutPRs.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 12),
                        const StatisticsSectionHeader(
                          title: 'NEW ACHIEVEMENTS',
                        ),
                        PRCard(workoutPRs: workoutPRs),
                      ],
                      if (intensityMap.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 12),
                        const StatisticsSectionHeader(
                          title: 'MUSCLE ACTIVATION',
                        ),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: SizedBox(
                                height: 250,
                                child: atlas.BodyAtlasView<atlas.MuscleInfo>(
                                  view: atlas.AtlasAsset.musclesFront,
                                  resolver: const atlas.MuscleResolver(),
                                  colorMapping: atlasColors,
                                ),
                              ),
                            ),
                            Expanded(
                              child: SizedBox(
                                height: 250,
                                child: atlas.BodyAtlasView<atlas.MuscleInfo>(
                                  view: atlas.AtlasAsset.musclesBack,
                                  resolver: const atlas.MuscleResolver(),
                                  colorMapping: atlasColors,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      const StatisticsSectionHeader(title: 'WORKOUT OVERVIEW'),
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 3,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        children: <Widget>[
                          StatTile(
                            label: 'Exercises',
                            value: currentWorkout.exerciseCount.toString(),
                            icon: IconUtils.dumbbell,
                          ),
                          StatTile(
                            label: 'Sets',
                            value: currentWorkout.totalSets.toString(),
                            icon: IconUtils.numbers,
                          ),
                          StatTile(
                            label: 'Time',
                            value: currentWorkout.totalDuration.formatHHMM(),
                            icon: IconUtils.clock,
                          ),
                        ],
                      ),
                      if (currentWorkout.strengthExerciseCount > 0) ...<Widget>[
                        const SizedBox(height: 12),
                        const StatisticsSectionHeader(title: 'STRENGTH TOTALS'),
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 3,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          children: <Widget>[
                            StatTile(
                              label: 'Volume',
                              value:
                                  '${currentWorkout.totalStrengthVolume} '
                                  '$weightUnit',
                              icon: IconUtils.weight,
                            ),
                            StatTile(
                              label: 'Reps',
                              value: currentWorkout.totalReps.toString(),
                              icon: IconUtils.numbers,
                            ),
                            StatTile(
                              label: 'Avg Weight',
                              value: '$avgWeight$weightUnit',
                              icon: IconUtils.speed,
                            ),
                          ],
                        ),
                      ],
                      if (currentWorkout.cardioExerciseCount > 0) ...<Widget>[
                        const SizedBox(height: 12),
                        const StatisticsSectionHeader(title: 'CARDIO TOTALS'),
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 3,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          children: <Widget>[
                            StatTile(
                              label: 'Distance',
                              value: '${cardioDist}km',
                              icon: IconUtils.ruler,
                            ),
                            StatTile(
                              label: 'Calories',
                              value: '${cardioCals}kcal',
                              icon: IconUtils.fire,
                            ),
                            StatTile(
                              label: 'Duration',
                              value: currentWorkout.totalCardioTime.format(),
                              icon: IconUtils.stopwatch,
                            ),
                          ],
                        ),
                      ],
                      if (currentWorkout.stretchExerciseCount > 0) ...<Widget>[
                        const SizedBox(height: 12),
                        const StatisticsSectionHeader(title: 'STRETCH TOTALS'),
                        GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 3,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          children: <Widget>[
                            StatTile(
                              label: 'Stretch Count',
                              value: currentWorkout.stretchExerciseCount
                                  .toString(),
                              icon: IconUtils.numbers,
                            ),
                            StatTile(
                              label: 'Calories',
                              value: '${stretchCals}kcal',
                              icon: IconUtils.fire,
                            ),
                            StatTile(
                              label: 'Duration',
                              value: currentWorkout.totalStretchTime.format(),
                              icon: IconUtils.stopwatch,
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      const StatisticsSectionHeader(
                        title: 'EXERCISE BREAKDOWN',
                      ),
                      ...currentWorkout.exercises.map((WorkoutExercise ex) {
                        return ExerciseDetailCard(exercise: ex);
                      }),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
