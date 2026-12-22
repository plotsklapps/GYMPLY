import 'package:gymply/modals/exercisehistory_modal.dart';
import 'package:gymply/modals/exercisenote_modal.dart';
import 'package:gymply/modals/exercisestats_modal.dart';
import 'package:gymply/modals/intervaltimer_sheet.dart';
import 'package:gymply/modals/stopwatchtimer_modal.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/haptic_service.dart';
import 'package:gymply/services/intervaltimer_service.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/notification_service.dart';
import 'package:gymply/services/resttimer_service.dart';
import 'package:gymply/services/stopwatchtimer_service.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

/// Shared Stopwatch / Interval logging panel used by both
/// `CardioExerciseScreen` and `StretchExerciseScreen`.
///
/// Hosts the top mode & utility toolbar, high-frequency timer readout,
/// adaptive Reset / Play-Pause / Add FAB row (scaling the large play FAB down
/// to 56dp on short passport cover screens), and the scrollable set list below.
class TimedExercisePanel extends SignalWidget {
  /// Creates a [TimedExercisePanel].
  const TimedExercisePanel({
    required this.exercise,
    required this.isStopwatchMode,
    required this.onModeChanged,
    required this.heroTagPrefix,
    required this.onLogSet,
    required this.setList,
    super.key,
  });

  /// Active Cardio or Stretch exercise being logged.
  final WorkoutExercise exercise;

  /// `true` for Stopwatch mode, `false` for Interval mode.
  final bool isStopwatchMode;

  /// Called when the user switches between Stopwatch (`true`) and Interval
  /// (`false`) modes.
  final ValueChanged<bool> onModeChanged;

  /// Prefix for Reset / Play / Add FAB `heroTag`s (e.g. `'cardio'` or
  /// `'stretch'`).
  final String heroTagPrefix;

  /// Domain-specific callback persisting the completed stopwatch or interval
  /// set (`durationMs`, `restSec`, `isStopwatchMode`).
  final void Function({
    required int durationMs,
    required int restSec,
    required bool isStopwatchMode,
  })
  onLogSet;

  /// Scrollable set list widget (`CardioSetCard` or `StretchSetCard`).
  final Widget setList;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isStopwatchRunning = StopwatchTimer.sStopwatchTimerRunning.value;
    final bool isIntervalRunning = IntervalTimer.sIntervalTimerRunning.value;
    final bool isRestRunning = RestTimer.sRestTimerRunning.value;

    final bool isTimerActive = isStopwatchMode
        ? isStopwatchRunning
        : (isIntervalRunning || isRestRunning);

    Future<void> onPlayPausePressed() async {
      Future<void> handlePermissions() async {
        if (context.mounted) {
          await notificationService.requestPermissionWithModal(context);
        }
      }

      if (isStopwatchMode) {
        if (isStopwatchRunning) {
          await StopwatchTimer().pauseTimer();
        } else {
          await handlePermissions();
          await StopwatchTimer().startTimer();
        }
      } else {
        if (isRestRunning) {
          await RestTimer().pauseTimer();
        } else if (isIntervalRunning) {
          await IntervalTimer().pauseTimer();
        } else {
          await handlePermissions();
          await IntervalTimer().startTimer();
        }
      }
    }

    Future<void> onAddSetPressed() async {
      HapticService.heavy();
      if (isStopwatchMode) {
        await StopwatchTimer().pauseTimer();
        final int elapsedMs = StopwatchTimer.sElapsedStopwatchTime.value;
        onLogSet(durationMs: elapsedMs, restSec: 0, isStopwatchMode: true);
        await StopwatchTimer().resetTimer();

        if (sAutoStartRestTimer.value) {
          await RestTimer().resetTimer();
          await RestTimer().startTimer();
        }
      } else {
        await IntervalTimer().pauseTimer();
        await RestTimer().pauseTimer();

        final int intervalMs = IntervalTimer.sInitialIntervalTime.value;
        final int restSec = RestTimer.sInitialRestTime.value;
        onLogSet(
          durationMs: intervalMs,
          restSec: restSec,
          isStopwatchMode: false,
        );

        await IntervalTimer().resetTimer();
        await RestTimer().resetTimer();
      }
    }

    return Scaffold(
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // On short passport cover screens (closed iPhone Duo / Fold 8),
          // replace the 96dp large play FAB with a 56dp FAB and trim extra
          // vertical padding so logged sets stay visible with zero overflow.
          final bool compactHeight = constraints.maxHeight < 300;
          final Widget playIcon = Icon(
            isTimerActive ? IconUtils.pause : IconUtils.play,
          );

          return Column(
            children: <Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, compactHeight ? 4 : 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _buildToolbar(context, theme),
                    SizedBox(height: compactHeight ? 2 : 8),

                    // High-frequency timer readout button.
                    TextButton(
                      style: compactHeight
                          ? TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            )
                          : null,
                      onPressed: () async {
                        await ModalService.showModal(
                          context: context,
                          child: isStopwatchMode
                              ? const StopwatchTimerModal()
                              : const IntervalTimerModal(),
                        );
                      },
                      child: _TimedExerciseTimerText(
                        isStopwatchMode: isStopwatchMode,
                      ),
                    ),

                    // Reset / Play-Pause / Add Set FAB row.
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        FloatingActionButton(
                          heroTag: '${heroTagPrefix}Reset',
                          elevation: 0,
                          onPressed: () async {
                            if (isStopwatchMode) {
                              await StopwatchTimer().resetTimer();
                            } else {
                              await IntervalTimer().resetTimer();
                              await RestTimer().resetTimer();
                            }
                          },
                          child: const Icon(IconUtils.close),
                        ),
                        const SizedBox(width: 4),
                        if (compactHeight)
                          FloatingActionButton(
                            heroTag: '${heroTagPrefix}Play',
                            elevation: 0,
                            onPressed: onPlayPausePressed,
                            child: playIcon,
                          )
                        else
                          FloatingActionButton.large(
                            heroTag: '${heroTagPrefix}Play',
                            elevation: 0,
                            onPressed: onPlayPausePressed,
                            child: playIcon,
                          ),
                        const SizedBox(width: 4),
                        FloatingActionButton(
                          heroTag: '${heroTagPrefix}Add',
                          elevation: 0,
                          onPressed: onAddSetPressed,
                          child: const Icon(IconUtils.add),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(),
              setList,
            ],
          );
        },
      ),
    );
  }

  Widget _buildToolbar(BuildContext context, ThemeData theme) {
    Widget buildModeChip({required String label, required bool selected}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: ChoiceChip(
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          labelPadding: const EdgeInsets.symmetric(horizontal: 4),
          avatar: selected
              ? Icon(IconUtils.check, color: theme.colorScheme.onSecondary)
              : null,
          label: Text(label),
          selected: selected,
          onSelected: (bool isNowSelected) {
            if (isNowSelected) onModeChanged(label == 'Stopwatch');
          },
        ),
      );
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () async {
              await ModalService.showModal(
                context: context,
                child: ExerciseHistoryModal(exercise: exercise),
              );
            },
            icon: Icon(IconUtils.history, color: theme.colorScheme.secondary),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              buildModeChip(label: 'Stopwatch', selected: isStopwatchMode),
              buildModeChip(label: 'Interval', selected: !isStopwatchMode),
            ],
          ),
          if (!isStopwatchMode)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text('Auto', style: theme.textTheme.labelLarge),
                  Transform.scale(
                    scale: 0.75,
                    child: Switch(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      value: IntervalTimer.sAutoIntervalOn.value,
                      onChanged: (bool value) {
                        IntervalTimer.sAutoIntervalOn.value = value;
                      },
                    ),
                  ),
                ],
              ),
            ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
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
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () async {
              await ModalService.showModal(
                context: context,
                child: ExerciseNoteModal(exercise: exercise),
              );
            },
            icon: Badge(
              isLabelVisible: exercise.notes.trim().isNotEmpty,
              backgroundColor: theme.colorScheme.secondary,
              child: Icon(IconUtils.notes, color: theme.colorScheme.secondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Isolated high-frequency timer readout so centisecond updates rebuild only
/// the text node instead of the entire [TimedExercisePanel].
class _TimedExerciseTimerText extends SignalWidget {
  const _TimedExerciseTimerText({required this.isStopwatchMode});

  final bool isStopwatchMode;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String timerText = isStopwatchMode
        ? StopwatchTimer.cFormattedStopwatchTime.value
        : IntervalTimer.cFormattedIntervalTime.value;

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        timerText,
        maxLines: 1,
        style: theme.textTheme.displayLarge?.copyWith(
          fontWeight: FontWeight.bold,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
