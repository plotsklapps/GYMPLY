import 'package:gymply/services/haptic_service.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';

/// Shared `(-10) (-1) [VALUE] (+1) (+10)` numeric stepper row used by
/// `StrengthExerciseScreen` for both Weight and Reps inputs.
///
/// Automatically scales the center display text with [FittedBox] and trims FAB
/// size from 56dp to 44dp on ultra-narrow cover panes (`< 310dp`) so multi-
/// digit values never wrap or overflow.
class StepperControls extends StatelessWidget {
  /// Creates a [StepperControls] row.
  const StepperControls({
    required this.displayText,
    required this.isPlaceholder,
    required this.heroTagPrefix,
    required this.onDecrementLarge,
    required this.onDecrementSmall,
    required this.onIncrementSmall,
    required this.onIncrementLarge,
    super.key,
  });

  /// Formatted center label (e.g. `'100'`, `'WEIGHT'`, `'12'`, or `'REPS'`).
  final String displayText;

  /// When `true`, renders [displayText] in `displayMedium` (placeholder state)
  /// instead of `displayLarge` (active numeric value).
  final bool isPlaceholder;

  /// Prefix applied to each FAB's `heroTag` (e.g. `'Weight'` or `'Reps'`).
  final String heroTagPrefix;

  /// Triggered by the large decrement (`-10`) button.
  final VoidCallback onDecrementLarge;

  /// Triggered by the small decrement (`-1`) button.
  final VoidCallback onDecrementSmall;

  /// Triggered by the small increment (`+1`) button.
  final VoidCallback onIncrementSmall;

  /// Triggered by the large increment (`+10`) button.
  final VoidCallback onIncrementLarge;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextStyle? displayLargeStyle = theme.textTheme.displayLarge?.copyWith(
      fontWeight: FontWeight.bold,
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double fabSize = constraints.maxWidth < 310 ? 44 : 56;

        Widget buildStepFab({
          required String tagSuffix,
          required IconData icon,
          required VoidCallback onPressed,
        }) {
          return SizedBox(
            width: fabSize,
            height: fabSize,
            child: FloatingActionButton(
              heroTag: '$heroTagPrefix$tagSuffix',
              elevation: 0,
              onPressed: () {
                HapticService.heavy();
                onPressed();
              },
              child: Icon(icon),
            ),
          );
        }

        return Row(
          children: <Widget>[
            buildStepFab(
              tagSuffix: 'Decrement10',
              icon: IconUtils.chevronsDown,
              onPressed: onDecrementLarge,
            ),
            const SizedBox(width: 4),
            buildStepFab(
              tagSuffix: 'Decrement1',
              icon: IconUtils.chevronDown,
              onPressed: onDecrementSmall,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  displayText,
                  maxLines: 1,
                  style:
                      (isPlaceholder
                              ? theme.textTheme.displayMedium
                              : theme.textTheme.displayLarge)
                          ?.copyWith(
                            color: theme.colorScheme.secondary,
                            fontWeight: FontWeight.bold,
                          ),
                  // StrutStyle keeps row height identical between placeholder
                  // text and active numeric values.
                  strutStyle: StrutStyle.fromTextStyle(displayLargeStyle!),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            const SizedBox(width: 4),
            buildStepFab(
              tagSuffix: 'Increment1',
              icon: IconUtils.chevronUp,
              onPressed: onIncrementSmall,
            ),
            const SizedBox(width: 4),
            buildStepFab(
              tagSuffix: 'Increment10',
              icon: IconUtils.chevronsUp,
              onPressed: onIncrementLarge,
            ),
          ],
        );
      },
    );
  }
}
