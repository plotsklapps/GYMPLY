import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:gymply/models/exercise_anatomy_model.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';

/// Reusable 3D-flippable exercise [Card] showing the exercise illustration on
/// the front and an offline anatomical breakdown (body part, equipment,
/// exercise type, target muscle, and 0–3 synergist muscles) on the back.
///
/// Maintains a fixed [height] across both faces so parent modals and screens
/// never jump during the horizontal flip animation. Only tapping the
/// bottom-right flip button triggers the animation, leaving [topRightAction]
/// free for future controls (such as a "more options" menu).
class ExerciseFlipCard extends StatefulWidget {
  /// Creates an [ExerciseFlipCard] for the given exercise metadata.
  const ExerciseFlipCard({
    required this.exerciseId,
    required this.imagePath,
    required this.bodyPart,
    required this.equipment,
    required this.exerciseType,
    this.height = 270,
    this.topRightAction,
    super.key,
  });

  /// Numeric exercise identifier used for O(1) lookup in
  /// `kExerciseAnatomyMap`.
  final int exerciseId;

  /// Bundled WebP asset path of the exercise demonstration image.
  final String imagePath;

  /// Display name of the primary body part (e.g. `Chest`, `Legs`, `Back`).
  final String bodyPart;

  /// Display name of the equipment used (e.g. `Barbell`, `Dumbbell`).
  final String equipment;

  /// Exercise category label (`Strength`, `Cardio`, or `Stretch`).
  final String exerciseType;

  /// Fixed height applied to both card faces so the container never jumps
  /// vertically while flipping.
  final double height;

  /// Optional widget positioned in the top-right corner of the card (reserved
  /// for future actions such as a context menu in `ExerciseScreen`).
  final Widget? topRightAction;

  /// Key attached to the bottom-right flip button for reliable widget testing.
  static const Key flipButtonKey = ValueKey<String>('exerciseFlipButton');

  @override
  State<ExerciseFlipCard> createState() => _ExerciseFlipCardState();
}

class _ExerciseFlipCardState extends State<ExerciseFlipCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _flipAnimation;
  bool _isFlipped = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _flipAnimation = Tween<double>(begin: 0, end: math.pi).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic),
    );
  }

  @override
  void didUpdateWidget(covariant ExerciseFlipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset to the front face if the parent swaps to a different exercise.
    if (oldWidget.exerciseId != widget.exerciseId && _isFlipped) {
      _isFlipped = false;
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleFlip() {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _isFlipped = !_isFlipped;
    });
    if (_isFlipped) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ExerciseAnatomy anatomy = getExerciseAnatomy(
      widget.exerciseId,
      fallbackMuscle: widget.bodyPart,
    );

    return SizedBox(
      width: double.infinity,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _flipAnimation,
        builder: (BuildContext context, Widget? child) {
          final double angle = _flipAnimation.value;
          final bool showBack = angle > math.pi / 2;

          // Apply 3D perspective around the vertical Y axis.
          final Matrix4 transform = Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(angle);

          return Transform(
            alignment: Alignment.center,
            transform: transform,
            child: showBack
                ? Transform(
                    alignment: Alignment.center,
                    // Counter-rotate back content by 180 degrees so labels and
                    // anatomical figures are never mirrored.
                    transform: Matrix4.rotationY(math.pi),
                    child: _buildCardShell(
                      theme: theme,
                      content: _buildBackContent(theme, anatomy),
                      isBack: true,
                    ),
                  )
                : _buildCardShell(
                    theme: theme,
                    content: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Center(
                        child: Image.asset(
                          widget.imagePath,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    isBack: false,
                  ),
          );
        },
      ),
    );
  }

  /// Wraps either face in a theme-native [Card] with the reserved top-right
  /// action slot and the bottom-right flip button.
  Widget _buildCardShell({
    required ThemeData theme,
    required Widget content,
    required bool isBack,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          content,
          if (!isBack && widget.topRightAction != null)
            Positioned(top: 4, right: 4, child: widget.topRightAction!),
          Positioned(
            right: 4,
            bottom: 4,
            child: IconButton(
              key: ExerciseFlipCard.flipButtonKey,
              tooltip: isBack ? 'Show exercise' : 'Show muscle details',
              visualDensity: VisualDensity.compact,
              onPressed: _toggleFlip,
              icon: Icon(
                IconUtils.flip,
                size: 20,
                color: theme.colorScheme.secondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the back face: compact metadata strip on top, followed by a single
  /// non-scrolling row with the primary Target muscle on the left and 0–3
  /// Synergist muscles on the right.
  Widget _buildBackContent(ThemeData theme, ExerciseAnatomy anatomy) {
    final List<DetailedMuscle> synergists = anatomy.synergists;
    final TextStyle? headerStyle = theme.textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.bold,
      letterSpacing: 0.8,
    );

    return Padding(
      // Reserve bottom clearance so the bottom-right flip button never
      // overlaps the last synergist muscle label (especially on 3/4 superset
      // cards).
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 26),
      child: Column(
        children: <Widget>[
          // Compact metadata header: Body part · Equipment · Exercise type.
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Flexible(
                child: Text(
                  '${widget.bodyPart}  •  ${widget.equipment}  •  '
                  '${widget.exerciseType}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.secondary,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          const Divider(height: 14),
          // Primary anatomy section: Target (left) | Synergists (right).
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Left column: Primary Target muscle.
                Expanded(
                  flex: synergists.isEmpty ? 3 : 2,
                  child: Column(
                    children: <Widget>[
                      Text(
                        'TARGET',
                        style: headerStyle?.copyWith(
                          color: theme.colorScheme.secondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: Image.asset(
                          anatomy.target.assetPath,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        anatomy.target.label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 16),
                // Right section: 0 to 3 Synergist muscles.
                Expanded(
                  flex: 3,
                  child: Column(
                    children: <Widget>[
                      Text(
                        'SYNERGISTS',
                        style: headerStyle?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: synergists.isEmpty
                            ? Center(
                                child: Text(
                                  'Isolation focus\nNo primary synergists',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              )
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: synergists.map((
                                  DetailedMuscle muscle,
                                ) {
                                  return Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 2,
                                      ),
                                      child: Column(
                                        children: <Widget>[
                                          Expanded(
                                            child: Image.asset(
                                              muscle.assetPath,
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            muscle.label,
                                            style: theme.textTheme.labelSmall,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
