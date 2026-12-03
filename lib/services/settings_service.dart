import 'dart:async';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:gymply/models/bodymetrics_model.dart';
import 'package:gymply/models/settings_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/bodymetrics_service.dart';
import 'package:gymply/services/hive_service.dart';
import 'package:gymply/services/resttimer_service.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/bodymetrics_signal.dart';
import 'package:gymply/signals/exercisesgridmode_signal.dart';
import 'package:gymply/signals/favoriteexercises_signal.dart';
import 'package:gymply/signals/onboarding_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:signals/signals_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Central provider for user preferences, Supporter perks, and UI
/// configuration persisted in `settings.hive`.
class SettingsService with WidgetsBindingObserver {
  /// Returns the singleton [SettingsService] instance.
  factory SettingsService() => _instance;

  SettingsService._internal();
  static final SettingsService _instance = SettingsService._internal();
  final Logger _logger = Logger();

  // Reference to settings box from HiveService.
  late Box<Settings> _settingsBox;
  bool _isObserverAttached = false;
  EffectCleanup? _wakelockEffect;

  /// Loads persisted settings into reactive signals and starts keeping screen
  /// wakelock synced with app lifecycle transitions.
  void init() {
    _settingsBox = hiveService.settingsBox;
    loadSettings();

    // Register lifecycle observer only once (init() is called again after
    // local or cloud backup restores).
    if (!_isObserverAttached) {
      WidgetsBinding.instance.addObserver(this);
      _isObserverAttached = true;
    }

    // Dispose any previous wakelock listener before registering a new one.
    _wakelockEffect?.call();
    _wakelockEffect = effect(() {
      unawaited(WakelockPlus.toggle(enable: sWakelock.value));
    });

    _logger.i('SettingsService: Initialized');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Re-apply current wakelock state when app returns to foreground.
      unawaited(WakelockPlus.toggle(enable: sWakelock.value));
    }
  }

  // Load settings from Hive into signals.
  void loadSettings() {
    Settings? settings = _settingsBox.get('settings');

    // Make sure we have a default for new users.
    if (settings == null) {
      settings = Settings();
      unawaited(_settingsBox.put('settings', settings));
      _logger.i('SettingsService: Created default settings');
    }

    // Auto-complete onboarding for existing users upgrading to this version.
    if (!settings.onboardingCompleted && hiveService.workoutBox.isNotEmpty) {
      settings = settings.copyWith(onboardingCompleted: true);
      unawaited(_settingsBox.put('settings', settings));
      _logger.i('SettingsService: Auto-completed onboarding for existing user');
    }

    sDarkMode.value = settings.darkMode;
    RestTimer.sInitialRestTime.value = settings.initialRestTime;
    RestTimer.sElapsedRestTime.value = settings.initialRestTime;
    sFavoriteExercises.value = List<int>.from(settings.favoriteExercises);
    sWakelock.value = settings.isWakelock;
    sFlexScheme.value = settings.flexScheme;
    sFont.value = settings.activeFontFamily;
    sAge.value = settings.age;
    sHeight.value = settings.height;
    sWeight.value = settings.weight;
    sSex.value = settings.sex;
    sSomatotype.value = settings.somatotypeIndex;
    sOnboardingCompleted.value = settings.onboardingCompleted;
    sExercisesGridMode.value = settings.isExercisesGridMode;
    sUseLbs.value = settings.useLbs;
    sAutoStartRestTimer.value = settings.isAutoStartRestTimer;
    sLastShownWeeklySummaryKey.value = settings.lastShownWeeklySummaryKey;
    sExerciseNotes.value = Map<int, String>.from(settings.exerciseNotes);
    _logger.i('SettingsService: Settings loaded');
  }

  // Mark onboarding as completed.
  Future<void> completeOnboarding() async {
    try {
      sOnboardingCompleted.value = true;

      final Settings? settings = _settingsBox.get('settings');
      if (settings != null) {
        await _settingsBox.put(
          'settings',
          settings.copyWith(onboardingCompleted: true),
        );
      }

      _logger.i('SettingsService: Onboarding completed');
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to complete onboarding',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  // Toggle ThemeMode.
  Future<void> toggleThemeMode({required bool value}) async {
    try {
      sDarkMode.value = value;

      final Settings? settings = _settingsBox.get('settings');
      if (settings != null) {
        await _settingsBox.put('settings', settings.copyWith(darkMode: value));
      }

      _logger.i('SettingsService: DarkMode toggled to $value');
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to toggle DarkMode',
        error: e,
        stackTrace: stackTrace,
      );
      ToastService.showError(
        title: 'Settings Error',
        subtitle: 'Failed to update dark mode.',
      );
    }
  }

  // Toggle Wakelock.
  Future<void> toggleWakelock({required bool value}) async {
    try {
      sWakelock.value = value;
      // Note: Actual system toggle is handled by the effect in init().

      final Settings? settings = _settingsBox.get('settings');
      if (settings != null) {
        await _settingsBox.put(
          'settings',
          settings.copyWith(isWakelock: value),
        );
      }

      _logger.i('SettingsService: Wakelock toggled to $value');
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to toggle Wakelock',
        error: e,
        stackTrace: stackTrace,
      );
      ToastService.showError(
        title: 'Settings Error',
        subtitle: 'Failed to update wakelock.',
      );
    }
  }

  // Update Last Shown Weekly Summary Key.
  Future<void> updateLastShownWeeklySummaryKey(String key) async {
    try {
      sLastShownWeeklySummaryKey.value = key;

      final Settings? settings = _settingsBox.get('settings');
      if (settings != null) {
        await _settingsBox.put(
          'settings',
          settings.copyWith(lastShownWeeklySummaryKey: key),
        );
      }

      _logger.i('SettingsService: lastShownWeeklySummaryKey updated to $key');
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to update lastShownWeeklySummaryKey',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  // Update global Exercise Note (single source of truth).
  Future<void> updateExerciseNote(int exerciseId, String note) async {
    try {
      final Map<int, String> current = Map<int, String>.from(
        sExerciseNotes.value,
      );

      if (note.trim().isEmpty) {
        current.remove(exerciseId);
      } else {
        current[exerciseId] = note.trim();
      }

      sExerciseNotes.value = current;

      final Settings? settings = _settingsBox.get('settings');
      if (settings != null) {
        await _settingsBox.put(
          'settings',
          settings.copyWith(exerciseNotes: current),
        );
      }

      _logger.i('SettingsService: Exercise note updated for ID $exerciseId');
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to update exercise note for $exerciseId',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  // Toggle AutoStartRestTimer.
  Future<void> toggleAutoStartRestTimer({required bool value}) async {
    try {
      sAutoStartRestTimer.value = value;

      final Settings? settings = _settingsBox.get('settings');
      if (settings != null) {
        await _settingsBox.put(
          'settings',
          settings.copyWith(isAutoStartRestTimer: value),
        );
      }

      _logger.i('SettingsService: AutoStartRestTimer toggled to $value');
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to toggle AutoStartRestTimer',
        error: e,
        stackTrace: stackTrace,
      );
      ToastService.showError(
        title: 'Settings Error',
        subtitle: 'Failed to update rest timer setting.',
      );
    }
  }

  // Toggle ExerciseViewMode.
  Future<void> toggleExerciseViewMode() async {
    try {
      sExercisesGridMode.value = !sExercisesGridMode.value;

      final Settings? settings = _settingsBox.get('settings');
      if (settings != null) {
        await _settingsBox.put(
          'settings',
          settings.copyWith(isExercisesGridMode: sExercisesGridMode.value),
        );
      }

      _logger.i(
        'SettingsService: ExerciseGridMode toggled to '
        '${sExercisesGridMode.value}',
      );
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to toggle ExerciseGridMode',
        error: e,
        stackTrace: stackTrace,
      );
      ToastService.showError(
        title: 'Settings Error',
        subtitle: 'Failed to update settings.',
      );
    }
  }

  // Toggle favorite exercise by id.
  Future<void> toggleFavorite(int exerciseId) async {
    try {
      final List<int> currentFavorites = List<int>.from(
        sFavoriteExercises.value,
      );

      if (currentFavorites.contains(exerciseId)) {
        currentFavorites.remove(exerciseId);
        _logger.i('SettingsService: Removed $exerciseId from favorites');
      } else {
        currentFavorites.add(exerciseId);
        _logger.i('SettingsService: Added $exerciseId from favorites');
      }

      sFavoriteExercises.value = currentFavorites;

      final Settings? settings = _settingsBox.get('settings');
      if (settings != null) {
        await _settingsBox.put(
          'settings',
          settings.copyWith(favoriteExercises: currentFavorites),
        );
      }
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to toggle favorite',
        error: e,
        stackTrace: stackTrace,
      );
      ToastService.showError(
        title: 'Settings Error',
        subtitle: 'Failed to update favorites.',
      );
    }
  }

  // Update FlexScheme.
  Future<void> updateFlexScheme(FlexScheme scheme) async {
    try {
      sFlexScheme.value = scheme;

      final Settings? settings = _settingsBox.get('settings');
      if (settings != null) {
        await _settingsBox.put(
          'settings',
          settings.copyWith(flexScheme: scheme),
        );
      }

      _logger.i('SettingsService: FlexScheme updated to ${scheme.name}');
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to update FlexScheme',
        error: e,
        stackTrace: stackTrace,
      );
      ToastService.showError(
        title: 'Settings Error',
        subtitle: 'Failed to update theme color.',
      );
    }
  }

  // Update Font.
  Future<void> updateFont(String font) async {
    try {
      sFont.value = font;

      final Settings? settings = _settingsBox.get('settings');
      if (settings != null) {
        await _settingsBox.put(
          'settings',
          settings.copyWith(googleFontFamily: font, fontFamily: font),
        );
      }

      _logger.i('SettingsService: Font updated to $font');
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to update Font',
        error: e,
        stackTrace: stackTrace,
      );
      ToastService.showError(
        title: 'Settings Error',
        subtitle: 'Failed to update font.',
      );
    }
  }

  /// Persists the device's Supporter status when it actually changes.
  ///
  /// The no-op guard prevents redundant Hive writes during startup checks that
  /// would otherwise trigger unnecessary Cloud Sync debounces.
  Future<void> updateIsSupporter({required bool value}) async {
    try {
      final Settings? settings = _settingsBox.get('settings');
      if (settings == null || settings.isSupporter == value) return;
      await _settingsBox.put(
        'settings',
        settings.copyWith(isSupporter: value),
      );
      _logger.i('SettingsService: isSupporter updated to $value');
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to update isSupporter',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// Returns whether the cached local settings flag marks this device as a
  /// Supporter.
  bool get isSupporter => _settingsBox.get('settings')?.isSupporter ?? false;

  /// Resets Supporter-only theme and font selections back to free defaults if
  /// this device no longer holds Supporter status.
  void verifySupporterPerks() {
    if (!isSupporter) {
      // Check if current scheme is one of the free ones.
      final List<FlexScheme> freeSchemes = <FlexScheme>[
        FlexScheme.shark,
        FlexScheme.greyLaw,
        FlexScheme.sanJuanBlue,
      ];

      if (!freeSchemes.contains(sFlexScheme.value)) {
        unawaited(updateFlexScheme(FlexScheme.shark));
        _logger.i('SettingsService: Theme reset to default (non-supporter)');
      }

      // Check if current font is one of the free ones.
      final List<String> freeFonts = <String>['Teko', 'Kanit', 'Bebas Neue'];

      if (!freeFonts.contains(sFont.value)) {
        unawaited(updateFont('Teko'));
        _logger.i('SettingsService: Font reset to default (non-supporter)');
      }
    }
  }

  // Toggle Weight metric (LBS or KGS) and migrate database weights.
  Future<void> toggleUseLbs({required bool value}) async {
    try {
      final bool oldValue = sUseLbs.value;
      if (oldValue == value) return;

      // Update signal.
      sUseLbs.value = value;

      // Update Settings Box.
      final Settings? settings = _settingsBox.get('settings');
      if (settings != null) {
        await _settingsBox.put('settings', settings.copyWith(useLbs: value));
      }

      // Migrate database weight values.
      await _migrateWeightUnits(value);

      // Reload Settings and metrics to refresh signals.
      loadSettings();
      bodyMetricsService.loadBodyMetrics();

      _logger.i('SettingsService: useLbs toggled to $value and DB migrated');
    } on Object catch (e, stackTrace) {
      _logger.e(
        'SettingsService: Failed to toggle useLbs',
        error: e,
        stackTrace: stackTrace,
      );
      ToastService.showError(
        title: 'Settings Error',
        subtitle: 'Failed to update weight unit preference.',
      );
    }
  }

  // Database-wide migration helper for weight metrics.
  Future<void> _migrateWeightUnits(bool toLbs) async {
    final double factor = toLbs ? 2.20462 : (1.0 / 2.20462);

    double round(double value) => double.parse(value.toStringAsFixed(1));

    // 1. Migrate settings body weight.
    final Settings? settings = _settingsBox.get('settings');
    if (settings != null && settings.weight > 0) {
      await _settingsBox.put(
        'settings',
        settings.copyWith(weight: round(settings.weight * factor)),
      );
    }

    // 2. Migrate body metrics history box.
    final List<dynamic> metricKeys = hiveService.bodyMetricsBox.keys.toList();
    for (final dynamic key in metricKeys) {
      final BodyMetric? metric = hiveService.bodyMetricsBox.get(key);
      if (metric != null) {
        final BodyMetric updatedMetric = BodyMetric(
          date: metric.date,
          age: metric.age,
          height: metric.height,
          weight: round(metric.weight * factor),
          sex: metric.sex,
          somatotype: metric.somatotype,
          manualBmi: metric.manualBmi,
          manualBodyFat: metric.manualBodyFat,
        );
        await hiveService.bodyMetricsBox.put(key, updatedMetric);
      }
    }

    // Converts strength exercise weights in a workout exercise list, returning
    // the updated list or null if no strength exercises were present.
    List<WorkoutExercise>? migrateStrengthExercises(
      List<WorkoutExercise> exercises,
    ) {
      bool changed = false;
      final List<WorkoutExercise> updated = <WorkoutExercise>[];
      for (final WorkoutExercise ex in exercises) {
        if (ex is StrengthExercise) {
          changed = true;
          final double? newWeightInput = ex.weightInput != null
              ? round(ex.weightInput! * factor)
              : null;
          final List<StrengthSet> newSets = ex.sets
              .map(
                (StrengthSet s) => StrengthSet(
                  weight: round(s.weight * factor),
                  reps: s.reps,
                ),
              )
              .toList();
          updated.add(ex.copyWith(weightInput: newWeightInput, sets: newSets));
        } else {
          updated.add(ex);
        }
      }
      return changed ? updated : null;
    }

    // 3. Migrate workouts history box.
    final List<dynamic> workoutKeys = hiveService.workoutBox.keys.toList();
    for (final dynamic key in workoutKeys) {
      final Workout? workout = hiveService.workoutBox.get(key);
      if (workout == null) continue;
      final List<WorkoutExercise>? updatedExercises = migrateStrengthExercises(
        workout.exercises,
      );
      if (updatedExercises != null) {
        await hiveService.workoutBox.put(
          key,
          workout.copyWith(exercises: updatedExercises),
        );
      }
    }

    // 4. Migrate active workout session.
    final Workout active = sActiveWorkout.value;
    final List<WorkoutExercise>? updatedActiveExercises =
        migrateStrengthExercises(active.exercises);
    if (updatedActiveExercises != null) {
      sActiveWorkout.value = active.copyWith(exercises: updatedActiveExercises);
    }
  }
}

/// Global singleton instance of [SettingsService].
final SettingsService settingsService = SettingsService();
