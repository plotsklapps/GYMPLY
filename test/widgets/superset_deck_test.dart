import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymply/modals/deleteworkout_modal.dart';
import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/models/exercise_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/screens/exercisescreen/animatedset_list.dart';
import 'package:gymply/screens/exercisescreen/cardioexercise_screen.dart';
import 'package:gymply/screens/exercisescreen/exercise_screen.dart';
import 'package:gymply/screens/exercisescreen/strengthexercise_screen.dart';
import 'package:gymply/screens/workout_screen.dart';
import 'package:gymply/services/hive_service.dart';
import 'package:gymply/services/workout_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/selectedexercise_signal.dart';
import 'package:gymply/theme/icons.dart';
import 'package:gymply/widgets/motion_entrance.dart';
import 'package:gymply/widgets/supersetcard_deck.dart';
import 'package:material_ui/material_ui.dart';
import 'package:motor/motor.dart';

import '../test_helpers.dart';

void main() {
  final ExercisePath benchPath = ExercisePath(
    fullPath: 'assets/images/exercises/00251101-Chest-Barbell-Bench-Press.webp',
    id: '00251101',
    muscleSegment: 'Chest',
    equipmentSegment: 'Barbell',
    exerciseName: 'Bench Press',
  );

  final ExercisePath burpeePath = ExercisePath(
    fullPath:
        'assets/images/exercises/11601101-Cardio-Bodyweight-Burpee-Cardio.webp',
    id: '11601101',
    muscleSegment: 'Cardio',
    equipmentSegment: 'Bodyweight',
    exerciseName: 'Burpee Cardio',
  );

  final ExercisePath curlPath = ExercisePath(
    fullPath: 'assets/images/exercises/00311101-Biceps-Barbell-Curl.webp',
    id: '00311101',
    muscleSegment: 'Biceps',
    equipmentSegment: 'Barbell',
    exerciseName: 'Curl',
  );

  group('WorkoutService persistent superset management', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await setUpTestEnvironment();
    });

    tearDown(() async {
      await tearDownTestEnvironment(tempDir);
    });

    test(
      'links 2 exercises with persistent supersetId, logs sets independently, '
      'and cleans up partner when removing one exercise',
      () async {
        // 1. Add primary exercise (Bench Press) and select it.
        workoutService.addExercise(benchPath);
        final WorkoutExercise bench = sActiveWorkout.value.exercises.first;
        sSelectedExercise.value = bench;

        // 2. Pair with Cardio Burpees via superset -> Bench Press stays active!
        workoutService.addSupersetExercise(bench, burpeePath);
        final List<WorkoutExercise> exercises = sActiveWorkout.value.exercises;
        expect(exercises, hasLength(2));
        expect(exercises[0].supersetId, isNotNull);
        expect(exercises[0].supersetId, equals(exercises[1].supersetId));
        expect(sSelectedExercise.value!.id, equals(exercises[0].id));

        final String supersetId = exercises[0].supersetId!;

        // 3. Log a Strength set on Bench Press and a Cardio set on Burpees —
        //    each logs strictly to its own exercise.
        workoutService
          ..addStrengthSet(
            sActiveWorkout.value.exercises[0] as StrengthExercise,
            80,
            10,
          )
          ..addCardioSet(
            sActiveWorkout.value.exercises[1] as CardioExercise,
            cardioDuration: const Duration(seconds: 30),
            restDuration: const Duration(seconds: 15),
            totalDuration: const Duration(seconds: 45),
          );

        final StrengthExercise updatedBench =
            sActiveWorkout.value.exercises[0] as StrengthExercise;
        final CardioExercise updatedBurpee =
            sActiveWorkout.value.exercises[1] as CardioExercise;
        expect(updatedBench.sets, hasLength(1));
        expect(updatedBench.supersetId, equals(supersetId));
        expect(updatedBurpee.sets, hasLength(1));
        expect(updatedBurpee.supersetId, equals(supersetId));

        // 4. Persist to Hive and verify supersetId survives reload.
        await workoutService.finishWorkout(title: 'Superset Test');
        final Workout? reloaded = hiveService.workoutBox.get(
          sActiveWorkout.value.dateKey,
        );
        expect(reloaded, isNotNull);
        expect(reloaded!.exercises[0].supersetId, equals(supersetId));
        expect(reloaded.exercises[1].supersetId, equals(supersetId));

        // 5. Removing one exercise from the superset deletes it (including its
        //    logged sets) and cleanly unlinks & selects the surviving partner.
        sSelectedExercise.value = updatedBench;
        workoutService.deleteExercise(updatedBench);
        expect(sActiveWorkout.value.exercises, hasLength(1));
        expect(sActiveWorkout.value.exercises.first.id, equals(11601101));
        expect(sActiveWorkout.value.exercises.first.supersetId, isNull);
        expect(sSelectedExercise.value!.id, equals(11601101));

        // 6. Deleting an entire superset removes both paired exercises while
        //    leaving standalone exercises untouched.
        workoutService
          ..addExercise(curlPath)
          ..addSupersetExercise(
            sActiveWorkout.value.exercises.first,
            benchPath,
          );
        final String secondSupersetId =
            sActiveWorkout.value.exercises.first.supersetId!;
        workoutService.deleteSuperset(secondSupersetId);
        expect(sActiveWorkout.value.exercises, hasLength(1));
        expect(sActiveWorkout.value.exercises.first.id, equals(311101));

        // Let the reactive Hive auto-save finish before tearDown closes boxes.
        await Future<void>.delayed(const Duration(milliseconds: 30));
      },
    );

    test(
      'edge cases: remaps supersetId on merged copy, enforces max-2 superset '
      'guard, preserves active selection on background partner set, and '
      'clears selection on active workout delete',
      () async {
        // 1. Create a 2-exercise superset (Bench Press + Burpee Cardio).
        workoutService.addExercise(benchPath);
        final WorkoutExercise bench = sActiveWorkout.value.exercises.first;
        sSelectedExercise.value = bench;
        workoutService.addSupersetExercise(bench, burpeePath);
        expect(sActiveWorkout.value.exercises, hasLength(2));

        // 2. Guard against pairing a 3rd exercise into an existing superset.
        workoutService.addSupersetExercise(
          sActiveWorkout.value.exercises.first,
          curlPath,
        );
        expect(sActiveWorkout.value.exercises, hasLength(2));

        // 3. Logging a background set on the inactive partner (Burpees) must
        //    NOT hijack sSelectedExercise away from Bench Press.
        final WorkoutExercise activeBench = sActiveWorkout.value.exercises[0];
        final CardioExercise inactiveBurpee =
            sActiveWorkout.value.exercises[1] as CardioExercise;
        sSelectedExercise.value = activeBench;
        workoutService.addCardioSet(
          inactiveBurpee,
          cardioDuration: const Duration(seconds: 30),
          restDuration: const Duration(seconds: 15),
          totalDuration: const Duration(seconds: 45),
        );
        expect(sSelectedExercise.value, equals(activeBench));
        expect(sActiveWorkout.value.exercises[1].totalSets, equals(1));

        // 4. Merging a workout containing a superset into today remaps the
        //    copied supersetId to a fresh UUID so both pairs stay distinct.
        final String originalSupersetId =
            sActiveWorkout.value.exercises[0].supersetId!;
        workoutService.copyWorkoutToToday(
          sActiveWorkout.value,
          merge: true,
          keepValues: false,
          keepCurrentTime: true,
        );
        final List<WorkoutExercise> merged = sActiveWorkout.value.exercises;
        expect(merged, hasLength(4));
        expect(merged[0].supersetId, equals(originalSupersetId));
        expect(merged[1].supersetId, equals(originalSupersetId));
        expect(merged[2].supersetId, isNotNull);
        expect(merged[2].supersetId, isNot(equals(originalSupersetId)));
        expect(merged[2].supersetId, equals(merged[3].supersetId));

        // 5. Deleting today's active workout clears sSelectedExercise cleanly.
        await Future<void>.delayed(const Duration(milliseconds: 30));
        await workoutService.deleteWorkout(sActiveWorkout.value.dateKey);
        expect(sSelectedExercise.value, isNull);
        expect(sActiveWorkout.value.exercises, isEmpty);

        await Future<void>.delayed(const Duration(milliseconds: 30));
      },
    );
  });

  group('ExerciseScreen + SupersetCardDeck UI', () {
    late Directory tempDir;

    setUpAll(() async {
      tempDir = await setUpTestEnvironment();
    });

    setUp(resetTestSignals);

    tearDownAll(() async {
      await tearDownTestEnvironment(tempDir);
    });

    testWidgets(
      'shows + button for single exercise, switches between Strength and '
      'Cardio controls when tapping peeking 1/4 superset card, and confirms '
      'removal with DeleteWorkoutModal when sets are logged',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        // Start with 1 standalone Strength exercise (with 1 logged set).
        await tester.runAsync(() async {
          workoutService.addExercise(benchPath);
          final StrengthExercise bench =
              sActiveWorkout.value.exercises.first as StrengthExercise;
          sSelectedExercise.value = bench;
          workoutService.addStrengthSet(bench, 80, 10);
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });

        await tester.pumpWidget(wrapTestApp(const ExerciseScreen()));
        await tester.pumpAndSettle();

        // Single exercise: '+' button shown, no superset overflow menu.
        expect(
          find.byKey(SupersetCardDeck.addSupersetButtonKey),
          findsOneWidget,
        );
        expect(find.byKey(SupersetCardDeck.moreMenuButtonKey), findsNothing);
        expect(find.byType(StrengthExerciseScreen), findsOneWidget);
        expect(find.byType(CardioExerciseScreen), findsNothing);

        // Add Cardio Burpees as superset partner -> Bench Press stays active
        // on left 3/4, Burpees peeks on right 1/4, '+' button disappears.
        await tester.runAsync(() async {
          workoutService.addSupersetExercise(
            sActiveWorkout.value.exercises.first,
            burpeePath,
          );
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        await tester.pumpAndSettle();

        expect(find.byKey(SupersetCardDeck.addSupersetButtonKey), findsNothing);
        expect(find.byKey(SupersetCardDeck.moreMenuButtonKey), findsOneWidget);
        expect(find.byKey(SupersetCardDeck.firstCardSlotKey), findsOneWidget);
        expect(find.byKey(SupersetCardDeck.secondCardSlotKey), findsOneWidget);
        expect(find.byType(StrengthExerciseScreen), findsOneWidget);

        // Tap the rightmost exposed 1/4 strip of the second card -> switches
        // active exercise & bottom controls to CardioExerciseScreen!
        final Rect secondRect = tester.getRect(
          find.byKey(SupersetCardDeck.secondCardSlotKey),
        );
        await tester.tapAt(Offset(secondRect.right - 16, secondRect.center.dy));
        await tester.pumpAndSettle();

        expect(find.byType(CardioExerciseScreen), findsOneWidget);
        expect(find.byType(StrengthExerciseScreen), findsNothing);

        // Tap the leftmost exposed 1/4 strip of the first card -> switches
        // right back to StrengthExerciseScreen!
        final Rect firstRect = tester.getRect(
          find.byKey(SupersetCardDeck.firstCardSlotKey),
        );
        await tester.tapAt(Offset(firstRect.left + 16, firstRect.center.dy));
        await tester.pumpAndSettle();

        expect(find.byType(StrengthExerciseScreen), findsOneWidget);
        expect(find.byType(CardioExerciseScreen), findsNothing);

        // Open top-right overflow menu -> ONLY 'Delete exercise' is shown.
        await tester.tap(find.byKey(SupersetCardDeck.moreMenuButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('Delete exercise'), findsOneWidget);
        expect(find.text('Swap exercise'), findsNothing);
        expect(find.text('Unlink superset'), findsNothing);

        // Tapping 'Delete exercise' on an exercise with logged sets opens
        // the reusable DeleteWorkoutModal confirmation sheet.
        await tester.tap(find.text('Delete exercise'));
        await tester.pumpAndSettle();
        expect(find.byType(DeleteWorkoutModal), findsOneWidget);
        expect(find.text('DELETE EXERCISE'), findsOneWidget);
        expect(find.text('DELETE'), findsOneWidget);

        // Canceling keeps both exercises linked in the superset.
        await tester.tap(find.byIcon(IconUtils.close));
        await tester.pumpAndSettle();
        expect(find.byType(DeleteWorkoutModal), findsNothing);
        expect(sActiveWorkout.value.exercises, hasLength(2));

        // Removing the exercise in real async zone returns to single-card mode
        // with the '+' button visible again.
        await tester.runAsync(() async {
          workoutService.deleteExercise(sActiveWorkout.value.exercises.first);
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        await tester.pumpAndSettle();

        expect(
          find.byKey(SupersetCardDeck.addSupersetButtonKey),
          findsOneWidget,
        );
        expect(find.byKey(SupersetCardDeck.moreMenuButtonKey), findsNothing);
        expect(find.byType(CardioExerciseScreen), findsOneWidget);
      },
    );

    testWidgets(
      'WorkoutScreen groups superset into 1 linked Card with exercise 1 on '
      'top, opens tapped exercise, confirms whole-superset deletion, and '
      'reorders both exercises together',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        // Chronological order: [Bench (ss), Burpee (ss)], then [Curl].
        // Display order (newest block on top): [Curl], then [Bench / Burpee].
        await tester.runAsync(() async {
          sActiveWorkout.value = Workout(
            id: 'workout-screen-superset-test',
            title: 'Superset UI Test',
            dateTime: DateTime.now(),
            totalDuration: 0,
            isRoutine: true,
          );
          workoutService.addExercise(benchPath);
          final WorkoutExercise firstBench =
              sActiveWorkout.value.exercises.first;
          workoutService
            ..addSupersetExercise(firstBench, burpeePath)
            ..addExercise(curlPath);
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });

        await tester.pumpWidget(
          wrapTestApp(const Scaffold(body: WorkoutScreen())),
        );
        await tester.pumpAndSettle();

        // 1 Card for Curl + 1 unified Card for the Bench/Burpee superset.
        expect(find.byType(Card), findsNWidgets(2));
        expect(find.byIcon(IconUtils.link), findsOneWidget);

        // Inside the superset card, exercise 1 (Bench Press) is rendered above
        // exercise 2 (Burpee Cardio).
        final Offset benchPos = tester.getCenter(find.text('Bench Press'));
        final Offset burpeePos = tester.getCenter(find.text('Burpee Cardio'));
        expect(benchPos.dy, lessThan(burpeePos.dy));

        // Tapping exercise 2 selects it so ExerciseScreen opens with Card 2
        // active in front.
        await tester.tap(find.text('Burpee Cardio'));
        await tester.pumpAndSettle();
        expect(sSelectedExercise.value?.id, equals(11601101));

        // Opening the superset Card's overflow menu -> Delete opens
        // DeleteWorkoutModal explaining the whole superset will be deleted.
        final Finder moreButtons = find.byIcon(IconUtils.more);
        expect(moreButtons, findsNWidgets(2));
        // Trailing menu icons must align identically across single & superset.
        expect(
          tester.getCenter(moreButtons.at(0)).dx,
          equals(tester.getCenter(moreButtons.at(1)).dx),
        );
        // Second card in display order is the superset card.
        await tester.tap(moreButtons.at(1));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(find.byType(DeleteWorkoutModal), findsOneWidget);
        expect(find.text('DELETE SUPERSET'), findsOneWidget);
        expect(
          find.textContaining('delete this entire superset'),
          findsOneWidget,
        );

        // Canceling keeps all 3 exercises intact.
        await tester.tap(find.byIcon(IconUtils.close));
        await tester.pumpAndSettle();
        expect(sActiveWorkout.value.exercises, hasLength(3));

        // Enter Move mode via overflow menu and drag the superset card above
        // Curl -> both paired exercises move together in chronological order.
        await tester.tap(moreButtons.at(1));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Move'));
        await tester.pumpAndSettle();

        final Finder gripHandles = find.byIcon(IconUtils.grip);
        expect(gripHandles, findsNWidgets(2));

        // Drag the superset card's grip handle upward past the Curl card.
        final Offset supersetGrip = tester.getCenter(gripHandles.at(1));
        final TestGesture dragUp = await tester.startGesture(supersetGrip);
        await tester.pump(const Duration(milliseconds: 100));
        for (int i = 0; i < 10; i++) {
          await dragUp.moveBy(const Offset(0, -25));
          await tester.pump(const Duration(milliseconds: 50));
        }
        await dragUp.up();
        await tester.pumpAndSettle();
        // Move mode exits automatically in onReorderEnd once a drag completes.
        expect(find.byIcon(IconUtils.grip), findsNothing);

        // Chronological order should now be [Curl, Bench Press, Burpee Cardio],
        // so display order puts the superset on top with Bench above Burpee.
        expect(
          sActiveWorkout.value.exercises
              .map((WorkoutExercise e) => e.id)
              .toList(),
          equals(<int>[311101, 251101, 11601101]),
        );

        // Also drag the superset card back DOWN below Curl to verify both
        // directions of onReorderItem move the pair together cleanly.
        await tester.tap(find.byIcon(IconUtils.more).at(0));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Move'));
        await tester.pumpAndSettle();

        final Offset topSupersetGrip = tester.getCenter(gripHandles.at(0));
        final TestGesture dragDown = await tester.startGesture(topSupersetGrip);
        await tester.pump(const Duration(milliseconds: 100));
        for (int i = 0; i < 10; i++) {
          await dragDown.moveBy(const Offset(0, 25));
          await tester.pump(const Duration(milliseconds: 50));
        }
        await dragDown.up();
        await tester.pumpAndSettle();

        expect(
          sActiveWorkout.value.exercises
              .map((WorkoutExercise e) => e.id)
              .toList(),
          equals(<int>[251101, 11601101, 311101]),
        );
      },
    );

    testWidgets(
      'AnimatedSetList springs newly logged sets in from top pushing previous '
      'sets down without replaying animation on existing sets',
      (WidgetTester tester) async {
        final ValueNotifier<({int exerciseId, List<String> sets})> state =
            ValueNotifier<({int exerciseId, List<String> sets})>((
              exerciseId: 101,
              sets: <String>['Set 1'],
            ));
        addTearDown(state.dispose);

        await tester.pumpWidget(
          wrapTestApp(
            Scaffold(
              body:
                  ValueListenableBuilder<({int exerciseId, List<String> sets})>(
                    valueListenable: state,
                    builder:
                        (
                          BuildContext context,
                          ({int exerciseId, List<String> sets}) data,
                          Widget? child,
                        ) {
                          return AnimatedSetList<String>(
                            exerciseId: data.exerciseId,
                            items: data.sets,
                            itemBuilder:
                                (
                                  BuildContext context,
                                  String item,
                                  int displayIndex,
                                  int originalIndex,
                                ) {
                                  return SizedBox(
                                    height: 60,
                                    child: Text(item),
                                  );
                                },
                          );
                        },
                  ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Initial render with 1 existing set: no SingleMotionBuilder replay.
        expect(find.byType(SingleMotionBuilder), findsNothing);
        final double initialSet1Top = tester.getTopLeft(find.text('Set 1')).dy;

        // Add Set 2 -> mounts SingleMotionBuilder ONLY for Set 2 and pushes
        // Set 1 smoothly downward as Set 2 expands.
        state.value = (exerciseId: 101, sets: <String>['Set 1', 'Set 2']);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byType(SingleMotionBuilder), findsOneWidget);

        final double midSet1Top = tester.getTopLeft(find.text('Set 1')).dy;
        expect(midSet1Top, greaterThan(initialSet1Top));

        await tester.pumpAndSettle();
        final double settledSet1Top = tester.getTopLeft(find.text('Set 1')).dy;
        final double settledSet2Top = tester.getTopLeft(find.text('Set 2')).dy;
        expect(settledSet2Top, lessThan(settledSet1Top));
        expect(settledSet1Top, closeTo(initialSet1Top + 60, 1));

        // Switching to a different exercise resets tracking (no replay).
        state.value = (exerciseId: 202, sets: <String>['Other Set 1']);
        await tester.pumpAndSettle();
        expect(find.byType(SingleMotionBuilder), findsNothing);
      },
    );

    testWidgets('MotionEntrance reveals child via motor spring after delay', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        wrapTestApp(
          const Scaffold(
            body: MotionEntrance(
              delay: Duration(milliseconds: 100),
              slideY: 0.1,
              child: Text('SUMMARY CARD'),
            ),
          ),
        ),
      );

      expect(find.byType(SingleMotionBuilder), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.text('SUMMARY CARD'), findsOneWidget);
    });
  });
}
