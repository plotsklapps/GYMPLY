import 'dart:async';

import 'package:flutter/services.dart';
import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/textformat_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:gymply/widgets/exerciseflip_card.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive top card header for `ExerciseScreen` supporting both standalone
/// exercises and 2-exercise supersets using one unified overlapping card deck:
///
/// - **Single exercise (`second == null`):** renders [first] at `7/8` width in
///   front, with a subtle, translucent empty card peeking out by `1/8` width
///   behind it on the right containing a centered `+` icon to optionally add a
///   superset partner.
/// - **Superset (`second != null`):** smoothly animates to an overlapping
///   `3/4` active / `1/4` peeking inactive card deck where tapping anywhere on
///   the peeking inactive card promotes it to the foreground.
class SupersetCardDeck extends StatelessWidget {
  /// Creates a [SupersetCardDeck].
  const SupersetCardDeck({
    required this.first,
    required this.activeIndex,
    required this.onSelectIndex,
    required this.onAddSuperset,
    required this.onRemoveFromSuperset,
    this.second,
    this.height = 200,
    super.key,
  });

  /// First (left-slot) exercise in the deck.
  final WorkoutExercise first;

  /// Optional second (right-slot) superset partner exercise.
  final WorkoutExercise? second;

  /// Index of the currently active exercise (`0` for [first], `1` for
  /// [second]).
  final int activeIndex;

  /// Called when the user taps the peeking inactive card to switch focus.
  final ValueChanged<int> onSelectIndex;

  /// Called when the user taps the `+` button to add a superset partner.
  final VoidCallback onAddSuperset;

  /// Called when the user chooses to remove the active exercise from the
  /// superset via the top-right overflow menu.
  final ValueChanged<WorkoutExercise> onRemoveFromSuperset;

  /// Fixed deck height shared across single and superset layouts.
  final double height;

  /// Key attached to the right-side `+` button for reliable widget testing.
  static const Key addSupersetButtonKey = ValueKey<String>('addSupersetButton');

  /// Key attached to the left (index 0) deck slot.
  static const Key firstCardSlotKey = ValueKey<String>('supersetSlot0');

  /// Key attached to the right (index 1) deck slot.
  static const Key secondCardSlotKey = ValueKey<String>('supersetSlot1');

  /// Key attached to the active card's top-right overflow menu button.
  static const Key moreMenuButtonKey = ValueKey<String>('exerciseCardMoreMenu');

  static const Duration _animDuration = Duration(milliseconds: 280);
  static const Curve _animCurve = Curves.easeOutCubic;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isSuperset = second != null;

    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double totalWidth = constraints.maxWidth;
          final double supersetCardWidth = totalWidth * 0.75;
          final double singleCardWidth = totalWidth * 0.875;
          final double singlePeekWidth = totalWidth - singleCardWidth;
          final bool firstIsActive = !isSuperset || activeIndex == 0;

          final Widget firstSlot = _buildDeckSlot(
            key: firstCardSlotKey,
            theme: theme,
            exercise: first,
            slotIndex: 0,
            isActive: firstIsActive,
            isSuperset: isSuperset,
            left: 0,
            cardWidth: isSuperset ? supersetCardWidth : singleCardWidth,
          );

          final Widget secondSlot = isSuperset
              ? _buildDeckSlot(
                  key: secondCardSlotKey,
                  theme: theme,
                  exercise: second!,
                  slotIndex: 1,
                  isActive: !firstIsActive,
                  isSuperset: true,
                  left: totalWidth - supersetCardWidth,
                  cardWidth: supersetCardWidth,
                )
              : _buildAddSupersetSlot(
                  theme: theme,
                  left: totalWidth - supersetCardWidth,
                  cardWidth: supersetCardWidth,
                  peekWidth: singlePeekWidth,
                );

          // Render the active card last in the Stack so it always paints on
          // top of the peeking card behind it.
          return Stack(
            clipBehavior: Clip.none,
            children: firstIsActive
                ? <Widget>[secondSlot, firstSlot]
                : <Widget>[firstSlot, secondSlot],
          );
        },
      ),
    );
  }

  /// Builds the subtle, translucent empty placeholder card peeking out by 1/8
  /// width behind a standalone exercise so adding a superset feels optional.
  Widget _buildAddSupersetSlot({
    required ThemeData theme,
    required double left,
    required double cardWidth,
    required double peekWidth,
  }) {
    return AnimatedPositioned(
      key: const ValueKey<String>('addSupersetSlot'),
      duration: _animDuration,
      curve: _animCurve,
      left: left,
      top: 10,
      bottom: 10,
      width: cardWidth,
      child: Opacity(
        opacity: 0.45,
        child: Tooltip(
          message: 'Add superset exercise',
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: peekWidth,
                height: double.infinity,
                child: InkWell(
                  key: addSupersetButtonKey,
                  onTap: () {
                    unawaited(HapticFeedback.selectionClick());
                    onAddSuperset();
                  },
                  child: Center(
                    child: Icon(
                      IconUtils.add,
                      size: 22,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Builds one animated exercise card slot inside the overlapping deck stack.
  Widget _buildDeckSlot({
    required Key key,
    required ThemeData theme,
    required WorkoutExercise exercise,
    required int slotIndex,
    required bool isActive,
    required bool isSuperset,
    required double left,
    required double cardWidth,
  }) {
    final Widget card = _buildFlipCard(
      theme: theme,
      exercise: exercise,
      slotIndex: slotIndex,
      isActive: isActive,
      isSuperset: isSuperset,
    );

    return AnimatedPositioned(
      key: key,
      duration: _animDuration,
      curve: _animCurve,
      left: left,
      top: isActive ? 0 : 10,
      bottom: isActive ? 0 : 10,
      width: cardWidth,
      child: AnimatedOpacity(
        duration: _animDuration,
        curve: _animCurve,
        opacity: isActive ? 1 : 0.65,
        child: isActive
            ? DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: theme.colorScheme.shadow.withAlpha(65),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: card,
              )
            // Inactive peeking card: absorb inner button taps so tapping
            // anywhere on the visible 1/4 strip switches focus immediately.
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  unawaited(HapticFeedback.selectionClick());
                  onSelectIndex(slotIndex);
                },
                child: AbsorbPointer(child: card),
              ),
      ),
    );
  }

  /// Builds the underlying [ExerciseFlipCard] with metadata derived from the
  /// concrete [WorkoutExercise] subtype and an optional top-right menu.
  Widget _buildFlipCard({
    required ThemeData theme,
    required WorkoutExercise exercise,
    required int slotIndex,
    required bool isActive,
    required bool isSuperset,
  }) {
    final String bodyPart;
    final String equipment;
    final String exerciseType;

    if (exercise is StrengthExercise) {
      bodyPart = exercise.muscleGroup.name.capitalizeFirst();
      equipment = exercise.equipment.name.capitalizeFirst();
      exerciseType = 'Strength';
    } else if (exercise is CardioExercise) {
      bodyPart = 'Cardio';
      equipment = exercise.equipment.name.capitalizeFirst();
      exerciseType = 'Cardio';
    } else {
      final List<String> segments = exercise.imagePath
          .split('/')
          .last
          .split('-');
      bodyPart = segments.length >= 2
          ? segments[1].trim().capitalizeFirst()
          : 'Mobility';
      equipment = 'Bodyweight';
      exerciseType = 'Stretch';
    }

    return ExerciseFlipCard(
      key: ValueKey<String>('flip_${slotIndex}_${exercise.id}'),
      exerciseId: exercise.id,
      imagePath: exercise.imagePath,
      bodyPart: bodyPart,
      equipment: equipment,
      exerciseType: exerciseType,
      height: double.infinity,
      topRightAction: isSuperset && isActive
          ? PopupMenuButton<void>(
              key: moreMenuButtonKey,
              tooltip: 'Superset options',
              padding: EdgeInsets.zero,
              icon: Icon(
                IconUtils.more,
                size: 20,
                color: theme.colorScheme.secondary,
              ),
              itemBuilder: (BuildContext context) {
                return <PopupMenuEntry<void>>[
                  PopupMenuItem<void>(
                    onTap: () => onRemoveFromSuperset(exercise),
                    child: const ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(IconUtils.trash),
                      title: Text('Delete exercise'),
                    ),
                  ),
                ];
              },
            )
          : null,
    );
  }
}
