import 'package:gymply/modals/deleteworkout_modal.dart';
import 'package:gymply/modals/searchmodal/search_modal.dart';
import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/models/exercise_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/stretch_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/screens/exercisescreen/cardioexercise_screen.dart';
import 'package:gymply/screens/exercisescreen/strengthexercise_screen.dart';
import 'package:gymply/screens/exercisescreen/stretchexercise_screen.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/selectedexercise_signal.dart';
import 'package:gymply/widgets/supersetcard_deck.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

/// Host screen for logging the currently selected exercise (or 2-exercise
/// superset) in the active workout.
///
/// Renders [SupersetCardDeck] persistently at the top so switching between two
/// paired superset exercises smoothly animates the 3/4 ↔ 1/4 overlapping cards
/// while the logging controls below switch cleanly between Strength, Cardio,
/// and Stretch views.
class ExerciseScreen extends SignalWidget {
  /// Creates the [ExerciseScreen].
  const ExerciseScreen({super.key});

  Future<void> _openExercisePicker(
    BuildContext context, {
    required void Function(ExercisePath path) onSelected,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: ModalService.maxModalWidth),
      builder: (BuildContext context) {
        return SearchModal(onExerciseSelected: onSelected);
      },
    );
  }

  Future<void> _confirmRemoveFromSuperset(
    BuildContext context,
    WorkoutExercise target,
  ) async {
    if (target.totalSets > 0) {
      final bool confirmed = await ModalService.showModal(
        context: context,
        child: DeleteWorkoutModal(
          title: 'DELETE EXERCISE',
          message:
              'Are you sure you want to delete ${target.exerciseName} and its '
              'logged sets? This action cannot be undone.',
        ),
      );
      if (!confirmed) return;
    }

    workoutService.deleteExercise(target);
  }

  @override
  Widget build(BuildContext context) {
    final WorkoutExercise? selected = sSelectedExercise.value;
    final List<WorkoutExercise> workoutExercises =
        sActiveWorkout.value.exercises;

    // Show placeholder when no exercise is selected.
    if (selected == null) {
      return const Scaffold(
        body: Center(
          child: Text('Select an exercise from your workout to start logging.'),
        ),
      );
    }

    // Resolve the freshest exercise instance from sActiveWorkout so logged
    // sets and superset links stay continuously synchronized.
    final int selectedIndex = workoutExercises.indexOf(selected);
    final WorkoutExercise active = selectedIndex != -1
        ? workoutExercises[selectedIndex]
        : workoutExercises.firstWhere(
            (WorkoutExercise ex) => ex.id == selected.id,
            orElse: () => selected,
          );

    // Resolve optional persistent superset partner (ordered as in the workout
    // so Card 1 stays on the left and Card 2 stays on the right).
    final String? supersetId = active.supersetId;
    final List<WorkoutExercise> pair =
        supersetId != null && supersetId.isNotEmpty
        ? workoutExercises
              .where((WorkoutExercise ex) => ex.supersetId == supersetId)
              .take(2)
              .toList()
        : <WorkoutExercise>[active];

    final WorkoutExercise first = pair.isNotEmpty ? pair.first : active;
    final WorkoutExercise? second = pair.length >= 2 ? pair[1] : null;
    final int activeIndex =
        second != null &&
            (identical(second, active) ||
                (second.id == active.id && first.id != active.id))
        ? 1
        : 0;

    return Scaffold(
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // Keep the full 200dp card height on standard phones and tablets;
          // scale down proportionally on short passport cover screens (closed
          // iPhone Duo / Samsung Fold 8) so weight/rep controls and logged
          // sets stay visible below without overflowing.
          final double deckHeight = constraints.maxHeight >= 480
              ? 200
              : (constraints.maxHeight * 0.34).clamp(112, 200);

          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: SupersetCardDeck(
                  first: first,
                  second: second,
                  activeIndex: activeIndex,
                  height: deckHeight,
                  onSelectIndex: (int index) {
                    sSelectedExercise.value = index == 0 ? first : second;
                  },
                  onAddSuperset: () async {
                    await _openExercisePicker(
                      context,
                      onSelected: (ExercisePath path) {
                        workoutService.addSupersetExercise(first, path);
                      },
                    );
                  },
                  onRemoveFromSuperset: (WorkoutExercise target) async {
                    await _confirmRemoveFromSuperset(context, target);
                  },
                ),
              ),
              // Logging controls & sets list below dynamically match the
              // active card (Strength, Cardio, or Stretch).
              Expanded(
                child: switch (active) {
                  final StrengthExercise strengthExercise =>
                    StrengthExerciseScreen(exercise: strengthExercise),
                  final CardioExercise cardioExercise => CardioExerciseScreen(
                    exercise: cardioExercise,
                  ),
                  final StretchExercise stretchExercise =>
                    StretchExerciseScreen(exercise: stretchExercise),
                  WorkoutExercise() => throw UnimplementedError(),
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
