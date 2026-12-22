import 'dart:async';

import 'package:gymply/modals/stretchsetstats_modal.dart';
import 'package:gymply/models/stretch_model.dart';
import 'package:gymply/screens/exercisescreen/animatedset_list.dart';
import 'package:gymply/screens/exercisescreen/timedset_tile.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:material_ui/material_ui.dart';

/// Scrollable list of logged [StretchSet] tiles for a [StretchExercise].
class StretchSetCard extends StatelessWidget {
  /// Creates a [StretchSetCard].
  const StretchSetCard({
    required this.exercise,
    required this.userWeight,
    required this.userAge,
    required this.userSex,
    super.key,
  });

  /// Active stretch exercise whose sets are listed.
  final StretchExercise exercise;

  /// User weight in kg for calorie estimation.
  final double userWeight;

  /// User age in years for calorie estimation.
  final int userAge;

  /// User biological sex index for calorie estimation.
  final int userSex;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AnimatedSetList<StretchSet>(
        exerciseId: exercise.id,
        items: exercise.sets,
        itemBuilder:
            (
              BuildContext context,
              StretchSet set,
              int displayIndex,
              int originalIndex,
            ) {
          final String stretchTime = set.stretchDuration.inMilliseconds
              .formatHMMSSCC();
          final String restTime = set.restDuration.inSeconds.formatMSS();
          final String modeLabel = set.restDuration == Duration.zero
              ? 'STOPWATCH'
              : 'INTERVAL';
          final int setCalories = set.calculateEstimatedCalories(
            userWeight: userWeight,
            userAge: userAge,
            userSex: userSex,
          );
          final String caloriesLabel = userWeight > 0
              ? ' • $setCalories kcal'
              : '';

          return TimedSetTile(
            displayIndex: displayIndex,
            title: set.restDuration == Duration.zero
                ? set.totalDuration.inMilliseconds.formatHMMSSCC()
                : 'STRETCH: $stretchTime REST: $restTime',
            subtitleText: '$modeLabel$caloriesLabel',
            intensity: set.intensity ?? 1,
            onDelete: () => workoutService.deleteStretchSet(exercise, set),
            onAddStats: () {
              // Retrieve previous input for faster logging.
              final int stickyIntensity =
                  (set.intensity != null && set.intensity! > 0)
                  ? set.intensity!
                  : (exercise.intensityInput ?? 1);

              unawaited(
                ModalService.showModal(
                  context: context,
                  child: StretchSetStatsModal(
                    initialIntensity: stickyIntensity,
                    onConfirm: (int intensity) {
                      workoutService.updateStretchSet(
                        exercise,
                        set,
                        intensity: intensity,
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
