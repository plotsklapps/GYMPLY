import 'dart:async';

import 'package:gymply/modals/cardiosetstats_modal.dart';
import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/screens/exercisescreen/animatedset_list.dart';
import 'package:gymply/screens/exercisescreen/timedset_tile.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:material_ui/material_ui.dart';

/// Scrollable list of logged [CardioSet] tiles for a [CardioExercise].
class CardioSetCard extends StatelessWidget {
  /// Creates a [CardioSetCard].
  const CardioSetCard({
    required this.exercise,
    required this.userWeight,
    required this.userAge,
    required this.userSex,
    super.key,
  });

  /// Active cardio exercise whose sets are listed.
  final CardioExercise exercise;

  /// User weight in kg for calorie estimation.
  final double userWeight;

  /// User age in years for calorie estimation.
  final int userAge;

  /// User biological sex index for calorie estimation.
  final int userSex;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AnimatedSetList<CardioSet>(
        exerciseId: exercise.id,
        items: exercise.sets,
        itemBuilder:
            (
              BuildContext context,
              CardioSet set,
              int displayIndex,
              int originalIndex,
            ) {
          final String cardioTime = set.cardioDuration.inMilliseconds
              .formatHMMSSCC();
          final String restTime = set.restDuration.inSeconds.formatMSS();
          final String modeLabel = set.restDuration == Duration.zero
              ? 'STOPWATCH'
              : 'INTERVAL';
          final String distanceLabel = set.distance != null
              ? ' • ${set.distance!.toStringAsFixed(2)} km'
              : '';
          final int setCalories = set.calculateEstimatedCalories(
            userWeight: userWeight,
            userAge: userAge,
            userSex: userSex,
          );
          final String caloriesLabel = userWeight > 0
              ? ' • $setCalories kcal'
              : '';
          final String repsLabel = (set.reps != null && set.reps! > 0)
              ? ' • ${set.reps} reps'
              : '';

          return TimedSetTile(
            displayIndex: displayIndex,
            title: set.restDuration == Duration.zero
                ? set.totalDuration.inMilliseconds.formatHMMSSCC()
                : 'CARDIO: $cardioTime REST: $restTime',
            subtitleText: '$modeLabel$distanceLabel$caloriesLabel$repsLabel',
            intensity: set.intensity ?? 1,
            onDelete: () => workoutService.deleteCardioSet(exercise, set),
            onAddStats: () {
              // Retrieve previous input for faster logging.
              final double stickyDistance =
                  (set.distance != null && set.distance! > 0)
                  ? set.distance!
                  : (exercise.distanceInput ?? 0.0);
              final int stickyIntensity =
                  (set.intensity != null && set.intensity! > 0)
                  ? set.intensity!
                  : (exercise.intensityInput ?? 1);
              final int stickyReps = (set.reps != null && set.reps! > 0)
                  ? set.reps!
                  : (exercise.repsInput ?? 1);

              unawaited(
                ModalService.showModal(
                  context: context,
                  child: CardioSetStatsModal(
                    initialDistance: stickyDistance,
                    initialIntensity: stickyIntensity,
                    initialReps: stickyReps,
                    onConfirm: (double distance, int intensity, int reps) {
                      workoutService.updateCardioSet(
                        exercise,
                        set,
                        intensity: intensity,
                        distance: distance,
                        reps: reps,
                      );
                    },
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
