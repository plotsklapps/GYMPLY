import 'dart:math' as math;

import 'package:gymply/modals/menu_modal.dart';
import 'package:gymply/modals/saveworkout_modal.dart';
import 'package:gymply/modals/searchmodal/search_modal.dart';
import 'package:gymply/modals/startworkout_modal.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/display_service.dart';
import 'package:gymply/services/haptic_service.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/totaltimer_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';

/// Primary action bar for `HomeScreen` hosting the `GYMPLY.` brand mark and the
/// Menu, Save/Stop (with background Cloud Sync spinner), and Add Exercise FABs.
///
/// Renders either as:
/// - [Axis.horizontal]: classic [BottomAppBar] on standard phones, tablets, and
///   unfolded foldables.
/// - [Axis.vertical]: persistent right-hand sidebar on closed passport-style
///   foldable cover screens (iPhone Duo, Samsung Galaxy Z Fold 8), reserving
///   top clearance for corner camera cutouts, showing `GYMPLY.` rotated
///   vertically, and stacking Menu → Stop → Add at the bottom right.
class HomeActionBar extends StatelessWidget {
  /// Creates a [HomeActionBar].
  const HomeActionBar({
    required this.axis,
    required this.isSyncSpinnerVisible,
    this.mediaPadding = EdgeInsets.zero,
    this.resolveModalContext,
    super.key,
  });

  /// Orientation of the bar (`Axis.horizontal` bottom bar or `Axis.vertical`
  /// right rail).
  final Axis axis;

  /// Whether the Save/Stop FAB should show the subtle background Cloud Sync
  /// progress indicator.
  final bool isSyncSpinnerVisible;

  /// Safe-area insets used in [Axis.vertical] mode to match hardware sidebar
  /// width and clear top-right camera/Dynamic Island cutouts.
  final EdgeInsets mediaPadding;

  /// Optional resolver invoked right before opening a modal from any action
  /// FAB (used in passport cover mode to pop existing sheets and target the
  /// nested left-pane `Navigator`).
  final BuildContext Function(BuildContext fallbackContext)?
  resolveModalContext;

  // Minimum top clearance in the vertical rail when a top-right hardware
  // cutout (e.g. closed iPhone Duo camera / Dynamic Island) occupies it.
  static const double _rightRailCameraClearance = 88;

  /// Computes the horizontal width occupied by the vertical right rail so
  /// `HomeScreen` can size the adjacent nested-`Navigator` content pane to
  /// match pixel-for-pixel.
  static double sideRailWidth(ThemeData theme, EdgeInsets mediaPadding) {
    return math.max(theme.bottomAppBarTheme.height ?? 80, mediaPadding.right);
  }

  BuildContext _targetContext(BuildContext context) {
    return resolveModalContext?.call(context) ?? context;
  }

  Widget _buildBrandTitle(ThemeData theme) {
    return Text(
      'GYMPLY.',
      style: theme.textTheme.displaySmall?.copyWith(
        color: theme.colorScheme.secondary,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.2,
      ),
    );
  }

  Widget _buildMenuFab(BuildContext context) {
    return FloatingActionButton(
      heroTag: 'menuFAB',
      elevation: 0,
      onPressed: () async {
        // Give a little bzzz.
        HapticService.heavy();

        if (context.mounted) {
          await ModalService.showModal(
            context: _targetContext(context),
            child: const MenuModal(),
          );
        }
      },
      child: const Icon(IconUtils.chevronUp),
    );
  }

  Widget _buildSaveFab(BuildContext context, ThemeData theme) {
    return FloatingActionButton(
      heroTag: 'saveFAB',
      elevation: 0,
      onPressed: () async {
        // Give a bigger bzzz.
        HapticService.heavy();

        if (context.mounted) {
          await ModalService.showModal(
            context: _targetContext(context),
            child: const SaveWorkoutModal(),
          );
        }
      },
      // Swap the stop icon for a subtle 1-second circular spinner during
      // background Cloud Sync transfers without blocking tap interaction.
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: isSyncSpinnerVisible
            ? SizedBox(
                key: const ValueKey<String>('syncSpinner'),
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: theme.colorScheme.onPrimaryContainer,
                  backgroundColor: Colors.transparent,
                ),
              )
            : const Icon(IconUtils.stop, key: ValueKey<String>('stopIcon')),
      ),
    );
  }

  Widget _buildAddFab(BuildContext context) {
    return FloatingActionButton(
      heroTag: 'newFAB',
      elevation: 0,
      onPressed: () async {
        // Give a little bzzz.
        HapticService.heavy();

        if (context.mounted) {
          final BuildContext modalContext = _targetContext(context);
          final bool isTimerRunning = TotalTimer.sTotalTimerRunning.value;
          final Workout active = sActiveWorkout.value;
          final bool hasExercises = active.exercises.isNotEmpty;

          if (isTimerRunning || hasExercises || active.isRoutine) {
            // Live session or active workout in progress: search and add
            // exercises directly.
            await showModalBottomSheet<void>(
              context: modalContext,
              showDragHandle: true,
              isScrollControlled: true,
              constraints: const BoxConstraints(
                maxWidth: ModalService.maxModalWidth,
              ),
              builder: (BuildContext context) {
                return const SearchModal();
              },
            );
          } else {
            // Stopped session & empty state: open 2-choice entry modal.
            await ModalService.showModal(
              context: modalContext,
              child: const StartWorkoutModal(),
            );
          }
        }
      },
      child: const Icon(IconUtils.add),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    if (axis == Axis.horizontal) {
      return BottomAppBar(
        child: Row(
          children: <Widget>[
            _buildMenuFab(context),
            const Spacer(),
            _buildBrandTitle(theme),
            const Spacer(),
            _buildSaveFab(context, theme),
            const SizedBox(width: 16),
            _buildAddFab(context),
          ],
        ),
      );
    }

    final double railWidth = sideRailWidth(theme, mediaPadding);
    final double topClearance =
        mediaPadding.right >= DisplayService.rightRailInsetThreshold
        ? math.max(mediaPadding.top, _rightRailCameraClearance)
        : mediaPadding.top + 16;

    return Material(
      color:
          theme.bottomAppBarTheme.color ?? theme.colorScheme.surfaceContainer,
      surfaceTintColor: theme.bottomAppBarTheme.surfaceTintColor,
      elevation: theme.bottomAppBarTheme.elevation ?? 3,
      child: SizedBox(
        width: railWidth,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            0,
            topClearance,
            0,
            mediaPadding.bottom + 16,
          ),
          child: Column(
            children: <Widget>[
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: _buildBrandTitle(theme),
                      ),
                    ),
                  ),
                ),
              ),
              _buildMenuFab(context),
              const SizedBox(height: 12),
              _buildSaveFab(context, theme),
              const SizedBox(height: 12),
              _buildAddFab(context),
            ],
          ),
        ),
      ),
    );
  }
}
