import 'dart:io';

import 'package:flutter_body_atlas/flutter_body_atlas.dart' as atlas;
import 'package:flutter_test/flutter_test.dart';
import 'package:gymply/modals/wrapped_modal.dart';
import 'package:gymply/modals/yearlysummary_modal.dart';
import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/models/exercise_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/models/wrapped_model.dart';
import 'package:gymply/signals/workouthistory_signal.dart';
import 'package:gymply/widgets/wrappedreel_view.dart';
import 'package:material_ui/material_ui.dart';

import '../test_helpers.dart';

Workout _makeWorkout({
  required String id,
  required DateTime date,
  required MuscleGroup muscle,
  required String exerciseName,
  required double weight,
  required int reps,
  int setsCount = 3,
  List<String> images = const <String>[],
  bool includeCardio = false,
}) {
  return Workout(
    id: id,
    title: '$exerciseName Day',
    dateTime: date,
    totalDuration: 3600,
    imagePaths: images,
    exercises: <WorkoutExercise>[
      StrengthExercise(
        id: exerciseName.hashCode.abs(),
        exerciseName: exerciseName,
        imagePath: 'assets/images/exercises/00251101-Chest-Barbell-Bench-Press.webp',
        muscleGroup: muscle,
        equipment: Equipment.barbell,
        sets: List<StrengthSet>.generate(
          setsCount,
          (_) => StrengthSet(weight: weight, reps: reps),
        ),
      ),
      if (includeCardio)
        CardioExercise(
          id: 11601101,
          exerciseName: 'Running',
          imagePath:
              'assets/images/exercises/11601101-Cardio-Bodyweight-Burpee-Cardio.webp',
          equipment: Equipment.bodyweight,
          sets: const <CardioSet>[
            CardioSet(
              cardioDuration: Duration(minutes: 20),
              restDuration: Duration.zero,
              totalDuration: Duration(minutes: 20),
              distance: 3.5,
            ),
          ],
        ),
    ],
  );
}

void main() {
  group('WrappedStats aggregation & photo pacing', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await setUpTestEnvironment();
    });

    tearDown(() async {
      await tearDownTestEnvironment(tempDir);
    });

    test(
      'computes top 3 muscles, forgotten muscle, busiest month, and caps '
      'yearly photos evenly to 18 with 24s duration',
      () {
        final List<Workout> workouts = <Workout>[
          // 15 workouts across different weeks of 2026, each with 2 photos = 30
          for (int i = 0; i < 15; i++)
            _makeWorkout(
              id: 'w-$i',
              date: DateTime(2026, 1 + (i % 10), 1 + (i % 20)),
              muscle: i < 8
                  ? MuscleGroup.chest
                  : (i < 12 ? MuscleGroup.back : MuscleGroup.legs),
              exerciseName: i < 8
                  ? 'Bench Press'
                  : (i < 12 ? 'Bent Over Row' : 'Back Squat'),
              weight: 100,
              reps: 10,
              images: <String>['/fake/photo_${i}_a.jpg', '/fake/photo_${i}_b.jpg'],
              includeCardio: i == 0,
            ),
        ];

        final WrappedStats stats = WrappedStats.fromWorkouts(
          period: WrappedPeriod.yearly,
          periodTitle: '2026 WRAPPED',
          periodSubtitle: '2026 YEAR IN REVIEW',
          workouts: workouts,
          weightUnit: 'kg',
          fileExistsOverride: (_) => true,
        );

        expect(stats.totalWorkouts, equals(15));
        expect(stats.top3Muscles, hasLength(3));
        expect(stats.top3Muscles[0].muscle, equals(MuscleGroup.chest));
        expect(stats.top3Muscles[1].muscle, equals(MuscleGroup.back));
        expect(stats.top3Muscles[2].muscle, equals(MuscleGroup.legs));
        expect(stats.leastWasSkipped, isTrue);
        expect(stats.leastTrainedMuscle, isNotNull);
        expect(stats.topExercises.first.name, equals('Bench Press'));
        expect(stats.top3Equipment, contains(Equipment.barbell));
        expect(stats.top3Equipment.first, equals(Equipment.barbell));
        expect(stats.totalCardioKm, closeTo(3.5, 0.01));
        expect(stats.busiestHighlight, contains('Your busiest month was'));
        // Yearly caps at 18 evenly sampled photos and uses 24s total duration.
        expect(stats.photoPaths, hasLength(18));
        expect(stats.durationSeconds, equals(24.0));
      },
    );

    test('weekly keeps all photos up to 12 and uses 24s duration', () {
      final List<Workout> weekWorkouts = <Workout>[
        _makeWorkout(
          id: 'wk-1',
          date: DateTime(2026, 12, 8),
          muscle: MuscleGroup.chest,
          exerciseName: 'Bench Press',
          weight: 80,
          reps: 8,
          images: const <String>['/fake/p1.jpg', '/fake/p2.jpg'],
        ),
        _makeWorkout(
          id: 'wk-2',
          date: DateTime(2026, 12, 10),
          muscle: MuscleGroup.back,
          exerciseName: 'Pull Up',
          weight: 60,
          reps: 10,
          images: const <String>['/fake/p3.jpg', '/fake/p4.jpg'],
        ),
      ];

      final WrappedStats stats = WrappedStats.fromWorkouts(
        period: WrappedPeriod.weekly,
        periodTitle: 'WEEKLY WRAPPED',
        periodSubtitle: 'DEC 8 - DEC 14, 2026',
        workouts: weekWorkouts,
        weightUnit: 'kg',
        fileExistsOverride: (_) => true,
      );

      expect(stats.photoPaths, hasLength(4));
      expect(stats.durationSeconds, equals(24.0));
      expect(stats.busiestHighlight, contains('Your strongest day was'));
    });

    test(
      'resolves real relative workout photo filenames inside workout_images/ '
      'and falls back to basename for stale absolute iOS sandbox paths',
      () {
        final Directory imageDir = Directory('${tempDir.path}/workout_images')
          ..createSync(recursive: true);
        final File realPhoto = File('${imageDir.path}/1765432100000.jpg')
          ..writeAsBytesSync(<int>[0xFF, 0xD8, 0xFF, 0xD9]);
        final File migratedPhoto = File('${imageDir.path}/1765432200000.jpg')
          ..writeAsBytesSync(<int>[0xFF, 0xD8, 0xFF, 0xD9]);

        const String staleIosPath =
            '/var/mobile/Containers/Data/Application/OLD-UUID/Documents/'
            'workout_images/1765432200000.jpg';
        final List<Workout> workouts = <Workout>[
          _makeWorkout(
            id: 'real-1',
            date: DateTime(2026, 12, 10),
            muscle: MuscleGroup.chest,
            exerciseName: 'Bench Press',
            weight: 90,
            reps: 8,
            images: const <String>[
              '1765432100000.jpg',
              staleIosPath,
              'missing_file.jpg',
            ],
          ),
        ];

        final WrappedStats stats = WrappedStats.fromWorkouts(
          period: WrappedPeriod.yearly,
          periodTitle: '2026 WRAPPED',
          periodSubtitle: '2026 YEAR IN REVIEW',
          workouts: workouts,
          weightUnit: 'kg',
          imageBaseDir: imageDir.path,
        );

        expect(
          stats.photoPaths,
          equals(<String>[realPhoto.path, migratedPhoto.path]),
        );
      },
    );
  });

  group('WrappedReelView & Summary modal integration', () {
    late Directory tempDir;

    setUpAll(() async {
      tempDir = await setUpTestEnvironment();
    });

    setUp(resetTestSignals);

    tearDownAll(() async {
      await tearDownTestEnvironment(tempDir);
    });

    testWidgets(
      'WrappedReelView renders all 6 segments (Intro, 4 slides incl. Top 3 '
      'muscles & BodyAtlas, Outro) cleanly without overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(420, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final List<Workout> workouts = <Workout>[
          _makeWorkout(
            id: 'r-1',
            date: DateTime(2026, 10, 5),
            muscle: MuscleGroup.chest,
            exerciseName: 'Bench Press',
            weight: 100,
            reps: 10,
            includeCardio: true,
          ),
          _makeWorkout(
            id: 'r-2',
            date: DateTime(2026, 10, 7),
            muscle: MuscleGroup.back,
            exerciseName: 'Bent Over Row',
            weight: 80,
            reps: 10,
          ),
          _makeWorkout(
            id: 'r-3',
            date: DateTime(2026, 10, 9),
            muscle: MuscleGroup.legs,
            exerciseName: 'Back Squat',
            weight: 110,
            reps: 5,
          ),
        ];

        final WrappedStats stats = WrappedStats.fromWorkouts(
          period: WrappedPeriod.yearly,
          periodTitle: '2026 WRAPPED',
          periodSubtitle: '2026 YEAR IN REVIEW',
          workouts: workouts,
          weightUnit: 'kg',
        );

        Future<void> pumpAt(double progress) async {
          await tester.pumpWidget(
            wrapTestApp(
              Scaffold(
                body: Center(
                  child: WrappedReelView(stats: stats, progress: progress),
                ),
              ),
            ),
          );
          await tester.pump();
        }

        // 1. Intro (0.5s / 24s)
        await pumpAt(0.02);
        expect(find.text('GYMPLY.'), findsOneWidget);
        expect(find.text('2026 WRAPPED'), findsOneWidget);

        // 2. Slide 1 — Consistency (~4s / 24s)
        await pumpAt(0.18);
        expect(find.text('You showed up.'), findsOneWidget);

        // 3. Slide 2 — Volume & Peak (~10s / 24s)
        await pumpAt(0.42);
        expect(find.text('Total weight moved.'), findsOneWidget);
        expect(find.text('BIGGEST SESSION'), findsOneWidget);

        // 4. Slide 3 — Muscle Focus with BodyAtlas + Top 3 (#1, #2, #3)
        await pumpAt(0.65);
        expect(
          find.byType(atlas.BodyAtlasView<atlas.MuscleInfo>),
          findsNWidgets(2),
        );
        expect(find.text('TOP MUSCLE GROUPS'), findsOneWidget);
        expect(find.text('#1'), findsOneWidget);
        expect(find.text('#2'), findsOneWidget);
        expect(find.text('#3'), findsOneWidget);

        // 5. Slide 4 — Favorites & PRs (~20s / 24s)
        await pumpAt(0.85);
        expect(find.text('Your go-to exercises.'), findsOneWidget);
        expect(find.text('Bench Press'), findsOneWidget);
        expect(find.text('FAVORITE GEAR'), findsOneWidget);
        expect(find.text('Barbell'), findsOneWidget);

        // 6. Outro (23.5s / 24s)
        await pumpAt(0.98);
        expect(find.text('LIFT. LOG. LOAD.'), findsOneWidget);
        expect(find.text('gymply.org'), findsOneWidget);
      },
    );

    testWidgets(
      'YearlySummaryModal displays CREATE WRAPPED button and opens '
      'WrappedModal',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(440, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        sWorkoutHistory.value = <Workout>[
          _makeWorkout(
            id: 'ys-1',
            date: DateTime(2026, 12, 10),
            muscle: MuscleGroup.chest,
            exerciseName: 'Bench Press',
            weight: 90,
            reps: 8,
          ),
        ];

        await tester.pumpWidget(
          wrapTestApp(const Scaffold(body: YearlySummaryModal(year: 2026))),
        );
        await tester.pump(const Duration(seconds: 2));

        final Finder button = find.text('CREATE WRAPPED');
        await tester.scrollUntilVisible(button, 300);
        expect(button, findsOneWidget);

        await tester.tap(button);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(WrappedModal), findsOneWidget);
        expect(find.byKey(WrappedModal.shareVideoButtonKey), findsOneWidget);
      },
    );
  });
}
