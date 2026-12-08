import 'package:gymply/modals/deleteworkout_modal.dart';
import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/stretch_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/navigation_service.dart';
import 'package:gymply/services/textformat_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/selectedexercise_signal.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

class WorkoutScreen extends SignalStatefulWidget {
  const WorkoutScreen({super.key});

  @override
  State<WorkoutScreen> createState() {
    return _WorkoutScreenState();
  }
}

class _WorkoutScreenState extends State<WorkoutScreen> {
  bool _isMoveMode = false;

  /// Groups chronological workout exercises into single-exercise entries and
  /// paired superset blocks `[first, second]` so supersets always render and
  /// reorder together as one visual unit.
  List<List<WorkoutExercise>> _groupExercises(List<WorkoutExercise> exercises) {
    final List<List<WorkoutExercise>> blocks = <List<WorkoutExercise>>[];
    final Set<String> seenSupersetIds = <String>{};

    for (final WorkoutExercise exercise in exercises) {
      final String? supersetId = exercise.supersetId;
      if (supersetId != null && supersetId.isNotEmpty) {
        if (!seenSupersetIds.add(supersetId)) continue;
        final List<WorkoutExercise> pair = exercises
            .where((WorkoutExercise ex) => ex.supersetId == supersetId)
            .toList();
        blocks.add(pair);
      } else {
        blocks.add(<WorkoutExercise>[exercise]);
      }
    }

    return blocks;
  }

  void _openExercise(WorkoutExercise exercise) {
    sSelectedExercise.value = exercise;
    navigateToTab(AppTab.exercise);
  }

  Future<void> _confirmDeleteSuperset(
    BuildContext context,
    WorkoutExercise first,
    WorkoutExercise second,
  ) async {
    final String? supersetId = first.supersetId;
    if (supersetId == null || supersetId.isEmpty) return;

    final bool confirmed = await ModalService.showModal(
      context: context,
      child: DeleteWorkoutModal(
        title: 'DELETE SUPERSET',
        message:
            'Are you sure you want to delete this entire superset '
            '(${first.exerciseName} & ${second.exerciseName}) and all its '
            'logged sets? To delete only one exercise, open it and delete it '
            'from its card.',
      ),
    );
    if (!confirmed) return;

    workoutService.deleteSuperset(supersetId);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    // Watch Signals.
    final Workout workout = sActiveWorkout.value;

    if (workout.isEmpty) {
      return const Center(
        child: Text('No exercises added to your workout yet.'),
      );
    }

    // Group supersets into 2-exercise blocks, then reverse block order so the
    // newest entry appears at top while keeping exercise 1 above exercise 2
    // inside each superset.
    final List<List<WorkoutExercise>> displayBlocks = _groupExercises(
      workout.exercises,
    ).reversed.toList();

    return ReorderableListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: displayBlocks.length,
      // Use custom handle.
      buildDefaultDragHandles: false,
      onReorderItem: (int oldIndex, int newIndex) {
        final List<List<WorkoutExercise>> updatedDisplay =
            List<List<WorkoutExercise>>.from(displayBlocks);
        final List<WorkoutExercise> moved = updatedDisplay.removeAt(oldIndex);
        updatedDisplay.insert(newIndex, moved);

        final List<WorkoutExercise> reordered = updatedDisplay.reversed
            .expand((List<WorkoutExercise> block) => block)
            .toList();
        workoutService.reorderExercises(reordered);
      },
      onReorderEnd: (int index) {
        // Disable MoveMode when drag is done.
        setState(() {
          _isMoveMode = false;
        });
      },
      itemBuilder: (BuildContext context, int index) {
        final List<WorkoutExercise> block = displayBlocks[index];

        if (block.length >= 2) {
          final String supersetKey =
              block[0].supersetId ?? '${block[0].id}_${block[1].id}';
          return _buildWorkoutCard(
            key: ValueKey<String>('superset_$supersetKey'),
            context: context,
            theme: theme,
            exercises: block.sublist(0, 2),
            index: index,
            onDelete: () => _confirmDeleteSuperset(context, block[0], block[1]),
          );
        }

        final WorkoutExercise exercise = block.first;
        return _buildWorkoutCard(
          key: ValueKey<WorkoutExercise>(exercise),
          context: context,
          theme: theme,
          exercises: <WorkoutExercise>[exercise],
          index: index,
          onDelete: () => workoutService.deleteExercise(exercise),
        );
      },
    );
  }

  /// Renders either a standalone exercise or a paired 2-exercise superset
  /// using one shared [Card] layout so thumbnails, titles, and trailing
  /// menu/drag icons align identically across every card in the workout list.
  Widget _buildWorkoutCard({
    required Key key,
    required BuildContext context,
    required ThemeData theme,
    required List<WorkoutExercise> exercises,
    required int index,
    required VoidCallback onDelete,
  }) {
    final bool isSuperset = exercises.length >= 2;

    return Card(
      key: key,
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: <Widget>[
          Expanded(
            child: isSuperset
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _buildExerciseRow(theme: theme, exercise: exercises[0]),
                      const Divider(height: 1, indent: 16, endIndent: 8),
                      _buildExerciseRow(theme: theme, exercise: exercises[1]),
                    ],
                  )
                : _buildExerciseRow(theme: theme, exercise: exercises.first),
          ),
          // Link icon positioned in the whitespace between the exercise titles
          // and the trailing overflow menu so text stays crisp and readable.
          if (isSuperset)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(
                IconUtils.link,
                size: 20,
                color: theme.colorScheme.secondary,
              ),
            ),
          Padding(
            // PopupMenuButton already adds 12px internal inset around the 24px
            // icon, so 4px right padding keeps the icon a clean 16px from the
            // card edge (mirroring the 16px left padding) on every card.
            padding: const EdgeInsets.only(right: 4),
            child: _buildTrailingControl(
              context: context,
              theme: theme,
              index: index,
              onDelete: onDelete,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExerciseRow({
    required ThemeData theme,
    required WorkoutExercise exercise,
  }) {
    return InkWell(
      onTap: _isMoveMode ? null : () => _openExercise(exercise),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          children: <Widget>[
            Image.asset(
              exercise.imagePath,
              width: 120,
              height: 56,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    exercise.exerciseName,
                    style: theme.textTheme.titleLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _getSubtitle(exercise),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrailingControl({
    required BuildContext context,
    required ThemeData theme,
    required int index,
    required VoidCallback onDelete,
  }) {
    final Color trailingColor =
        ListTileTheme.of(context).iconColor ?? theme.colorScheme.secondary;

    if (_isMoveMode) {
      return ReorderableDragStartListener(
        index: index,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(IconUtils.grip, color: trailingColor),
        ),
      );
    }

    return PopupMenuButton<String>(
      icon: Icon(IconUtils.more, color: trailingColor),
      onSelected: (String value) {
        if (value == 'delete') {
          onDelete();
        } else if (value == 'move') {
          setState(() {
            _isMoveMode = true;
          });
        }
      },
      itemBuilder: (BuildContext context) {
        return <PopupMenuEntry<String>>[
          const PopupMenuItem<String>(
            value: 'move',
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text('Move'),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Center(child: Icon(IconUtils.grip)),
                ),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'delete',
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                const Text('Delete'),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Center(
                    child: Icon(
                      IconUtils.delete,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ];
      },
    );
  }

  String _getSubtitle(WorkoutExercise exercise) {
    if (exercise is StrengthExercise) {
      return '${exercise.muscleGroup.name.capitalizeFirst()} • '
          '${exercise.equipment.name.capitalizeFirst()}';
    } else if (exercise is CardioExercise) {
      return 'Cardio • ${exercise.equipment.name.capitalizeFirst()}';
    } else if (exercise is StretchExercise) {
      return 'Stretch';
    }
    return '';
  }
}
