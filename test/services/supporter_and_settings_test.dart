import 'dart:io';
import 'dart:typed_data';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymply/models/exercise_model.dart';
import 'package:gymply/models/routine_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/backup_service.dart';
import 'package:gymply/services/bodymetrics_service.dart';
import 'package:gymply/services/donation_service.dart';
import 'package:gymply/services/hive_service.dart';
import 'package:gymply/services/routine_service.dart';
import 'package:gymply/services/settings_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/bodymetrics_signal.dart';
import 'package:gymply/signals/workouthistory_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import '../test_helpers.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await setUpTestEnvironment();
  });

  tearDown(() async {
    await tearDownTestEnvironment(tempDir);
  });

  group('Supporter perks, themes, fonts, and settings', () {
    test('free user keeps free themes and fonts after verification', () async {
      await settingsService.updateIsSupporter(value: false);
      await settingsService.updateFlexScheme(FlexScheme.sanJuanBlue);
      await settingsService.updateFont('Bebas Neue');

      settingsService.verifySupporterPerks();

      expect(sFlexScheme.value, equals(FlexScheme.sanJuanBlue));
      expect(sFont.value, equals('Bebas Neue'));
    });

    test(
      'supporter keeps premium theme/font while active and resets when '
      'subscription expires',
      () async {
        // Active supporter selects a premium theme and font.
        await settingsService.updateIsSupporter(value: true);
        await settingsService.updateFlexScheme(FlexScheme.mandyRed);
        await settingsService.updateFont('Oswald');

        settingsService.verifySupporterPerks();
        expect(sFlexScheme.value, equals(FlexScheme.mandyRed));
        expect(sFont.value, equals('Oswald'));

        // Subscription expires -> premium perks must revert to free defaults.
        await settingsService.updateIsSupporter(value: false);
        settingsService.verifySupporterPerks();

        expect(sFlexScheme.value, equals(FlexScheme.shark));
        expect(sFont.value, equals('Teko'));
      },
    );

    test(
      'toggleUseLbs migrates settings, body metrics, workout history, and '
      'active workout weights consistently',
      () async {
        // Seed initial kg values across all stores.
        await bodyMetricsService.saveBodyMetric(
          age: 32,
          height: 180,
          weight: 80,
          sex: 0,
          somatotype: 1,
        );
        await hiveService.settingsBox.put(
          'settings',
          hiveService.settingsBox.get('settings')!.copyWith(weight: 80),
        );

        final StrengthExercise squat = StrengthExercise(
          id: 202,
          exerciseName: 'Squat',
          imagePath: 'assets/images/exercises/202-Legs-Barbell-Squat.webp',
          muscleGroup: MuscleGroup.legs,
          equipment: Equipment.barbell,
          weightInput: 100,
          sets: const <StrengthSet>[StrengthSet(weight: 100, reps: 5)],
        );
        final Workout pastWorkout = Workout(
          id: 'w-past',
          title: 'Leg Day',
          dateTime: DateTime(2026, 11, 10),
          totalDuration: 1800,
          exercises: <WorkoutExercise>[squat],
        );
        await hiveService.workoutBox.put(pastWorkout.dateKey, pastWorkout);

        sActiveWorkout.value = Workout(
          id: 'w-active',
          title: 'Active Workout',
          dateTime: DateTime.now(),
          totalDuration: 600,
          exercises: <WorkoutExercise>[
            squat.copyWith(
              weightInput: 60,
              sets: const <StrengthSet>[StrengthSet(weight: 60, reps: 10)],
            ),
          ],
        );

        // Switch from kg to lbs.
        await settingsService.toggleUseLbs(value: true);

        expect(sUseLbs.value, isTrue);
        expect(sWeight.value, closeTo(176.4, 0.2));
        expect(sBodyMetricsHistory.value.first.weight, closeTo(176.4, 0.2));

        final StrengthExercise migratedPast =
            hiveService.workoutBox
                    .get(pastWorkout.dateKey)!
                    .exercises
                    .first
                as StrengthExercise;
        expect(migratedPast.sets.first.weight, closeTo(220.5, 0.2));

        final StrengthExercise migratedActive =
            sActiveWorkout.value.exercises.first as StrengthExercise;
        expect(migratedActive.sets.first.weight, closeTo(132.3, 0.2));
      },
    );
  });

  group('Backup snapshot & restore integrity', () {
    test(
      'restores workouts & routines while keeping cloud_sync_meta open and '
      'preserving device supporter entitlement',
      () async {
        // Open a device-local box simulating CloudSyncService._metaBox.
        final Box<String> localMetaBox = await Hive.openBox<String>(
          'cloud_sync_meta',
        );
        await localMetaBox.put('deviceId', 'device-123');

        // Seed user data (including a supporter flag inside the backup).
        await settingsService.updateIsSupporter(value: true);
        await settingsService.updateFlexScheme(FlexScheme.mandyRed);

        final Workout savedWorkout = Workout(
          id: 'backup-w1',
          title: 'Upper Body',
          dateTime: DateTime(2026, 11, 20),
          totalDuration: 2400,
        );
        await hiveService.workoutBox.put(savedWorkout.dateKey, savedWorkout);
        await routineService.saveRoutine(
          Routine(id: 'routine-1', title: 'Push Template'),
        );

        // Create ZIP snapshot.
        final Uint8List? snapshot = await backupService
            .createCloudSnapshotBytes();
        expect(snapshot, isNotNull);
        final Uint8List zipBytes = snapshot!;
        expect(zipBytes, isNotEmpty);

        // Wipe local user data and simulate a FREE device restoring the ZIP.
        await hiveService.workoutBox.clear();
        await hiveService.routineBox.clear();
        donationService.sIsSupporter.value = false;
        donationService.sIsEntitlementVerified.value = true;

        final bool restored = await backupService.applyCloudRestoreBytes(
          zipBytes,
        );
        expect(restored, isTrue);

        // 1. User data restored cleanly.
        expect(
          sWorkoutHistory.value.any((Workout w) => w.id == 'backup-w1'),
          isTrue,
        );
        expect(
          sRoutines.value.any((Routine r) => r.id == 'routine-1'),
          isTrue,
        );

        // 2. Device-local metadata box was NEVER closed or wiped.
        expect(localMetaBox.isOpen, isTrue);
        expect(localMetaBox.get('deviceId'), equals('device-123'));

        // 3. Restored backup did NOT leak supporter perks onto a free device.
        expect(settingsService.isSupporter, isFalse);
        expect(sFlexScheme.value, equals(FlexScheme.shark));
      },
    );
  });
}
