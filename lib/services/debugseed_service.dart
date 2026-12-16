import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/models/exercise_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/stretch_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/services/hive_service.dart';
import 'package:gymply/services/image_service.dart';
import 'package:gymply/services/toast_service.dart';
import 'package:gymply/signals/workouthistory_signal.dart';
import 'package:path/path.dart' as p;

/// Debug-only helper that populates 2026 with realistic mock workouts and
/// local photo files so Weekly, Monthly, and Yearly Wrapped reels (including
/// falling photo stacks, BodyAtlas shading, PRs, and MP4 export) can be tested
/// effortlessly without touching production builds.
///
/// Every entry point short-circuits immediately when `kDebugMode` is `false`.
class DebugSeedService {
  static const String _mockIdPrefix = 'debug_mock_2026_';

  static const List<String> _sampleAssetPaths = <String>[
    'assets/images/exercises/00251101-Chest-Barbell-Bench-Press.webp',
    'assets/images/exercises/00271101-Back-Barbell-Bent-Over-Row.webp',
    'assets/images/exercises/00431101-Legs-Barbell-Full-Squat.webp',
    'assets/images/exercises/00471101-Chest-Barbell-Incline-Bench-Press.webp',
    'assets/images/exercises/00321101-Back-Barbell-Deadlift.webp',
    'assets/images/exercises/00911101-Shoulders-Barbell-Seated-Overhead-Press.webp',
    'assets/images/exercises/00311101-Biceps-Barbell-Curl.webp',
    'assets/images/exercises/00601101-Triceps-Barbell-Lying-Triceps-Extension-Skull-Crusher.webp',
    'assets/images/exercises/10601101-Legs-Barbell-Hip-Thrust.webp',
    'assets/images/exercises/00851101-Legs-Barbell-Romanian-Deadlift.webp',
    'assets/images/exercises/01081101-Legs-Barbell-Standing-Leg-Calf-Raise.webp',
    'assets/images/exercises/11601101-Cardio-Bodyweight-Burpee-Cardio.webp',
  ];

  /// Copies a handful of bundled exercise assets into `workout_images/` and
  /// returns their relative filenames — matching how real user photos are
  /// persisted by [ImageService.pickAndSaveImage].
  Future<List<String>> _materializeMockPhotos() async {
    final String? imageDir = await imageService.getImageDirectoryPath();
    if (imageDir == null) return const <String>[];

    final List<String> filenames = <String>[];
    for (int i = 0; i < _sampleAssetPaths.length; i++) {
      final String fileName = 'debug_mock_$i.webp';
      final File target = File(p.join(imageDir, fileName));
      if (!target.existsSync()) {
        final ByteData data = await rootBundle.load(_sampleAssetPaths[i]);
        await target.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
      }
      filenames.add(fileName);
    }
    return filenames;
  }

  /// Seeds ~50 realistic 2026 workouts across Jan–Dec 2026 (peaking in October,
  /// plus 4 workouts in the Dec 8–14 week so Weekly, Monthly, and Yearly
  /// Wrapped all look rich immediately).
  Future<void> seedMock2026Data() async {
    if (!kDebugMode) return;

    final List<String> photos = await _materializeMockPhotos();

    // Dates distributed across 2026; October is intentionally the busiest
    // month (9 sessions), and Dec 8–13 gives a full active test week.
    final List<DateTime> dates = <DateTime>[
      // Jan–Sep (3–4 sessions per month)
      DateTime(2026, 1, 5, 18),
      DateTime(2026, 1, 12, 18),
      DateTime(2026, 1, 20, 18),
      DateTime(2026, 1, 28, 18),
      DateTime(2026, 2, 4, 18),
      DateTime(2026, 2, 13, 18),
      DateTime(2026, 2, 22, 18),
      DateTime(2026, 3, 3, 18),
      DateTime(2026, 3, 11, 18),
      DateTime(2026, 3, 19, 18),
      DateTime(2026, 3, 27, 18),
      DateTime(2026, 4, 6, 18),
      DateTime(2026, 4, 15, 18),
      DateTime(2026, 4, 24, 18),
      DateTime(2026, 5, 2, 18),
      DateTime(2026, 5, 10, 18),
      DateTime(2026, 5, 18, 18),
      DateTime(2026, 5, 26, 18),
      DateTime(2026, 6, 4, 18),
      DateTime(2026, 6, 14, 18),
      DateTime(2026, 6, 25, 18),
      DateTime(2026, 7, 5, 18),
      DateTime(2026, 7, 15, 18),
      DateTime(2026, 7, 26, 18),
      DateTime(2026, 8, 3, 18),
      DateTime(2026, 8, 12, 18),
      DateTime(2026, 8, 21, 18),
      DateTime(2026, 8, 30, 18),
      DateTime(2026, 9, 6, 18),
      DateTime(2026, 9, 14, 18),
      DateTime(2026, 9, 23, 18),
      // October (busiest month — 9 sessions!)
      DateTime(2026, 10, 2, 18),
      DateTime(2026, 10, 5, 18),
      DateTime(2026, 10, 8, 18),
      DateTime(2026, 10, 11, 18),
      DateTime(2026, 10, 14, 18),
      DateTime(2026, 10, 18, 18),
      DateTime(2026, 10, 21, 18),
      DateTime(2026, 10, 25, 18),
      DateTime(2026, 10, 29, 18),
      // November (4 sessions)
      DateTime(2026, 11, 4, 18),
      DateTime(2026, 11, 12, 18),
      DateTime(2026, 11, 20, 18),
      DateTime(2026, 11, 28, 18),
      // December (6 sessions, including 4 in Dec 8–13 week)
      DateTime(2026, 12, 2, 18),
      DateTime(2026, 12, 5, 18),
      DateTime(2026, 12, 8, 18),
      DateTime(2026, 12, 10, 18),
      DateTime(2026, 12, 12, 18),
      DateTime(2026, 12, 13, 18),
    ];

    for (int i = 0; i < dates.length; i++) {
      final DateTime date = dates[i];
      // Progressive overload across the year so getWorkoutPRs detects real PRs.
      final double progressBonus = (i / dates.length) * 25.0;
      final List<String> sessionPhotos = photos.isEmpty
          ? const <String>[]
          : <String>[
              photos[i % photos.length],
              if (i.isEven) photos[(i + 3) % photos.length],
            ];

      final Workout workout = _buildMockSession(
        index: i,
        date: date,
        progressBonus: progressBonus,
        photos: sessionPhotos,
      );

      // Do not overwrite a user's real workout if one already exists on this
      // date.
      final Workout? existing = hiveService.workoutBox.get(workout.dateKey);
      if (existing != null && !existing.id.startsWith(_mockIdPrefix)) {
        continue;
      }
      await hiveService.workoutBox.put(workout.dateKey, workout);
    }

    sWorkoutHistory.value = hiveService.workoutBox.values.toList();
    ToastService.showSuccess(
      title: '2026 Mock Data Ready',
      subtitle: 'Open Statistics → Month → Weekly / Monthly / Yearly Wrapped.',
    );
  }

  /// Removes only mock workouts created by [seedMock2026Data] plus temporary
  /// local mock photos, leaving any real user workouts untouched.
  Future<void> clearMock2026Data() async {
    if (!kDebugMode) return;

    final List<dynamic> keysToDelete = <dynamic>[];
    for (final dynamic key in hiveService.workoutBox.keys) {
      final Workout? w = hiveService.workoutBox.get(key);
      if (w != null && w.id.startsWith(_mockIdPrefix)) {
        keysToDelete.add(key);
      }
    }
    if (keysToDelete.isNotEmpty) {
      await hiveService.workoutBox.deleteAll(keysToDelete);
    }

    final String? imageDir = await imageService.getImageDirectoryPath();
    if (imageDir != null) {
      for (int i = 0; i < _sampleAssetPaths.length; i++) {
        final File target = File(p.join(imageDir, 'debug_mock_$i.webp'));
        if (target.existsSync()) {
          target.deleteSync();
        }
      }
    }

    sWorkoutHistory.value = hiveService.workoutBox.values.toList();
    ToastService.showSuccess(
      title: 'Mock Data Cleared',
      subtitle: 'Removed ${keysToDelete.length} mock 2026 workouts.',
    );
  }

  Workout _buildMockSession({
    required int index,
    required DateTime date,
    required double progressBonus,
    required List<String> photos,
  }) {
    // Weighted split so BodyAtlas shows vivid intensity shading:
    // #1 Chest (most frequent), #2 Back, #3 Legs, plus lighter Shoulders,
    // Biceps, Triceps, Abs — and Forearms intentionally skipped!
    final int pattern = index % 6;
    final List<WorkoutExercise> exercises = <WorkoutExercise>[];
    final String title;

    if (pattern == 0 || pattern == 3) {
      title = 'Push Day';
      final double benchWeight = (75 + progressBonus).roundToDouble();
      exercises.addAll(<WorkoutExercise>[
        StrengthExercise(
          id: 251101,
          exerciseName: 'Bench Press',
          imagePath: _sampleAssetPaths[0],
          muscleGroup: MuscleGroup.chest,
          equipment: Equipment.barbell,
          sets: <StrengthSet>[
            StrengthSet(weight: benchWeight, reps: 10),
            StrengthSet(weight: benchWeight + 5, reps: 8),
            StrengthSet(weight: benchWeight + 10, reps: 6),
          ],
        ),
        StrengthExercise(
          id: 471101,
          exerciseName: 'Incline Bench Press',
          imagePath: _sampleAssetPaths[3],
          muscleGroup: MuscleGroup.chest,
          equipment: Equipment.barbell,
          sets: <StrengthSet>[
            StrengthSet(weight: benchWeight - 10, reps: 10),
            StrengthSet(weight: benchWeight - 5, reps: 8),
          ],
        ),
        StrengthExercise(
          id: 911101,
          exerciseName: 'Seated Overhead Press',
          imagePath: _sampleAssetPaths[5],
          muscleGroup: MuscleGroup.shoulders,
          equipment: Equipment.barbell,
          sets: <StrengthSet>[
            StrengthSet(
              weight: (45 + progressBonus * 0.5).roundToDouble(),
              reps: 8,
            ),
            StrengthSet(
              weight: (45 + progressBonus * 0.5).roundToDouble(),
              reps: 8,
            ),
          ],
        ),
        if (pattern == 0)
          StrengthExercise(
            id: 601101,
            exerciseName: 'Skull Crusher',
            imagePath: _sampleAssetPaths[7],
            muscleGroup: MuscleGroup.triceps,
            equipment: Equipment.barbell,
            sets: const <StrengthSet>[
              StrengthSet(weight: 30, reps: 12),
              StrengthSet(weight: 30, reps: 12),
            ],
          ),
      ]);
    } else if (pattern == 1 || pattern == 4) {
      title = 'Pull Day';
      final double rowWeight = (65 + progressBonus).roundToDouble();
      exercises.addAll(<WorkoutExercise>[
        StrengthExercise(
          id: 271101,
          exerciseName: 'Bent Over Row',
          imagePath: _sampleAssetPaths[1],
          muscleGroup: MuscleGroup.back,
          equipment: Equipment.barbell,
          sets: <StrengthSet>[
            StrengthSet(weight: rowWeight, reps: 10),
            StrengthSet(weight: rowWeight + 5, reps: 8),
            StrengthSet(weight: rowWeight + 5, reps: 8),
          ],
        ),
        StrengthExercise(
          id: 321101,
          exerciseName: 'Deadlift',
          imagePath: _sampleAssetPaths[4],
          muscleGroup: MuscleGroup.back,
          equipment: Equipment.barbell,
          sets: <StrengthSet>[
            StrengthSet(weight: (100 + progressBonus).roundToDouble(), reps: 5),
            StrengthSet(weight: (110 + progressBonus).roundToDouble(), reps: 5),
          ],
        ),
        StrengthExercise(
          id: 311101,
          exerciseName: 'Dumbbell Curl',
          imagePath: _sampleAssetPaths[6],
          muscleGroup: MuscleGroup.biceps,
          equipment: Equipment.dumbbell,
          sets: const <StrengthSet>[
            StrengthSet(weight: 16, reps: 10),
            StrengthSet(weight: 16, reps: 10),
          ],
        ),
      ]);
    } else {
      title = 'Leg Day';
      final double squatWeight = (85 + progressBonus).roundToDouble();
      exercises.addAll(<WorkoutExercise>[
        StrengthExercise(
          id: 431101,
          exerciseName: 'Full Squat',
          imagePath: _sampleAssetPaths[2],
          muscleGroup: MuscleGroup.legs,
          equipment: Equipment.barbell,
          sets: <StrengthSet>[
            StrengthSet(weight: squatWeight, reps: 8),
            StrengthSet(weight: squatWeight + 5, reps: 8),
            StrengthSet(weight: squatWeight + 10, reps: 6),
          ],
        ),
        StrengthExercise(
          id: 851101,
          exerciseName: 'Romanian Deadlift',
          imagePath: _sampleAssetPaths[9],
          muscleGroup: MuscleGroup.legs,
          equipment: Equipment.barbell,
          sets: <StrengthSet>[
            StrengthSet(weight: squatWeight - 10, reps: 10),
            StrengthSet(weight: squatWeight - 10, reps: 10),
          ],
        ),
      ]);
    }

    // Add Cardio & Stretch periodically so Slide 2 showcases those totals too.
    if (index % 3 == 0) {
      exercises.add(
        CardioExercise(
          id: 11601101,
          exerciseName: 'Burpee Cardio',
          imagePath: _sampleAssetPaths[11],
          equipment: Equipment.bodyweight,
          sets: const <CardioSet>[
            CardioSet(
              cardioDuration: Duration(minutes: 15),
              restDuration: Duration(minutes: 2),
              totalDuration: Duration(minutes: 17),
              distance: 2.5,
            ),
          ],
        ),
      );
    }
    if (index % 4 == 0) {
      exercises.add(
        StretchExercise(
          id: 6901101,
          exerciseName: 'Mobility Cooldown',
          imagePath: _sampleAssetPaths[10],
          sets: const <StretchSet>[
            StretchSet(
              stretchDuration: Duration(minutes: 8),
              restDuration: Duration.zero,
              totalDuration: Duration(minutes: 8),
            ),
          ],
        ),
      );
    }

    return Workout(
      id: '$_mockIdPrefix$index',
      title: title,
      dateTime: date,
      totalDuration: 3000 + (index % 4) * 450,
      exercises: exercises,
      imagePaths: photos,
    );
  }
}

/// Global debug-only seed service instance.
final DebugSeedService debugSeedService = DebugSeedService();
