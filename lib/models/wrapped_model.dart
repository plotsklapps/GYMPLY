import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/models/exercise_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/textformat_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

/// Timeframe represented by a GYMPLY Wrapped reel.
enum WrappedPeriod {
  /// Weekly summary (Monday–Sunday).
  weekly,

  /// Monthly summary.
  monthly,

  /// Full calendar-year summary.
  yearly,
}

/// Ranked muscle group entry shown on Slide 3 (Muscle Focus).
class WrappedMuscleRank {
  /// Creates a [WrappedMuscleRank].
  const WrappedMuscleRank({
    required this.muscle,
    required this.score,
    required this.share,
  });

  /// Trained muscle group.
  final MuscleGroup muscle;

  /// Metric value (volume, sets, or reps) used for ranking.
  final double score;

  /// Fraction of the top muscle's score (`0.0 .. 1.0`) for bar width.
  final double share;
}

/// Ranked exercise entry shown on Slide 4 (Favorites & PRs).
class WrappedExerciseRank {
  /// Creates a [WrappedExerciseRank].
  const WrappedExerciseRank({required this.name, required this.sets});

  /// Display name of the exercise.
  final String name;

  /// Total sets logged for this exercise in the period.
  final int sets;
}

/// Aggregated statistics powering GYMPLY's unified Wrapped reel across
/// Weekly, Monthly, and Yearly summaries.
class WrappedStats {
  /// Creates a [WrappedStats] snapshot.
  const WrappedStats({
    required this.period,
    required this.periodTitle,
    required this.periodSubtitle,
    required this.totalWorkouts,
    required this.uniqueDaysTrained,
    required this.totalDurationSecs,
    required this.totalSets,
    required this.totalReps,
    required this.totalVolume,
    required this.weightUnit,
    required this.totalCardioKm,
    required this.totalCardioTime,
    required this.totalStretchTime,
    required this.busiestHighlight,
    required this.peakSessionTitle,
    required this.peakSessionDetail,
    required this.allWorkedMuscles,
    required this.top3Muscles,
    required this.leastTrainedMuscle,
    required this.leastWasSkipped,
    required this.topExercises,
    required this.top3Equipment,
    required this.prCount,
    required this.topPrHighlight,
    required this.photoPaths,
    required this.durationSeconds,
  });

  /// Builds a [WrappedStats] snapshot from the filtered [workouts] of a
  /// weekly, monthly, or yearly summary.
  factory WrappedStats.fromWorkouts({
    required WrappedPeriod period,
    required String periodTitle,
    required String periodSubtitle,
    required List<Workout> workouts,
    required String weightUnit,
    String? imageBaseDir,
    bool Function(String path)? fileExistsOverride,
  }) {
    final List<Workout> chronological = List<Workout>.from(workouts)
      ..sort((Workout a, Workout b) => a.dateTime.compareTo(b.dateTime));

    final int totalWorkouts = chronological.length;
    final int uniqueDaysTrained = chronological
        .map((Workout w) => w.dateKey)
        .toSet()
        .length;

    int totalDurationSecs = 0;
    int totalSets = 0;
    int totalReps = 0;
    double totalVolume = 0;
    double totalCardioKm = 0;
    Duration totalCardioTime = Duration.zero;
    Duration totalStretchTime = Duration.zero;

    final Map<MuscleGroup, double> muscleVolume = <MuscleGroup, double>{};
    final List<MuscleGroup> allWorkedMuscles = <MuscleGroup>[];
    final Map<String, int> exerciseSetCounts = <String, int>{};
    final Map<Equipment, int> equipmentCounts = <Equipment, int>{};

    Workout? peakVolumeWorkout;
    Workout? peakSetsWorkout;
    int prCount = 0;
    String? topPrHighlight;
    double bestPrWeight = -1;

    for (final Workout w in chronological) {
      totalDurationSecs += w.totalDuration;
      totalSets += w.totalSets;
      totalReps += w.totalReps;
      totalVolume += w.totalStrengthVolume;
      totalCardioKm += w.totalCardioDistance;
      totalCardioTime += w.totalCardioTime;
      totalStretchTime += w.totalStretchTime;

      if (peakVolumeWorkout == null ||
          w.totalStrengthVolume > peakVolumeWorkout.totalStrengthVolume) {
        peakVolumeWorkout = w;
      }
      if (peakSetsWorkout == null || w.totalSets > peakSetsWorkout.totalSets) {
        peakSetsWorkout = w;
      }

      final List<Map<String, dynamic>> prs = workoutService.getWorkoutPRs(w);
      prCount += prs.length;
      for (final Map<String, dynamic> pr in prs) {
        final String exName = (pr['exerciseName'] as String?) ?? '';
        final String type = (pr['type'] as String?) ?? '';
        final dynamic val = pr['value'];
        if (type == 'REP' && val is num && val.toDouble() > bestPrWeight) {
          bestPrWeight = val.toDouble();
          topPrHighlight = '$exName • ${val.toStringAsFixed(0)} $weightUnit';
        } else if (topPrHighlight == null && exName.isNotEmpty) {
          topPrHighlight = exName;
        }
      }

      for (final WorkoutExercise ex in w.exercises) {
        exerciseSetCounts[ex.exerciseName] =
            (exerciseSetCounts[ex.exerciseName] ?? 0) + ex.totalSets;

        if (ex is StrengthExercise) {
          // Rank muscles by volume when present, falling back to sets so
          // bodyweight strength work still ranks accurately.
          final double score = ex.totalWeight > 0
              ? ex.totalWeight
              : ex.totalSets.toDouble();
          muscleVolume[ex.muscleGroup] =
              (muscleVolume[ex.muscleGroup] ?? 0) + score;
          allWorkedMuscles.add(ex.muscleGroup);
          equipmentCounts[ex.equipment] =
              (equipmentCounts[ex.equipment] ?? 0) + 1;
        } else if (ex is CardioExercise) {
          equipmentCounts[ex.equipment] =
              (equipmentCounts[ex.equipment] ?? 0) + 1;
        }
      }
    }

    // Rank top 3 muscle groups (1st, 2nd, 3rd).
    final List<MapEntry<MuscleGroup, double>> sortedMuscles =
        muscleVolume.entries.toList()..sort(
          (MapEntry<MuscleGroup, double> a, MapEntry<MuscleGroup, double> b) =>
              b.value.compareTo(a.value),
        );
    final double maxMuscleScore = sortedMuscles.isNotEmpty
        ? sortedMuscles.first.value
        : 1;
    final List<WrappedMuscleRank> top3Muscles = sortedMuscles.take(3).map((
      MapEntry<MuscleGroup, double> e,
    ) {
      return WrappedMuscleRank(
        muscle: e.key,
        score: e.value,
        share: maxMuscleScore > 0 ? (e.value / maxMuscleScore) : 0,
      );
    }).toList();

    // Find skipped or least-trained muscle (excluding fullbody).
    MuscleGroup? leastTrainedMuscle;
    bool leastWasSkipped = false;
    for (final MuscleGroup mg in MuscleGroup.values) {
      if (mg != MuscleGroup.fullbody && !muscleVolume.containsKey(mg)) {
        leastTrainedMuscle = mg;
        leastWasSkipped = true;
        break;
      }
    }
    if (leastTrainedMuscle == null && sortedMuscles.length > 1) {
      leastTrainedMuscle = sortedMuscles.last.key;
    }

    // Top 3 exercises by sets logged.
    final List<MapEntry<String, int>> sortedExercises =
        exerciseSetCounts.entries.toList()..sort(
          (MapEntry<String, int> a, MapEntry<String, int> b) =>
              b.value.compareTo(a.value),
        );
    final List<WrappedExerciseRank> topExercises = sortedExercises
        .take(3)
        .map(
          (MapEntry<String, int> e) =>
              WrappedExerciseRank(name: e.key, sets: e.value),
        )
        .toList();

    // Top 3 most frequently used equipment types.
    final List<MapEntry<Equipment, int>> sortedEquip =
        equipmentCounts.entries.toList()..sort(
          (MapEntry<Equipment, int> a, MapEntry<Equipment, int> b) =>
              b.value.compareTo(a.value),
        );
    final List<Equipment> top3Equipment = sortedEquip
        .take(3)
        .map((MapEntry<Equipment, int> e) => e.key)
        .toList();

    // Period-specific "busiest" sentence.
    final String busiestHighlight = _buildBusiestHighlight(
      period: period,
      workouts: chronological,
      peakWorkout: peakVolumeWorkout ?? peakSetsWorkout,
    );

    // Peak session details.
    final Workout? bestSession =
        (peakVolumeWorkout != null && peakVolumeWorkout.totalStrengthVolume > 0)
        ? peakVolumeWorkout
        : peakSetsWorkout;
    final String peakSessionTitle = bestSession?.title ?? 'Top Session';
    final NumberFormat decimalFmt = NumberFormat.decimalPattern();
    final String peakDate = bestSession == null
        ? ''
        : DateFormat('MMM d').format(bestSession.dateTime);
    final String peakSessionDetail = bestSession == null
        ? ''
        : bestSession.totalStrengthVolume > 0
        ? '${decimalFmt.format(bestSession.totalStrengthVolume.round())} '
              '$weightUnit • $peakDate'
        : '${bestSession.totalSets} sets • $peakDate';

    // Select workout photos paced appropriately for Weekly / Monthly / Yearly.
    final List<String> photoPaths = selectWrappedPhotos(
      period: period,
      workouts: chronological,
      imageBaseDir: imageBaseDir,
      fileExists:
          fileExistsOverride ??
          ((String resolvedPath) => kIsWeb || File(resolvedPath).existsSync()),
    );

    // 24.0s total (1.0s intro + 22.0s across 4 readable slides + 1.0s outro).
    const double durationSeconds = 24;

    return WrappedStats(
      period: period,
      periodTitle: periodTitle,
      periodSubtitle: periodSubtitle,
      totalWorkouts: totalWorkouts,
      uniqueDaysTrained: uniqueDaysTrained,
      totalDurationSecs: totalDurationSecs,
      totalSets: totalSets,
      totalReps: totalReps,
      totalVolume: totalVolume,
      weightUnit: weightUnit,
      totalCardioKm: totalCardioKm,
      totalCardioTime: totalCardioTime,
      totalStretchTime: totalStretchTime,
      busiestHighlight: busiestHighlight,
      peakSessionTitle: peakSessionTitle,
      peakSessionDetail: peakSessionDetail,
      allWorkedMuscles: allWorkedMuscles,
      top3Muscles: top3Muscles,
      leastTrainedMuscle: leastTrainedMuscle,
      leastWasSkipped: leastWasSkipped,
      topExercises: topExercises,
      top3Equipment: top3Equipment,
      prCount: prCount,
      topPrHighlight: topPrHighlight,
      photoPaths: photoPaths,
      durationSeconds: durationSeconds,
    );
  }

  /// Selects a well-paced list of existing photo file paths for Slide 1's
  /// falling photo stack:
  ///
  /// - **Weekly:** keeps all photos (up to 12), falling gently.
  /// - **Monthly:** keeps at most 2 photos per week, capped at 12.
  /// - **Yearly:** keeps at most 2 photos per active week and evenly samples
  ///   down to at most 18 photos across the whole year so the montage stays
  ///   fast, balanced, and crisp.
  static List<String> selectWrappedPhotos({
    required WrappedPeriod period,
    required List<Workout> workouts,
    required bool Function(String path) fileExists,
    String? imageBaseDir,
  }) {
    final Map<String, List<String>> photosByWeek = <String, List<String>>{};
    final List<String> allExisting = <String>[];

    String? resolvePhoto(String rawPath) {
      if (rawPath.isEmpty) return null;
      if (kIsWeb) return rawPath;
      // Workout photos are stored as relative filenames inside workout_images/
      // (see ImageService.pickAndSaveImage). Resolve relative paths first, and
      // fall back to basename inside imageBaseDir if an old absolute iOS
      // sandbox path is ever encountered.
      final String candidate = (imageBaseDir != null && !p.isAbsolute(rawPath))
          ? p.join(imageBaseDir, rawPath)
          : rawPath;
      if (fileExists(candidate)) return candidate;
      if (imageBaseDir != null) {
        final String fallback = p.join(imageBaseDir, p.basename(rawPath));
        if (fallback != candidate && fileExists(fallback)) return fallback;
      }
      return null;
    }

    for (final Workout w in workouts) {
      final int weekBucket =
          w.dateTime.difference(DateTime(w.dateTime.year)).inDays ~/ 7;
      final String weekKey = '${w.dateTime.year}_$weekBucket';
      for (final String rawPath in w.imagePaths) {
        final String? resolved = resolvePhoto(rawPath);
        if (resolved == null) continue;
        allExisting.add(resolved);
        final List<String> weekList = photosByWeek.putIfAbsent(
          weekKey,
          () => <String>[],
        );
        if (weekList.length < 2) {
          weekList.add(resolved);
        }
      }
    }

    if (allExisting.isEmpty) return const <String>[];

    if (period == WrappedPeriod.weekly) {
      return allExisting.take(12).toList();
    }

    final List<String> weeklyCapped = photosByWeek.values
        .expand((List<String> list) => list)
        .toList();
    final int maxPhotos = period == WrappedPeriod.monthly ? 12 : 18;
    if (weeklyCapped.length <= maxPhotos) return weeklyCapped;

    // Evenly sample across the timeline so early, mid, and late period photos
    // are all represented.
    final List<String> sampled = <String>[];
    final double step = (weeklyCapped.length - 1) / (maxPhotos - 1);
    for (int i = 0; i < maxPhotos; i++) {
      sampled.add(weeklyCapped[(i * step).round()]);
    }
    return sampled;
  }

  static String _buildBusiestHighlight({
    required WrappedPeriod period,
    required List<Workout> workouts,
    required Workout? peakWorkout,
  }) {
    if (workouts.isEmpty) return '';

    if (period == WrappedPeriod.yearly || period == WrappedPeriod.monthly) {
      final Map<int, int> counts = <int, int>{};
      for (final Workout w in workouts) {
        final int bucket = period == WrappedPeriod.yearly
            ? w.dateTime.month
            : ((w.dateTime.day - 1) ~/ 7) + 1;
        counts[bucket] = (counts[bucket] ?? 0) + 1;
      }
      final MapEntry<int, int> top = counts.entries.reduce(
        (MapEntry<int, int> a, MapEntry<int, int> b) =>
            a.value >= b.value ? a : b,
      );
      final String s = top.value == 1 ? 'session' : 'sessions';
      if (period == WrappedPeriod.yearly) {
        final String monthName = DateFormat(
          'MMMM',
        ).format(DateTime(workouts.first.dateTime.year, top.key));
        return 'Your busiest month was $monthName (${top.value} $s).';
      }
      return 'Your busiest stretch was Week ${top.key} (${top.value} $s).';
    }

    if (peakWorkout != null) {
      final String weekday = DateFormat('EEEE').format(peakWorkout.dateTime);
      return 'Your strongest day was $weekday.';
    }
    return '';
  }

  /// Period category (`weekly`, `monthly`, or `yearly`).
  final WrappedPeriod period;

  /// Bold headline shown on the intro and header (e.g. `2026 WRAPPED`).
  final String periodTitle;

  /// Secondary subtitle (e.g. `YEAR IN REVIEW` or `DEC 8 – DEC 14`).
  final String periodSubtitle;

  /// Number of recorded workout sessions in this period.
  final int totalWorkouts;

  /// Number of unique calendar days trained in this period.
  final int uniqueDaysTrained;

  /// Combined workout duration in seconds.
  final int totalDurationSecs;

  /// Combined total sets logged across all exercise types.
  final int totalSets;

  /// Combined strength repetitions logged.
  final int totalReps;

  /// Combined strength volume lifted in [weightUnit].
  final double totalVolume;

  /// Active display unit (`kg` or `lbs`).
  final String weightUnit;

  /// Combined cardio distance in km.
  final double totalCardioKm;

  /// Combined cardio active duration.
  final Duration totalCardioTime;

  /// Combined stretching duration.
  final Duration totalStretchTime;

  /// Conversational period highlight sentence (e.g. busiest month).
  final String busiestHighlight;

  /// Title of the highest-output session in this period.
  final String peakSessionTitle;

  /// Summary metric + date of the peak session.
  final String peakSessionDetail;

  /// Full list of worked muscle groups (preserving frequency for BodyAtlas
  /// heat-map tinting).
  final List<MuscleGroup> allWorkedMuscles;

  /// Top 1–3 most-trained muscle groups in descending order.
  final List<WrappedMuscleRank> top3Muscles;

  /// Skipped or least-trained muscle group (if any).
  final MuscleGroup? leastTrainedMuscle;

  /// Whether [leastTrainedMuscle] had zero logged work in this period.
  final bool leastWasSkipped;

  /// Top 1–3 most performed exercises by total sets.
  final List<WrappedExerciseRank> topExercises;

  /// Top 1–3 most frequently used equipment types.
  final List<Equipment> top3Equipment;

  /// Total new personal records set in this period.
  final int prCount;

  /// Optional standout PR callout string.
  final String? topPrHighlight;

  /// Curated list of existing workout photo paths for Slide 1's falling stack.
  final List<String> photoPaths;

  /// Total reel length in seconds (24s: 2s intro, 20s slides, 2s outro).
  final double durationSeconds;

  /// Exact normalized `[0.0 .. 1.0]` boundaries for the 6 segments
  /// (Intro, Slide 1, Slide 2, Slide 3, Slide 4, Outro) shared between the
  /// reel renderer and the story progress bars.
  List<double> get segmentBoundaries {
    const double introEnd = 2;
    final double outroStart = durationSeconds - 2;
    final double body = outroStart - introEnd;
    final bool longPhotoSlide = photoPaths.length >= 10;
    final double s1End = introEnd + body * (longPhotoSlide ? 0.31 : 0.27);
    final double s2End = s1End + body * (longPhotoSlide ? 0.22 : 0.23);
    final double s3End = s2End + body * (longPhotoSlide ? 0.25 : 0.27);
    return <double>[
      0,
      introEnd / durationSeconds,
      s1End / durationSeconds,
      s2End / durationSeconds,
      s3End / durationSeconds,
      outroStart / durationSeconds,
      1,
    ];
  }

  /// Friendly capitalized name for the #1 muscle group, if any.
  String? get topMuscleName => top3Muscles.isNotEmpty
      ? top3Muscles.first.muscle.name.capitalizeFirst()
      : null;

  /// Friendly capitalized name for the least/skipped muscle group, if any.
  String? get leastMuscleName => leastTrainedMuscle?.name.capitalizeFirst();
}
