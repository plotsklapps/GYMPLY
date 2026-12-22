import 'package:gymply/models/stretch_model.dart';
import 'package:gymply/screens/exercisescreen/stretchset_card.dart';
import 'package:gymply/screens/exercisescreen/timedexercise_panel.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/signals/bodymetrics_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

/// Timing mode for [StretchExerciseScreen].
enum StretchMode { stopwatch, interval }

/// Global [StretchMode] signal, defaulting to Stopwatch.
final Signal<StretchMode> sStretchMode = Signal<StretchMode>(
  StretchMode.stopwatch,
  options: const SignalOptions<StretchMode>(name: 'sStretchMode'),
);

/// Stretch exercise logging screen delegating shared Stopwatch/Interval UI to
/// [TimedExercisePanel].
class StretchExerciseScreen extends SignalWidget {
  /// Creates a [StretchExerciseScreen].
  const StretchExerciseScreen({required this.exercise, super.key});

  /// Active stretch exercise being logged.
  final StretchExercise exercise;

  @override
  Widget build(BuildContext context) {
    final StretchMode mode = sStretchMode.value;
    final double userWeight = sWeight.value;
    final double userWeightKg = sUseLbs.value
        ? userWeight / 2.20462
        : userWeight;

    return TimedExercisePanel(
      exercise: exercise,
      isStopwatchMode: mode == StretchMode.stopwatch,
      onModeChanged: (bool isStopwatch) {
        sStretchMode.value = isStopwatch
            ? StretchMode.stopwatch
            : StretchMode.interval;
      },
      heroTagPrefix: 'stretch',
      onLogSet:
          ({
            required int durationMs,
            required int restSec,
            required bool isStopwatchMode,
          }) {
            workoutService.addStretchSet(
              exercise,
              stretchDuration: Duration(milliseconds: durationMs),
              restDuration: Duration(seconds: restSec),
              totalDuration: Duration(
                milliseconds: durationMs + restSec * 1000,
              ),
              intensity: exercise.intensityInput ?? 1,
            );
          },
      setList: StretchSetCard(
        exercise: exercise,
        userWeight: userWeightKg,
        userAge: sAge.value,
        userSex: sSex.value,
      ),
    );
  }
}
