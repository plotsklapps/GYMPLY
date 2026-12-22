import 'package:gymply/modals/exercisehistory_modal.dart';
import 'package:gymply/modals/exercisenote_modal.dart';
import 'package:gymply/modals/exercisestats_modal.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/screens/exercisescreen/stepper_controls.dart';
import 'package:gymply/screens/exercisescreen/strengthset_card.dart';
import 'package:gymply/services/haptic_service.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/resttimer_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:gymply/theme/icons.dart';
import 'package:gymply/widgets/calculator_widget.dart';
import 'package:material_ui/material_ui.dart';

class StrengthExerciseScreen extends StatelessWidget {
  const StrengthExerciseScreen({required this.exercise, super.key});

  final StrengthExercise exercise;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    // Determine values from model's input fields or fall back to last set.
    final double? currentWeight =
        exercise.weightInput ?? exercise.sets.lastOrNull?.weight;
    final int? currentReps =
        exercise.repsInput ?? exercise.sets.lastOrNull?.reps;

    void updateInput(StrengthExercise exercise, {double? weight, int? reps}) {
      workoutService.updateStrengthInput(
        exercise,
        // Do not allow negative input on weight/reps.
        weight: weight != null ? (weight < 0 ? 0 : weight) : null,
        reps: reps != null ? (reps < 0 ? 0 : reps) : null,
      );
    }

    final ButtonStyle compactIconStyle = IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );

    return Scaffold(
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // Weight Row.
                StepperControls(
                  displayText: currentWeight == null
                      ? 'WEIGHT'
                      : currentWeight.toStringAsFixed(0),
                  isPlaceholder: currentWeight == null,
                  heroTagPrefix: 'Weight',
                  onDecrementLarge: () {
                    updateInput(exercise, weight: (currentWeight ?? 0) - 10);
                  },
                  onDecrementSmall: () {
                    updateInput(exercise, weight: (currentWeight ?? 0) - 1);
                  },
                  onIncrementSmall: () {
                    updateInput(exercise, weight: (currentWeight ?? 0) + 1);
                  },
                  onIncrementLarge: () {
                    updateInput(exercise, weight: (currentWeight ?? 0) + 10);
                  },
                ),

                const SizedBox(height: 4),

                // Reps Row.
                StepperControls(
                  displayText: currentReps == null
                      ? 'REPS'
                      : currentReps.toString(),
                  isPlaceholder: currentReps == null,
                  heroTagPrefix: 'Reps',
                  onDecrementLarge: () {
                    updateInput(exercise, reps: (currentReps ?? 0) - 10);
                  },
                  onDecrementSmall: () {
                    updateInput(exercise, reps: (currentReps ?? 0) - 1);
                  },
                  onIncrementSmall: () {
                    updateInput(exercise, reps: (currentReps ?? 0) + 1);
                  },
                  onIncrementLarge: () {
                    updateInput(exercise, reps: (currentReps ?? 0) + 10);
                  },
                ),
                const SizedBox(height: 4),

                Row(
                  children: <Widget>[
                    // History Button.
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                      style: compactIconStyle,
                      onPressed: () async {
                        await ModalService.showModal(
                          context: context,
                          child: ExerciseHistoryModal(exercise: exercise),
                        );
                      },
                      icon: Icon(
                        IconUtils.history,
                        color: theme.colorScheme.secondary,
                      ),
                    ),

                    // Statistics Button.
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                      style: compactIconStyle,
                      onPressed: () async {
                        await ModalService.showModal(
                          context: context,
                          child: ExerciseStatsModal(exercise: exercise),
                        );
                      },
                      icon: Icon(
                        IconUtils.statistics,
                        color: theme.colorScheme.secondary,
                      ),
                    ),

                    // Calculator Button.
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                      style: compactIconStyle,
                      onPressed: () async {
                        // Show metric to us system modal.
                        await ModalService.showModal(
                          context: context,
                          child: const ConvertCalculator(),
                        );
                      },
                      icon: Icon(
                        IconUtils.calculator,
                        color: theme.colorScheme.secondary,
                      ),
                    ),

                    // Note Button.
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                      style: compactIconStyle,
                      onPressed: () async {
                        await ModalService.showModal(
                          context: context,
                          child: ExerciseNoteModal(exercise: exercise),
                        );
                      },
                      icon: Badge(
                        isLabelVisible: exercise.notes.trim().isNotEmpty,
                        backgroundColor: theme.colorScheme.secondary,
                        child: Icon(
                          IconUtils.notes,
                          color: theme.colorScheme.secondary,
                        ),
                      ),
                    ),

                    const SizedBox(width: 8),

                    // Add Set Button.
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          HapticService.heavy();

                          if (currentWeight != null && currentReps != null) {
                            workoutService.addStrengthSet(
                              exercise,
                              currentWeight,
                              currentReps,
                            );

                            if (sAutoStartRestTimer.value) {
                              await RestTimer().resetTimer();
                              await RestTimer().startTimer();
                            }
                          }
                        },
                        icon: const Icon(IconUtils.add),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('ADD SET', maxLines: 1),
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(),
              ],
            ),
          ),

          // Scrollable Set List Section.
          StrengthSetCard(exercise: exercise),
        ],
      ),
    );
  }
}
