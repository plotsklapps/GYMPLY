import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymply/models/exercise_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/hive_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/services/settings_service.dart';
import 'package:gymply/services/totaltimer_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/favoriteexercises_signal.dart';
import 'package:gymply/signals/workouthistory_signal.dart';

import '../test_helpers.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await setUpTestEnvironment();
  });

  tearDown(() async {
    await tearDownTestEnvironment(tempDir);
  });

  group('Core workout lifecycle', () {
    test(
      'add exercise, favorite it, log varied sets, and save with title, '
      'notes, and 2 photos',
      () async {
        // 1. Fresh app launch starts with an empty workout for today.
        expect(sActiveWorkout.value.exercises, isEmpty);
        expect(TotalTimer.sElapsedTotalTime.value, equals(0));

        // 2. Select an exercise and mark it as favorite.
        final ExercisePath benchPress = ExercisePath(
          fullPath:
              'assets/images/exercises/101-Chest-Barbell-Bench-Press.webp',
          id: '101',
          muscleSegment: 'Chest',
          equipmentSegment: 'Barbell',
          exerciseName: 'Bench Press',
        );
        await settingsService.toggleFavorite(101);
        expect(sFavoriteExercises.value, contains(101));

        // 3. Add the exercise to the active workout.
        workoutService.addExercise(benchPress);
        expect(sActiveWorkout.value.exercises, hasLength(1));
        expect(sActiveWorkout.value.exercises.first, isA<StrengthExercise>());

        // 4. Log 3 sets with different weights and reps.
        workoutService
          ..addStrengthSet(
            sActiveWorkout.value.exercises.first as StrengthExercise,
            60,
            12,
          )
          ..addStrengthSet(
            sActiveWorkout.value.exercises.first as StrengthExercise,
            80,
            8,
          )
          ..addStrengthSet(
            sActiveWorkout.value.exercises.first as StrengthExercise,
            90,
            5,
          );

        final Workout activeAfterSets = sActiveWorkout.value;
        expect(activeAfterSets.totalSets, equals(3));
        expect(activeAfterSets.totalReps, equals(25));
        expect(activeAfterSets.totalStrengthVolume, equals(1810));

        // 5. Simulate 45 minutes of workout time and save with title, notes,
        //    and 2 image filenames.
        TotalTimer().syncTotalTime(2700);
        await workoutService.finishWorkout(
          title: 'Push Day',
          notes: 'Felt strong on bench press today.',
          imagePaths: <String>['photo_1.jpg', 'photo_2.jpg'],
        );

        // 6. Verify timer paused and full workout persisted in Hive & history.
        expect(TotalTimer.sTotalTimerRunning.value, isFalse);
        expect(sWorkoutHistory.value, hasLength(1));

        final Workout? stored = hiveService.workoutBox.get(
          activeAfterSets.dateKey,
        );
        expect(stored, isNotNull);
        expect(stored!.title, equals('Push Day'));
        expect(stored.notes, equals('Felt strong on bench press today.'));
        expect(stored.totalDuration, equals(2700));
        expect(
          stored.imagePaths,
          equals(<String>['photo_1.jpg', 'photo_2.jpg']),
        );
        expect(stored.totalSets, equals(3));
        expect(stored.totalStrengthVolume, equals(1810));

        // 7. Verify favorite persisted in Hive settings box.
        expect(
          hiveService.settingsBox.get('settings')?.favoriteExercises,
          contains(101),
        );
      },
    );

    test(
      'next-day rollover resets active workout while keeping yesterday in '
      'history',
      () async {
        final DateTime yesterday = DateTime.now().subtract(
          const Duration(days: 1),
        );
        final Workout yesterdayWorkout = Workout(
          id: 'yesterday-id',
          title: 'Yesterday Pull Day',
          dateTime: yesterday,
          totalDuration: 1800,
        );
        await hiveService.workoutBox.put(
          yesterdayWorkout.dateKey,
          yesterdayWorkout,
        );
        sActiveWorkout.value = yesterdayWorkout;
        TotalTimer().syncTotalTime(1800);

        // App resumes on the new calendar day with no running timer.
        workoutService.syncActiveWorkoutForToday();

        expect(
          sActiveWorkout.value.dateKey,
          isNot(equals(yesterdayWorkout.dateKey)),
        );
        expect(sActiveWorkout.value.exercises, isEmpty);
        expect(TotalTimer.sElapsedTotalTime.value, equals(0));
        expect(
          hiveService.workoutBox.get(yesterdayWorkout.dateKey),
          isNotNull,
        );
      },
    );

    test(
      'next-day rollover does not interrupt an actively running timer',
      () async {
        final DateTime yesterday = DateTime.now().subtract(
          const Duration(days: 1),
        );
        final Workout lateNightWorkout = Workout(
          id: 'late-night-id',
          title: 'Late Night Session',
          dateTime: yesterday,
          totalDuration: 900,
        );
        sActiveWorkout.value = lateNightWorkout;
        TotalTimer.sTotalTimerRunning.value = true;

        workoutService.syncActiveWorkoutForToday();

        expect(sActiveWorkout.value.id, equals('late-night-id'));
        TotalTimer.sTotalTimerRunning.value = false;
      },
    );

    test(
      'Nostr publishWorkoutNote refuses to publish without a private key '
      '(zero network calls)',
      () async {
        nostrService.sNsec.value = false;
        await expectLater(
          nostrService.publishWorkoutNote(imageBytes: Uint8List(4)),
          throwsA(isA<Exception>()),
        );
      },
    );
  });
}
