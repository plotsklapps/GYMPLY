import 'dart:async';

import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/models/exercise_model.dart';
import 'package:gymply/models/personalrecord_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/stretch_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/cloudsync_service.dart';
import 'package:gymply/services/connectivity_service.dart';
import 'package:gymply/services/hive_service.dart';
import 'package:gymply/services/settings_service.dart';
import 'package:gymply/services/timeformat_service.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:gymply/services/totaltimer_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/selectedexercise_signal.dart';
import 'package:gymply/signals/workouthistory_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:intl/intl.dart';
import 'package:logger/logger.dart';
import 'package:signals/signals_flutter.dart';
import 'package:uuid/uuid.dart';

/// Central provider managing state and persistence for active and historical
/// [Workout] sessions.
class WorkoutService {
  /// Returns the singleton [WorkoutService] instance.
  factory WorkoutService() => _instance;

  WorkoutService._internal();
  static final WorkoutService _instance = WorkoutService._internal();

  final Logger _logger = Logger();

  // Hive box reference and lifecycle state.
  late Box<Workout> _workoutBox;
  bool _isInitialized = false;
  EffectCleanup? _autoSaveEffect;
  Timer? _autoSaveDebounceTimer;

  // Coalesce rapid consecutive mutations (e.g. tapping weight/rep +/- FABs)
  // into a single local Hive write and sWorkoutHistory refresh.
  static const Duration _autoSaveDebounce = Duration(milliseconds: 350);

  /// Cancels any pending debounced live-workout auto-save (used during
  /// explicit save/delete/re-init so stale writes never race or overwrite).
  void _cancelPendingAutoSave() {
    _autoSaveDebounceTimer?.cancel();
    _autoSaveDebounceTimer = null;
  }

  Future<void> _persistLiveWorkout(Workout workout) async {
    if (!_workoutBox.isOpen) return;

    // Store to Hive history.
    await _workoutBox.put(workout.dateKey, workout);

    // Box may close during shutdown/restore while the write was in flight.
    if (!_workoutBox.isOpen) return;

    // Update history Signal so Statistics reflects changes.
    sWorkoutHistory.value = _workoutBox.values.toList();

    // Log success.
    _logger.i(
      'WorkoutService: Auto-saved live workout for ${workout.dateKey}',
    );
  }

  /// Loads workout history from Hive, initializes today's active workout, and
  /// registers the reactive auto-save listener for live sessions.
  Future<void> init() async {
    // Log status.
    _logger.i('WorkoutService: Initializing Hive box and loading state');

    // Retrieve Hive box from HiveService.
    _workoutBox = hiveService.workoutBox;
    _isInitialized = true;

    // Load all workouts into Signals.
    sWorkoutHistory.value = _workoutBox.values.toList();

    // Log workout history list length.
    _logger.i(
      'WorkoutService: Loaded '
      '${sWorkoutHistory.value.length} workouts from history',
    );

    // Seed global exercise notes from history for existing Play Store users
    for (final Workout w in sWorkoutHistory.value) {
      for (final WorkoutExercise ex in w.exercises) {
        if (ex.notes.trim().isNotEmpty &&
            !sExerciseNotes.value.containsKey(ex.id)) {
          unawaited(settingsService.updateExerciseNote(ex.id, ex.notes));
        }
      }
    }

    // Load today's workout or start a fresh empty session for today.
    _loadActiveWorkoutForToday();

    // Dispose any previous auto-save listener before registering a new one
    // (init() is called again after local or cloud backup restores).
    _cancelPendingAutoSave();
    _autoSaveEffect?.call();

    // Auto-save active live workout whenever it changes (debounced so rapid
    // weight/rep taps coalesce into one local Hive write & history broadcast).
    _autoSaveEffect = effect(() {
      final Workout workout = sActiveWorkout.value;

      // Only auto-save to history (_workoutBox) if it is a REAL live
      // workout session (NOT a routine template).
      if (workout.isRoutine ||
          (workout.exercises.isEmpty && workout.totalDuration <= 0)) {
        _cancelPendingAutoSave();
        return;
      }

      _cancelPendingAutoSave();
      _autoSaveDebounceTimer = Timer(_autoSaveDebounce, () {
        _autoSaveDebounceTimer = null;
        unawaited(_persistLiveWorkout(workout));
      });
    });
  }

  /// Ensures the active workout belongs to today's calendar date when the app
  /// resumes after staying alive in the background across midnight.
  void syncActiveWorkoutForToday() {
    if (!_isInitialized || !_workoutBox.isOpen) return;

    final Workout current = sActiveWorkout.value;

    // Never interrupt a routine editing session or an actively running
    // late-night workout crossing midnight.
    if (current.isRoutine || TotalTimer.sTotalTimerRunning.value) {
      return;
    }

    final String todayKey = DateFormat('yyyyMMdd').format(DateTime.now());
    if (current.dateKey == todayKey) return;

    _logger.i(
      'WorkoutService: Day changed (${current.dateKey} -> $todayKey), '
      'loading active workout for today.',
    );
    _loadActiveWorkoutForToday();
    sWorkoutHistory.value = _workoutBox.values.toList();
  }

  /// Loads today's saved workout from Hive, or creates a clean empty session
  /// for today and clears any stale exercise selection from an earlier day.
  void _loadActiveWorkoutForToday() {
    final DateTime now = DateTime.now();
    final String todayKey = DateFormat('yyyyMMdd').format(now);
    final Workout? todayWorkout = _workoutBox.get(todayKey);

    if (todayWorkout != null) {
      // Set today's workout to the active workout.
      sActiveWorkout.value = todayWorkout;

      // Set the total timer to the workout's total duration.
      TotalTimer().syncTotalTime(todayWorkout.totalDuration);

      // Clear selected exercise if it is no longer part of today's workout.
      final WorkoutExercise? selected = sSelectedExercise.value;
      if (selected != null &&
          !todayWorkout.exercises.any(
            (WorkoutExercise e) => e.id == selected.id,
          )) {
        sSelectedExercise.value = null;
      }

      // Log workout for today.
      _logger.i(
        'WorkoutService: '
        'Resuming current session ($todayKey) with '
        '${todayWorkout.exercises.length} exercises',
      );
    } else {
      // Log no workout found.
      _logger.i(
        'WorkoutService: '
        'No workout found for current date ($todayKey).',
      );
      // Reset Signal to a fresh workout.
      sActiveWorkout.value = Workout(
        id: const Uuid().v4(),
        title: now.defaultWorkoutTitle,
        dateTime: now,
        totalDuration: 0,
      );

      // Clear any stale selected exercise from a previous day or restore.
      sSelectedExercise.value = null;

      // Set TotalTimer to 0.
      TotalTimer().syncTotalTime(0);
    }
  }

  /// Finalizes and persists the active workout with optional [title], [notes],
  /// and [imagePaths], pauses the total timer, and triggers an immediate
  /// Cloud Sync upload for active Supporters.
  Future<void> finishWorkout({
    String? title,
    String? notes,
    List<String>? imagePaths,
  }) async {
    try {
      // Create Workout Object.
      final Workout finalWorkout = sActiveWorkout.value.copyWith(
        title: title,
        totalDuration: TotalTimer.sElapsedTotalTime.value,
        notes: notes,
        imagePaths: imagePaths,
      );

      // Update the active workout signal so state is preserved, then cancel
      // the debounced auto-save because we persist the final state immediately.
      sActiveWorkout.value = finalWorkout;
      _cancelPendingAutoSave();

      // Explicitly save FINAL state to Hive.
      await _workoutBox.put(finalWorkout.dateKey, finalWorkout);

      // Update history Signal so UI reflects FINAL duration/state.
      sWorkoutHistory.value = _workoutBox.values.toList();

      // Pause timer.
      await TotalTimer().pauseTimer();

      // Log success.
      _logger.i(
        'WorkoutService: Workout saved ${sWorkoutHistory.value.length}',
      );

      // Show a single clear confirmation toast: combined with Cloud Sync for
      // Supporters with active sync, or simple local save otherwise.
      if (cloudSyncService.isCloudSyncActive) {
        final String provider = cloudSyncService.providerName;
        if (sIsOnline.value) {
          ToastService.showSuccess(
            title: 'Workout saved & synced',
            subtitle: 'Saved to your device and syncing to $provider.',
          );
        } else {
          ToastService.showSuccess(
            title: 'Workout saved',
            subtitle:
                'Saved to your device. Will sync to $provider when online.',
          );
        }
      } else {
        ToastService.showSuccess(
          title: 'Workout saved',
          subtitle: 'Your workout has been securely stored to your device.',
        );
      }

      // Immediately sync in background for Supporters without firing a
      // second offline/sync toast.
      unawaited(
        cloudSyncService.markLocalDataUpdated(
          syncImmediately: true,
          notifyIfOffline: false,
        ),
      );
    } on Object catch (e, stackTrace) {
      _logger.e(
        'WorkoutService: Failed to finish workout',
        error: e,
        stackTrace: stackTrace,
      );
      ToastService.showError(
        title: 'Workout Error',
        subtitle: 'Failed to save workout.',
      );
    }
  }

  /// Permanently deletes the workout identified by [dateKey] from Hive and
  /// resets the active workout screen if that session was currently loaded.
  Future<void> deleteWorkout(String dateKey) async {
    try {
      // Cancel any queued auto-save so it cannot resurrect the deleted entry.
      _cancelPendingAutoSave();

      // Remove from Hive.
      await _workoutBox.delete(dateKey);

      // Update history Signal.
      sWorkoutHistory.value = _workoutBox.values.toList();

      // If it was in active workout, reset it.
      if (sActiveWorkout.value.dateKey == dateKey) {
        sActiveWorkout.value = Workout(
          id: const Uuid().v4(),
          title: DateTime.now().defaultWorkoutTitle,
          dateTime: DateTime.now(),
          totalDuration: 0,
        );
        sSelectedExercise.value = null;
        // Reset total timer.
        TotalTimer().syncTotalTime(0);
      }

      // Log success.
      _logger.i('WorkoutService: Workout $dateKey deleted.');

      // Show toast to user.
      ToastService.showSuccess(
        title: 'Workout deleted',
        subtitle: 'The workout has been removed from your history.',
      );
    } on Object catch (e, stackTrace) {
      _logger.e(
        'WorkoutService: Failed to delete workout',
        error: e,
        stackTrace: stackTrace,
      );
      ToastService.showError(
        title: 'Workout Error',
        subtitle: 'Failed to delete workout.',
      );
    }
  }

  /// Builds a typed [WorkoutExercise] from an asset [ExercisePath], applying
  /// any global exercise note and optional [supersetId].
  WorkoutExercise _buildExerciseFromPath(
    ExercisePath path, {
    String? supersetId,
  }) {
    final bool isCardio = path.muscleSegment == 'Cardio';
    final bool isStretch = path.equipmentSegment == 'Stretch';
    final int exerciseId = int.parse(path.id);
    final String initialNote = sExerciseNotes.value[exerciseId] ?? '';

    if (isCardio) {
      return CardioExercise(
        id: exerciseId,
        exerciseName: path.exerciseName,
        imagePath: path.fullPath,
        equipment: Equipment.values.byName(path.equipmentSegment.toLowerCase()),
        sets: <CardioSet>[],
        notes: initialNote,
        supersetId: supersetId,
      );
    }
    if (isStretch) {
      return StretchExercise(
        id: exerciseId,
        exerciseName: path.exerciseName,
        imagePath: path.fullPath,
        sets: <StretchSet>[],
        notes: initialNote,
        supersetId: supersetId,
      );
    }
    return StrengthExercise(
      id: exerciseId,
      exerciseName: path.exerciseName,
      imagePath: path.fullPath,
      muscleGroup: MuscleGroup.values.byName(path.muscleSegment.toLowerCase()),
      equipment: Equipment.values.byName(path.equipmentSegment.toLowerCase()),
      sets: <StrengthSet>[],
      notes: initialNote,
      supersetId: supersetId,
    );
  }

  /// Adds a new exercise to [sActiveWorkout].
  void addExercise(ExercisePath path) {
    final List<WorkoutExercise> currentExercises = List<WorkoutExercise>.from(
      sActiveWorkout.value.exercises,
    );
    final WorkoutExercise newExercise = _buildExerciseFromPath(path);
    _logger.i('WorkoutService: Adding exercise: ${path.exerciseName}');

    currentExercises.add(newExercise);
    sActiveWorkout.value = sActiveWorkout.value.copyWith(
      exercises: currentExercises,
      totalDuration: TotalTimer.sElapsedTotalTime.value,
    );
  }

  /// Pairs [primary] with a newly added [partnerPath] as a persistent 2-card
  /// superset in [sActiveWorkout].
  ///
  /// Keeps [primary] active as [sSelectedExercise] (left 3/4 card) and places
  /// the partner immediately after it in the workout (right 1/4 peeking card).
  void addSupersetExercise(WorkoutExercise primary, ExercisePath partnerPath) {
    final List<WorkoutExercise> exercises = List<WorkoutExercise>.from(
      sActiveWorkout.value.exercises,
    );
    int primaryIndex = exercises.indexOf(primary);
    if (primaryIndex == -1) {
      primaryIndex = exercises.indexWhere(
        (WorkoutExercise ex) => ex.id == primary.id,
      );
    }
    if (primaryIndex == -1) return;

    // Guard against double-tap or pairing a 3rd exercise into an existing
    // 2-exercise superset.
    final String? existingSupersetId = exercises[primaryIndex].supersetId;
    if (existingSupersetId != null && existingSupersetId.isNotEmpty) {
      final int existingCount = exercises
          .where((WorkoutExercise ex) => ex.supersetId == existingSupersetId)
          .length;
      if (existingCount >= 2) return;
    }

    final String supersetId = const Uuid().v4();
    final WorkoutExercise linkedPrimary = exercises[primaryIndex].copyWith(
      supersetId: supersetId,
    );
    final WorkoutExercise partner = _buildExerciseFromPath(
      partnerPath,
      supersetId: supersetId,
    );

    exercises[primaryIndex] = linkedPrimary;
    exercises.insert(primaryIndex + 1, partner);

    sActiveWorkout.value = sActiveWorkout.value.copyWith(
      exercises: exercises,
      totalDuration: TotalTimer.sElapsedTotalTime.value,
    );
    // Keep the original exercise active in front on the left.
    sSelectedExercise.value = linkedPrimary;
    _logger.i(
      'WorkoutService: Linked superset (${linkedPrimary.exerciseName} + '
      '${partner.exerciseName})',
    );
  }

  /// Deletes [exercise] from the active workout.
  ///
  /// If [exercise] was part of a superset, its remaining partner is cleanly
  /// unlinked and selected if [exercise] was currently active.
  void deleteExercise(WorkoutExercise exercise) {
    final List<WorkoutExercise> currentExercises = List<WorkoutExercise>.from(
      sActiveWorkout.value.exercises,
    );
    int removeIndex = currentExercises.indexOf(exercise);
    if (removeIndex == -1) {
      removeIndex = currentExercises.indexWhere(
        (WorkoutExercise ex) => ex.id == exercise.id,
      );
    }
    if (removeIndex == -1) return;

    final WorkoutExercise removed = currentExercises.removeAt(removeIndex);
    final String? oldSupersetId = removed.supersetId;
    WorkoutExercise? survivingPartner;

    // Cleanly unlink the surviving partner if this exercise was in a superset.
    if (oldSupersetId != null && oldSupersetId.isNotEmpty) {
      for (int i = 0; i < currentExercises.length; i++) {
        if (currentExercises[i].supersetId == oldSupersetId) {
          currentExercises[i] = currentExercises[i].copyWith(
            clearSupersetId: true,
          );
          survivingPartner = currentExercises[i];
        }
      }
    }

    sActiveWorkout.value = sActiveWorkout.value.copyWith(
      exercises: currentExercises,
      totalDuration: TotalTimer.sElapsedTotalTime.value,
    );

    if (sSelectedExercise.value == removed ||
        sSelectedExercise.value?.id == removed.id) {
      sSelectedExercise.value = survivingPartner;
    }

    _logger.i('WorkoutService: Deleted exercise: ${removed.exerciseName}');
  }

  /// Deletes every exercise belonging to [supersetId] (including all logged
  /// sets) from the active workout.
  void deleteSuperset(String supersetId) {
    if (supersetId.isEmpty) return;

    final List<WorkoutExercise> remaining = sActiveWorkout.value.exercises
        .where((WorkoutExercise ex) => ex.supersetId != supersetId)
        .toList();

    sActiveWorkout.value = sActiveWorkout.value.copyWith(
      exercises: remaining,
      totalDuration: TotalTimer.sElapsedTotalTime.value,
    );

    if (sSelectedExercise.value?.supersetId == supersetId) {
      sSelectedExercise.value = null;
    }

    _logger.i('WorkoutService: Deleted superset $supersetId');
  }

  /// Replaces the exercise ordering in [sActiveWorkout] with [reordered],
  /// keeping paired superset exercises moving together as one unit.
  void reorderExercises(List<WorkoutExercise> reordered) {
    sActiveWorkout.value = sActiveWorkout.value.copyWith(
      exercises: reordered,
      totalDuration: TotalTimer.sElapsedTotalTime.value,
    );
    _logger.i('WorkoutService: Reordered ${reordered.length} exercises');
  }

  // Reorder exercise within active workout.
  void moveExercise(int oldIndex, int newIndex) {
    int adjustedNewIndex = newIndex;
    final List<WorkoutExercise> currentExercises = List<WorkoutExercise>.from(
      sActiveWorkout.value.exercises,
    );

    if (adjustedNewIndex > oldIndex) {
      adjustedNewIndex -= 1;
    }

    final WorkoutExercise item = currentExercises.removeAt(oldIndex);
    currentExercises.insert(adjustedNewIndex, item);

    // Update sActiveWorkout Signal.
    sActiveWorkout.value = sActiveWorkout.value.copyWith(
      exercises: currentExercises,
      totalDuration: TotalTimer.sElapsedTotalTime.value,
    );

    // Log success.
    _logger.i(
      'WorkoutService: Moved exercise from $oldIndex to $adjustedNewIndex',
    );
  }

  // Update input state for StrengthExercise.
  void updateStrengthInput(
    StrengthExercise exercise, {
    double? weight,
    int? reps,
  }) {
    // Create StrengthExercise Object.
    final StrengthExercise updatedExercise = exercise.copyWith(
      weightInput: weight,
      repsInput: reps,
    );

    // Helper method to replace Object inside active workout.
    _replaceExercise(exercise, updatedExercise);

    // Log input.
    _logger.i(
      'WorkoutService: Strength Input Updated -> '
      'Weight: ${updatedExercise.weightInput}, '
      'Sreps: ${updatedExercise.repsInput}',
    );
  }

  // Update input state for CardioExercise.
  void updateCardioInput(
    CardioExercise exercise, {
    Duration? cardioDuration,
    Duration? restDuration,
    double? distance,
    int? calories,
    int? intensity,
    int? reps,
  }) {
    // Create CardioExercise Object.
    final CardioExercise updatedExercise = exercise.copyWith(
      cardioDurationInput: cardioDuration,
      restDurationInput: restDuration,
      distanceInput: distance,
      caloriesInput: calories,
      intensityInput: intensity,
      repsInput: reps,
    );

    // Helper method to replace Object inside active workout.
    _replaceExercise(exercise, updatedExercise);

    // Log input.
    _logger.i(
      'WorkoutService: Cardio Input Updated -> '
      'Duration: ${updatedExercise.cardioDurationInput}, '
      'RestDuration: ${updatedExercise.restDurationInput}, '
      'Distance: ${updatedExercise.distanceInput}'
      'Calories: ${updatedExercise.caloriesInput}, '
      'Intensity: ${updatedExercise.intensityInput}, ',
    );
  }

  // Update input state for StretchExercise.
  void updateStretchInput(
    StretchExercise exercise, {
    Duration? stretchDuration,
    Duration? restDuration,
    int? calories,
    int? intensity,
  }) {
    // Create StretchExercise Object.
    final StretchExercise updatedExercise = exercise.copyWith(
      stretchDurationInput: stretchDuration,
      restDurationInput: restDuration,
      caloriesInput: calories,
      intensityInput: intensity,
    );

    // Helper method to replace Object inside active workout.
    _replaceExercise(exercise, updatedExercise);

    // Log input.
    _logger.i(
      'WorkoutService: Stretch Input Updated -> '
      'Hold: ${updatedExercise.stretchDurationInput}, '
      'Rest: ${updatedExercise.restDurationInput}, '
      'Calories: ${updatedExercise.caloriesInput}, '
      'Intensity: ${updatedExercise.intensityInput}',
    );
  }

  // Update notes for any WorkoutExercise (Strength, Cardio, Stretch).
  void updateExerciseNotes(WorkoutExercise exercise, String notes) {
    WorkoutExercise updatedExercise;
    if (exercise is StrengthExercise) {
      updatedExercise = exercise.copyWith(notes: notes);
    } else if (exercise is CardioExercise) {
      updatedExercise = exercise.copyWith(notes: notes);
    } else if (exercise is StretchExercise) {
      updatedExercise = exercise.copyWith(notes: notes);
    } else {
      return;
    }

    _replaceExercise(exercise, updatedExercise);

    // Save to global single source of truth in Settings.
    unawaited(settingsService.updateExerciseNote(exercise.id, notes));

    _logger.i('WorkoutService: Updated notes for ${exercise.exerciseName}');
  }

  // Add set to StrengthExercise Object.
  void addStrengthSet(StrengthExercise exercise, double weight, int reps) {
    // Create StrengthSet Object.
    final StrengthSet newSet = StrengthSet(weight: weight, reps: reps);
    // Add StrengthSet to StrengthExercise.
    final StrengthExercise updatedExercise = exercise.copyWith(
      sets: <StrengthSet>[...exercise.sets, newSet],
    );

    // Helper method to replace Object inside active workout.
    _replaceExercise(exercise, updatedExercise);

    // Log addition.
    final String weightUnit = sUseLbs.value ? 'lbs' : 'kg';
    _logger.i(
      'WorkoutService: Adding Strength set - $weight $weightUnit x $reps reps',
    );
  }

  // Delete set from StrengthExercise Object.
  void deleteStrengthSet(StrengthExercise exercise, StrengthSet set) {
    // Create updated List<StrengthSet>.
    final List<StrengthSet> updatedSets = List<StrengthSet>.from(exercise.sets)
      ..remove(set);

    // Create updated StrengthExercise Object.
    final StrengthExercise updatedExercise = exercise.copyWith(
      sets: updatedSets,
    );

    // Helper method to replace Object inside active workout.
    _replaceExercise(exercise, updatedExercise);

    // Log deletion.
    _logger.i('WorkoutService: Deleting Strength set');
  }

  // Add set to CardioExercise.
  void addCardioSet(
    CardioExercise exercise, {
    required Duration cardioDuration,
    required Duration restDuration,
    required Duration totalDuration,
    double? distance,
    int? calories,
    int? intensity,
  }) {
    // Create CardioSet Object.
    final CardioSet newSet = CardioSet(
      cardioDuration: cardioDuration,
      restDuration: restDuration,
      totalDuration: totalDuration,
      distance: distance,
      calories: calories,
      intensity: intensity,
    );

    // Add CardioSet to CardioExercise.
    final CardioExercise updatedExercise = exercise.copyWith(
      sets: <CardioSet>[...exercise.sets, newSet],
    );

    // Helper method to replace Object inside active workout.
    _replaceExercise(exercise, updatedExercise);

    // Log addition.
    _logger.i(
      'WorkoutService: Adding Cardio set - '
      '${newSet.totalDuration.inSeconds}s',
    );
  }

  // Delete set from CardioExercise.
  void deleteCardioSet(CardioExercise exercise, CardioSet set) {
    // Create updated Llist<CardioSet>.
    final List<CardioSet> updatedSets = List<CardioSet>.from(exercise.sets)
      ..remove(set);

    // Create updated CardioExercise Object.
    final CardioExercise updatedExercise = exercise.copyWith(sets: updatedSets);

    // Helper method to replace Object inside active workout.
    _replaceExercise(exercise, updatedExercise);

    // Log deletion.
    _logger.i('WorkoutService: Deleting Cardio set');
  }

  // Update set and input state in CardioExercise.
  void updateCardioSet(
    CardioExercise exercise,
    CardioSet oldSet, {
    Duration? cardioDuration,
    Duration? restDuration,
    Duration? totalDuration,
    double? distance,
    int? calories,
    int? intensity,
    int? reps,
  }) {
    // Update the set.
    final int setIndex = exercise.sets.indexOf(oldSet);
    if (setIndex == -1) return;

    final CardioSet newSet = CardioSet(
      cardioDuration: cardioDuration ?? oldSet.cardioDuration,
      restDuration: restDuration ?? oldSet.restDuration,
      totalDuration: totalDuration ?? oldSet.totalDuration,
      distance: distance ?? oldSet.distance,
      calories: calories ?? oldSet.calories,
      intensity: intensity ?? oldSet.intensity,
      reps: reps ?? oldSet.reps,
    );

    final List<CardioSet> updatedSets = List<CardioSet>.from(exercise.sets);
    updatedSets[setIndex] = newSet;

    // Update the Exercise input (sticky values).
    final CardioExercise updatedExercise = exercise.copyWith(
      sets: updatedSets,
      cardioDurationInput: cardioDuration,
      restDurationInput: restDuration,
      distanceInput: distance,
      caloriesInput: calories,
      intensityInput: intensity,
      repsInput: reps,
    );

    // Helper method to replace Object inside active workout.
    _replaceExercise(exercise, updatedExercise);

    // Log update.
    _logger.i('WorkoutService: Updated Cardio set and sticky inputs');
  }

  // Add set to StretchExercise.
  void addStretchSet(
    StretchExercise exercise, {
    required Duration stretchDuration,
    required Duration restDuration,
    required Duration totalDuration,
    int? calories,
    int? intensity,
  }) {
    // Create StretchSet Object.
    final StretchSet newSet = StretchSet(
      stretchDuration: stretchDuration,
      restDuration: restDuration,
      totalDuration: totalDuration,
      calories: calories,
      intensity: intensity,
    );

    // Add StretchSet to StretchExercise Object.
    final StretchExercise updatedExercise = exercise.copyWith(
      sets: <StretchSet>[...exercise.sets, newSet],
    );

    // Helper method to replace Object inside active workout.
    _replaceExercise(exercise, updatedExercise);

    // Log addition.
    _logger.i(
      'WorkoutService: Adding Stretch set - '
      '${newSet.totalDuration.inSeconds}s',
    );
  }

  // Update set and input state in StretchExercise.
  void updateStretchSet(
    StretchExercise exercise,
    StretchSet oldSet, {
    Duration? stretchDuration,
    Duration? restDuration,
    Duration? totalDuration,
    int? calories,
    int? intensity,
  }) {
    // Update the set.
    final int setIndex = exercise.sets.indexOf(oldSet);
    if (setIndex == -1) return;

    // Create new StretchSet Object with updated values.
    final StretchSet newSet = StretchSet(
      stretchDuration: stretchDuration ?? oldSet.stretchDuration,
      restDuration: restDuration ?? oldSet.restDuration,
      totalDuration: totalDuration ?? oldSet.totalDuration,
      calories: calories ?? oldSet.calories,
      intensity: intensity ?? oldSet.intensity,
    );

    // Create updated List<StretchSet> and replace Object.
    final List<StretchSet> updatedSets = List<StretchSet>.from(exercise.sets);
    updatedSets[setIndex] = newSet;

    // Update the Exercise input (sticky values).
    final StretchExercise updatedExercise = exercise.copyWith(
      sets: updatedSets,
      stretchDurationInput: stretchDuration,
      restDurationInput: restDuration,
      caloriesInput: calories,
      intensityInput: intensity,
    );

    // Helper method to replace Object inside active workout.
    _replaceExercise(exercise, updatedExercise);

    // Log update.
    _logger.i('WorkoutService: Updated Stretch set and sticky inputs');
  }

  // Delete set from StretchExercise.
  void deleteStretchSet(StretchExercise exercise, StretchSet set) {
    // Create updated List<StretchSet>.
    final List<StretchSet> updatedSets = List<StretchSet>.from(exercise.sets)
      ..remove(set);

    // Create updated StretchExercise Object.
    final WorkoutExercise updatedExercise = exercise.copyWith(
      sets: updatedSets,
    );

    // Helper method to replace Object inside active workout.
    _replaceExercise(exercise, updatedExercise);

    // Log deletion.
    _logger.i('WorkoutService: Deleting Stretch set');
  }

  // Helper to replace exercise instance in active workout.
  void _replaceExercise(WorkoutExercise oldEx, WorkoutExercise newEx) {
    // Create new List<WorkoutExercises>.
    final List<WorkoutExercise> exercises = List<WorkoutExercise>.from(
      sActiveWorkout.value.exercises,
    );

    int index = exercises.indexOf(oldEx);
    if (index == -1) {
      index = exercises.indexWhere((WorkoutExercise ex) => ex.id == oldEx.id);
    }

    if (index != -1) {
      // Log replacement.
      _logger.i(
        'WorkoutService: Replacing exercise instance: ${oldEx.exerciseName}',
      );

      // Replace Object.
      exercises[index] = newEx;

      // Update sActiveWorkout Signal and snapshot timer.
      sActiveWorkout.value = sActiveWorkout.value.copyWith(
        exercises: exercises,
        totalDuration: TotalTimer.sElapsedTotalTime.value,
      );

      // Sync selection only when the updated exercise is the currently active
      // one, so background timers finishing on a superset partner never hijack
      // the user's active card.
      final WorkoutExercise? selected = sSelectedExercise.value;
      if (selected != null &&
          (identical(selected, oldEx) ||
              selected == oldEx ||
              (selected.id == oldEx.id &&
                  !exercises.any(
                    (WorkoutExercise ex) => identical(ex, selected),
                  )))) {
        sSelectedExercise.value = newEx;
      }
    } else {
      // Log warning.
      _logger.w('WorkoutService: Could not find exercise to replace');
    }
  }

  /// Clones [source] exercises for a new workout session, syncing each
  /// exercise's latest global note and remapping every `supersetId` to a fresh
  /// UUID so copied/merged supersets never collide with existing sessions.
  static List<WorkoutExercise> cloneExercisesForSession(
    List<WorkoutExercise> source, {
    bool keepValues = true,
  }) {
    final List<WorkoutExercise> cloned = <WorkoutExercise>[];
    final Map<String, String> remappedSupersetIds = <String, String>{};
    const Uuid uuid = Uuid();

    for (final WorkoutExercise ex in source) {
      final String latestNote = sExerciseNotes.value[ex.id] ?? ex.notes;
      final String? oldId = ex.supersetId;
      final String? freshId = oldId != null && oldId.isNotEmpty
          ? remappedSupersetIds.putIfAbsent(oldId, uuid.v4)
          : null;

      if (keepValues) {
        cloned.add(ex.copyWith(notes: latestNote, supersetId: freshId));
      } else if (ex is StrengthExercise) {
        cloned.add(
          ex.copyWith(
            sets: <StrengthSet>[],
            notes: latestNote,
            supersetId: freshId,
          ),
        );
      } else if (ex is CardioExercise) {
        cloned.add(
          ex.copyWith(
            sets: <CardioSet>[],
            notes: latestNote,
            supersetId: freshId,
          ),
        );
      } else if (ex is StretchExercise) {
        cloned.add(
          ex.copyWith(
            sets: <StretchSet>[],
            notes: latestNote,
            supersetId: freshId,
          ),
        );
      } else {
        cloned.add(ex.copyWith(notes: latestNote, supersetId: freshId));
      }
    }
    return cloned;
  }

  // Copy a workout to today's active session.
  void copyWorkoutToToday(
    Workout workoutToCopy, {
    required bool merge,
    required bool keepValues,
    required bool keepCurrentTime,
  }) {
    final List<WorkoutExercise> exercisesToAdd = cloneExercisesForSession(
      workoutToCopy.exercises,
      keepValues: keepValues,
    );

    final List<WorkoutExercise> newExercises = <WorkoutExercise>[];
    if (merge) {
      newExercises
        ..addAll(sActiveWorkout.value.exercises)
        ..addAll(exercisesToAdd);
    } else {
      newExercises.addAll(exercisesToAdd);
    }

    // Prevent doubling duration if we are copying today's workout to itself.
    final bool isSameWorkout = workoutToCopy.id == sActiveWorkout.value.id;
    final int durationToAdd = isSameWorkout ? 0 : workoutToCopy.totalDuration;

    final int newTotalDuration = keepCurrentTime
        ? sActiveWorkout.value.totalDuration
        : TotalTimer.sElapsedTotalTime.value + durationToAdd;

    sActiveWorkout.value = sActiveWorkout.value.copyWith(
      exercises: newExercises,
      totalDuration: newTotalDuration,
    );

    // Update TotalTimer correctly (handling running state).
    TotalTimer().syncTotalTime(newTotalDuration);

    ToastService.showSuccess(
      title: 'Workout Copied',
      subtitle: 'Successfully copied to today.',
    );

    // Log success.
    _logger.i(
      'WorkoutService: Workout copied. '
      'Merge: $merge, KeepValues: $keepValues, '
      'KeepCurrentTime: $keepCurrentTime',
    );
  }

  // Calculates Personal Records for a specific Exercise ID.
  // If [includeActive] is false, it only considers historical workouts.
  PersonalRecord getPersonalRecords(
    int exerciseId, {
    bool includeActive = true,
  }) {
    // Strength PRs.
    double maxWeight = 0;
    double maxSetVolume = 0;
    double maxExerciseVolume = 0;
    double maxLombardi = 0;
    double maxBrzycki = 0;
    double maxEpley = 0;

    // Cardio PRs.
    Duration maxSetDurationCardio = Duration.zero;
    double maxDistance = 0;
    Duration maxTotalDurationCardio = Duration.zero;

    // Stretch PRs.
    Duration maxSetDurationStretch = Duration.zero;
    int maxExerciseStretches = 0;
    Duration maxTotalDurationStretch = Duration.zero;

    // Helper to update PR values from a single exercise instance.
    void processExercise(WorkoutExercise exercise) {
      if (exercise is StrengthExercise) {
        // Track max exercise volume.
        if (exercise.totalWeight > maxExerciseVolume) {
          maxExerciseVolume = exercise.totalWeight;
        }

        // Track max weight, set volume, and calculated 1RMs.
        for (final StrengthSet set in exercise.sets) {
          if (set.weight > maxWeight) {
            maxWeight = set.weight;
          }
          final double setVolume = set.weight * set.reps;
          if (setVolume > maxSetVolume) {
            maxSetVolume = setVolume;
          }

          if (set.reps > 0) {
            if (set.oneRepMaxLombardi > maxLombardi) {
              maxLombardi = set.oneRepMaxLombardi;
            }
            if (set.oneRepMaxBrzycki > maxBrzycki) {
              maxBrzycki = set.oneRepMaxBrzycki;
            }
            if (set.oneRepMaxEpley > maxEpley) {
              maxEpley = set.oneRepMaxEpley;
            }
          }
        }
      } else if (exercise is CardioExercise) {
        // Track max total duration.
        if (exercise.totalDuration > maxTotalDurationCardio) {
          maxTotalDurationCardio = exercise.totalDuration;
        }

        // Track max set duration and distance.
        for (final CardioSet set in exercise.sets) {
          if (set.cardioDuration > maxSetDurationCardio) {
            maxSetDurationCardio = set.cardioDuration;
          }
          if ((set.distance ?? 0) > maxDistance) {
            maxDistance = set.distance!;
          }
        }
      } else if (exercise is StretchExercise) {
        // Track max total duration and max stretches per session.
        if (exercise.totalDuration > maxTotalDurationStretch) {
          maxTotalDurationStretch = exercise.totalDuration;
        }
        if (exercise.sets.length > maxExerciseStretches) {
          maxExerciseStretches = exercise.sets.length;
        }

        // Track max set (hold) duration.
        for (final StretchSet set in exercise.sets) {
          if (set.stretchDuration > maxSetDurationStretch) {
            maxSetDurationStretch = set.stretchDuration;
          }
        }
      }
    }

    // Iterate through all workouts in history.
    for (final Workout workout in sWorkoutHistory.value) {
      // Skip active workout if requested.
      if (!includeActive && workout.id == sActiveWorkout.value.id) continue;

      for (final WorkoutExercise exercise in workout.exercises) {
        if (exercise.id == exerciseId) {
          processExercise(exercise);
        }
      }
    }

    // Manually process active workout if requested and not yet in history.
    if (includeActive) {
      final Workout active = sActiveWorkout.value;
      for (final WorkoutExercise exercise in active.exercises) {
        if (exercise.id == exerciseId) {
          processExercise(exercise);
        }
      }
    }

    return PersonalRecord(
      // Strength.
      maxWeight: maxWeight,
      maxSetVolume: maxSetVolume,
      maxExerciseVolume: maxExerciseVolume,
      oneRepMaxLombardi: maxLombardi,
      oneRepMaxBrzycki: maxBrzycki,
      oneRepMaxEpley: maxEpley,
      // Cardio.
      maxSetDuration: maxSetDurationCardio.inSeconds > 0
          ? maxSetDurationCardio
          : maxSetDurationStretch,
      maxDistance: maxDistance,
      maxTotalDuration: maxTotalDurationCardio.inSeconds > 0
          ? maxTotalDurationCardio
          : maxTotalDurationStretch,
      // Stretch.
      maxExerciseStretches: maxExerciseStretches,
    );
  }

  // Return list of PRs achieved in given workout.
  List<Map<String, dynamic>> getWorkoutPRs(Workout workout) {
    final List<Map<String, dynamic>> prs = <Map<String, dynamic>>[];
    for (final WorkoutExercise exercise in workout.exercises) {
      // Fetch best values achieved PRIOR to this workout.
      final PersonalRecord historicalPR = getPersonalRecords(
        exercise.id,
        includeActive: false,
      );

      if (exercise is StrengthExercise) {
        double maxWeightInSession = 0;
        double maxSetVolInSession = 0;

        // Calculate session peaks.
        for (final StrengthSet set in exercise.sets) {
          if (set.weight > maxWeightInSession) {
            maxWeightInSession = set.weight;
          }
          final double vol = set.weight * set.reps;
          if (vol > maxSetVolInSession) {
            maxSetVolInSession = vol;
          }
        }

        // Check for max weight PR.
        if (maxWeightInSession > historicalPR.maxWeight) {
          prs.add(<String, dynamic>{
            'exercise': exercise,
            'exerciseName': exercise.exerciseName,
            'type': 'REP',
            'value': maxWeightInSession,
          });
        }

        // Check for set volume PR.
        if (maxSetVolInSession > historicalPR.maxSetVolume) {
          final StrengthSet volSet = exercise.sets.firstWhere((StrengthSet s) {
            return (s.weight * s.reps) == maxSetVolInSession;
          });
          prs.add(<String, dynamic>{
            'exercise': exercise,
            'exerciseName': exercise.exerciseName,
            'type': 'SET',
            'value': maxSetVolInSession,
            'weight': volSet.weight,
            'reps': volSet.reps,
          });
        }

        // Check for total exercise volume PR.
        if (exercise.totalWeight > historicalPR.maxExerciseVolume) {
          prs.add(<String, dynamic>{
            'exercise': exercise,
            'exerciseName': exercise.exerciseName,
            'type': 'TOTAL',
            'value': exercise.totalWeight,
          });
        }
      } else if (exercise is CardioExercise) {
        Duration maxSetDur = Duration.zero;
        double maxDist = 0;

        // Calculate session peaks.
        for (final CardioSet set in exercise.sets) {
          if (set.cardioDuration > maxSetDur) maxSetDur = set.cardioDuration;
          if ((set.distance ?? 0) > maxDist) maxDist = set.distance!;
        }

        // Check for set duration PR.
        if (maxSetDur > historicalPR.maxSetDuration) {
          prs.add(<String, dynamic>{
            'exercise': exercise,
            'exerciseName': exercise.exerciseName,
            'type': 'TIME',
            'value': maxSetDur,
          });
        }

        // Check for distance PR.
        if (maxDist > historicalPR.maxDistance && maxDist > 0) {
          prs.add(<String, dynamic>{
            'exercise': exercise,
            'exerciseName': exercise.exerciseName,
            'type': 'DIST',
            'value': maxDist,
          });
        }

        // Check for total duration PR.
        if (exercise.totalDuration > historicalPR.maxTotalDuration) {
          prs.add(<String, dynamic>{
            'exercise': exercise,
            'exerciseName': exercise.exerciseName,
            'type': 'TOTAL',
            'value': exercise.totalDuration,
          });
        }
      } else if (exercise is StretchExercise) {
        Duration maxSetDur = Duration.zero;

        // Calculate session peaks.
        for (final StretchSet set in exercise.sets) {
          if (set.stretchDuration > maxSetDur) maxSetDur = set.stretchDuration;
        }

        // Check for set duration (hold) PR.
        if (maxSetDur > historicalPR.maxSetDuration) {
          prs.add(<String, dynamic>{
            'exercise': exercise,
            'exerciseName': exercise.exerciseName,
            'type': 'HOLD',
            'value': maxSetDur,
          });
        }

        // Check for set count PR.
        if (exercise.sets.length > historicalPR.maxExerciseStretches) {
          prs.add(<String, dynamic>{
            'exercise': exercise,
            'exerciseName': exercise.exerciseName,
            'type': 'SETS',
            'value': exercise.sets.length,
          });
        }

        // Check for total duration PR.
        if (exercise.totalDuration > historicalPR.maxTotalDuration) {
          prs.add(<String, dynamic>{
            'exercise': exercise,
            'exerciseName': exercise.exerciseName,
            'type': 'TOTAL',
            'value': exercise.totalDuration,
          });
        }
      }
    }
    return prs;
  }
}

// Custom Hive Adapter for Duration since it's not supported natively.
class DurationAdapter extends TypeAdapter<Duration> {
  @override
  final int typeId = 10;

  @override
  Duration read(BinaryReader reader) {
    return Duration(microseconds: reader.readInt());
  }

  @override
  void write(BinaryWriter writer, Duration obj) {
    writer.writeInt(obj.inMicroseconds);
  }
}

// Globalize WorkoutService.
final WorkoutService workoutService = WorkoutService();
