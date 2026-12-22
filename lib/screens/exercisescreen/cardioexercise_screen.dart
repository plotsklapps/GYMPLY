import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/screens/exercisescreen/cardioset_card.dart';
import 'package:gymply/screens/exercisescreen/timedexercise_panel.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/signals/bodymetrics_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';

/// Timing mode for [CardioExerciseScreen].
enum CardioMode { stopwatch, interval }

/// Global [CardioMode] signal, defaulting to Stopwatch.
final Signal<CardioMode> sCardioMode = Signal<CardioMode>(
  CardioMode.stopwatch,
  options: const SignalOptions<CardioMode>(name: 'sCardioMode'),
);

/// Cardio exercise logging screen delegating shared Stopwatch/Interval UI to
/// [TimedExercisePanel].
class CardioExerciseScreen extends SignalWidget {
  /// Creates a [CardioExerciseScreen].
  const CardioExerciseScreen({required this.exercise, super.key});

  /// Active cardio exercise being logged.
  final CardioExercise exercise;

  @override
  Widget build(BuildContext context) {
    final CardioMode mode = sCardioMode.value;
    final double userWeight = sWeight.value;
    final double userWeightKg = sUseLbs.value
        ? userWeight / 2.20462
        : userWeight;

    return TimedExercisePanel(
      exercise: exercise,
      isStopwatchMode: mode == CardioMode.stopwatch,
      onModeChanged: (bool isStopwatch) {
        sCardioMode.value = isStopwatch
            ? CardioMode.stopwatch
            : CardioMode.interval;
      },
      heroTagPrefix: 'cardio',
      onLogSet:
          ({
            required int durationMs,
            required int restSec,
            required bool isStopwatchMode,
          }) {
            workoutService.addCardioSet(
              exercise,
              cardioDuration: Duration(milliseconds: durationMs),
              restDuration: Duration(seconds: restSec),
              totalDuration: Duration(
                milliseconds: durationMs + restSec * 1000,
              ),
              intensity: exercise.intensityInput ?? 1,
            );
          },
      setList: CardioSetCard(
        exercise: exercise,
        userWeight: userWeightKg,
        userAge: sAge.value,
        userSex: sSex.value,
      ),
    );
  }
}
