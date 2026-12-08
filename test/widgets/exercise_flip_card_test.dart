import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymply/data/exercise_anatomy_data.dart';
import 'package:gymply/models/exercise_anatomy_model.dart';
import 'package:gymply/widgets/exerciseflip_card.dart';
import 'package:material_ui/material_ui.dart';

import '../test_helpers.dart';

void main() {
  group('Offline exercise anatomy map & WebP muscle assets', () {
    test('every DetailedMuscle enum entry points to an existing WebP file', () {
      for (final DetailedMuscle muscle in DetailedMuscle.values) {
        expect(
          muscle.assetPath.endsWith('.webp'),
          isTrue,
          reason: '${muscle.name} should use WebP format',
        );
        expect(
          File(muscle.assetPath).existsSync(),
          isTrue,
          reason: 'Missing asset for ${muscle.name}: ${muscle.assetPath}',
        );
      }
    });

    test(
      'covers 100% of bundled exercise images with 0–3 unique synergists',
      () {
        final Directory exercisesDir = Directory('assets/images/exercises');
        final List<File> files = exercisesDir
            .listSync()
            .whereType<File>()
            .where((File f) => f.path.endsWith('.webp'))
            .toList();

        expect(files, isNotEmpty);

        for (final File file in files) {
          final String fileName = file.uri.pathSegments.last;
          final List<String> parts = fileName.split('-');
          if (parts.length < 4) continue;
          final int id = int.parse(parts.first);

          final ExerciseAnatomy? anatomy = kExerciseAnatomyMap[id];
          expect(
            anatomy,
            isNotNull,
            reason: 'Missing anatomy mapping for exercise $fileName (ID $id)',
          );
          expect(anatomy!.synergists.length, inInclusiveRange(0, 3));
          expect(anatomy.synergists, isNot(contains(anatomy.target)));
          expect(
            anatomy.synergists.toSet().length,
            equals(anatomy.synergists.length),
          );
        }

        // Spot-check classic compound & pure isolation mappings.
        final ExerciseAnatomy benchPress = getExerciseAnatomy(251101);
        expect(benchPress.target, equals(DetailedMuscle.pectoralisSternal));
        expect(
          benchPress.synergists,
          containsAll(<DetailedMuscle>[
            DetailedMuscle.deltoidsFront,
            DetailedMuscle.pectoralisClavicular,
            DetailedMuscle.triceps,
          ]),
        );

        final ExerciseAnatomy tricepsExt = getExerciseAnatomy(561101);
        expect(tricepsExt.target, equals(DetailedMuscle.triceps));
        expect(tricepsExt.synergists, isEmpty);
      },
    );
  });

  group('ExerciseFlipCard widget', () {
    late Directory tempDir;

    setUpAll(() async {
      tempDir = await setUpTestEnvironment();
    });

    tearDownAll(() async {
      await tearDownTestEnvironment(tempDir);
    });

    testWidgets(
      'flips ONLY on bottom-right button tap, keeps fixed height, and renders '
      'target + 3 synergists without overflow on narrow phones',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const Key moreKey = ValueKey<String>('topRightMore');
        await tester.pumpWidget(
          wrapTestApp(
            const Padding(
              padding: EdgeInsets.all(16),
              child: ExerciseFlipCard(
                exerciseId: 251101,
                imagePath:
                    'assets/images/exercises/00251101-Chest-Barbell-Bench-Press.webp',
                bodyPart: 'Chest',
                equipment: 'Barbell',
                exerciseType: 'Strength',
                topRightAction: Icon(Icons.more_vert, key: moreKey),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Size frontSize = tester.getSize(find.byType(ExerciseFlipCard));
        expect(frontSize.height, equals(270));
        expect(find.byKey(moreKey), findsOneWidget);
        expect(find.text('TARGET'), findsNothing);

        // Tapping the center of the card must NOT flip it.
        await tester.tap(find.byType(ExerciseFlipCard));
        await tester.pumpAndSettle();
        expect(find.text('TARGET'), findsNothing);

        // Tapping the bottom-right flip button flips cleanly to the back.
        await tester.tap(find.byKey(ExerciseFlipCard.flipButtonKey));
        await tester.pumpAndSettle();

        final Size backSize = tester.getSize(find.byType(ExerciseFlipCard));
        expect(backSize.height, equals(frontSize.height));
        expect(find.text('Chest  •  Barbell  •  Strength'), findsOneWidget);
        expect(find.text('TARGET'), findsOneWidget);
        expect(find.text('SYNERGISTS'), findsOneWidget);
        expect(find.text('Pectoralis Sternal'), findsOneWidget);
        expect(find.text('Deltoid Anterior'), findsOneWidget);
        expect(find.text('Pectoralis Clavicular'), findsOneWidget);
        expect(find.text('Triceps Brachii'), findsOneWidget);

        // Tapping the flip button again returns to the front face.
        await tester.tap(find.byKey(ExerciseFlipCard.flipButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('TARGET'), findsNothing);
        expect(find.byKey(moreKey), findsOneWidget);
      },
    );

    testWidgets(
      'displays graceful isolation note when an exercise has 0 synergists',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrapTestApp(
            const Padding(
              padding: EdgeInsets.all(16),
              child: ExerciseFlipCard(
                exerciseId: 561101,
                imagePath:
                    'assets/images/exercises/00561101-Triceps-Barbell-'
                    'Lying-Close-Grip-Triceps-Extension.webp',
                bodyPart: 'Triceps',
                equipment: 'Barbell',
                exerciseType: 'Strength',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(ExerciseFlipCard.flipButtonKey));
        await tester.pumpAndSettle();

        expect(find.text('TARGET'), findsOneWidget);
        expect(find.text('Triceps Brachii'), findsOneWidget);
        expect(find.textContaining('Isolation focus'), findsOneWidget);
      },
    );
  });
}
