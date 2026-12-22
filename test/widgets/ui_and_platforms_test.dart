import 'dart:io';
import 'dart:ui';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymply/modals/appsettings_modal.dart';
import 'package:gymply/modals/cloudsync_modal.dart';
import 'package:gymply/modals/donation_modal.dart';
import 'package:gymply/modals/menu_modal.dart';
import 'package:gymply/modals/saveworkout_modal.dart';
import 'package:gymply/modals/sharetosocials_modal.dart';
import 'package:gymply/models/cardio_model.dart';
import 'package:gymply/models/exercise_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/stretch_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/screens/home_screen.dart';
import 'package:gymply/screens/onboarding_screen.dart';
import 'package:gymply/services/build_config.dart';
import 'package:gymply/services/cloudsync_service.dart';
import 'package:gymply/services/display_service.dart';
import 'package:gymply/services/donation_service.dart';
import 'package:gymply/services/modal_service.dart';
import 'package:gymply/services/navigation_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/selectedexercise_signal.dart';
import 'package:gymply/theme/flexscheme.dart';
import 'package:gymply/theme/icons.dart';
import 'package:material_ui/material_ui.dart';

import '../test_helpers.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await setUpTestEnvironment();
  });

  setUp(resetTestSignals);

  tearDownAll(() async {
    await tearDownTestEnvironment(tempDir);
  });

  group('Save & Share Workout modals (zero live Nostr posts)', () {
    testWidgets(
      'SaveWorkoutModal accepts title, description, and shows 2 photo slots',
      (WidgetTester tester) async {
        sActiveWorkout.value = Workout(
          id: 'save-test-1',
          title: 'Morning Workout',
          dateTime: DateTime.now(),
          totalDuration: 0,
        );

        await tester.pumpWidget(wrapTestApp(const SaveWorkoutModal()));
        await tester.pumpAndSettle();

        expect(find.text('SAVE WORKOUT'), findsOneWidget);
        expect(find.byIcon(IconUtils.image), findsNWidgets(2));

        // Enter workout title and description.
        final Finder fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Leg Day PR');
        await tester.enterText(fields.at(1), 'Hit a new squat record!');
        await tester.pump();

        expect(find.text('Leg Day PR'), findsOneWidget);
        expect(find.text('Hit a new squat record!'), findsOneWidget);
      },
    );

    testWidgets(
      'ShareToSocialsModal displays workout stats and gates Nostr feed switch '
      'on nsec without publishing',
      (WidgetTester tester) async {
        final Workout completedWorkout = Workout(
          id: 'share-test-1',
          title: 'Push Day',
          dateTime: DateTime.now(),
          totalDuration: 2700,
          notes: 'Great pump today!',
          exercises: <WorkoutExercise>[
            StrengthExercise(
              id: 101,
              exerciseName: 'Bench Press',
              imagePath:
                  'assets/images/exercises/101-Chest-Barbell-Bench-Press.webp',
              muscleGroup: MuscleGroup.chest,
              equipment: Equipment.barbell,
              sets: const <StrengthSet>[
                StrengthSet(weight: 80, reps: 10),
                StrengthSet(weight: 90, reps: 5),
              ],
            ),
          ],
        );

        // 1. Logged out of Nostr -> no "Post to GYMPLY feed" switch.
        nostrService.sNsec.value = false;
        await tester.pumpWidget(
          wrapTestApp(ShareToSocialsModal(workout: completedWorkout)),
        );
        await tester.pumpAndSettle();

        expect(find.text('SHARE WORKOUT'), findsNWidgets(2));
        expect(find.text('1250'), findsOneWidget); // 80*10 + 90*5
        expect(find.text('2'), findsOneWidget); // 2 sets
        expect(find.text('Great pump today!'), findsOneWidget);
        expect(find.text('Post to GYMPLY feed'), findsNothing);

        // 2. Logged in with nsec -> switch appears, defaults OFF, can toggle
        //    without making any network call (we do not press SHARE).
        nostrService.sNsec.value = true;
        await tester.pumpAndSettle();

        final Finder nostrSwitch = find.widgetWithText(
          SwitchListTile,
          'Post to GYMPLY feed',
        );
        expect(nostrSwitch, findsOneWidget);
        expect(tester.widget<SwitchListTile>(nostrSwitch).value, isFalse);

        await tester.ensureVisible(nostrSwitch);
        await tester.tap(nostrSwitch);
        await tester.pumpAndSettle();

        expect(tester.widget<SwitchListTile>(nostrSwitch).value, isTrue);
      },
    );
  });

  group('AppSettingsModal: Free vs. Supporter themes & fonts', () {
    testWidgets('free user sees 3 free colors/fonts and can switch them', (
      WidgetTester tester,
    ) async {
      donationService.sIsSupporter.value = false;

      await tester.pumpWidget(wrapTestApp(const AppSettingsModal()));
      await tester.pumpAndSettle();

      expect(find.text('Orange'), findsOneWidget);
      expect(find.text('Purple'), findsOneWidget);
      expect(find.text('Pink'), findsOneWidget);
      expect(find.text('Teko'), findsOneWidget);
      expect(find.text('Kanit'), findsOneWidget);
      expect(find.text('Bebas'), findsOneWidget);
      expect(
        find.text(
          kIsGithubRelease
              ? 'Support GYMPLY. on GitHub'
              : 'Become a GYMPLY supporter',
        ),
        findsOneWidget,
      );

      // Switching to a free color updates the active FlexScheme signal.
      await tester.ensureVisible(find.text('Purple'));
      await tester.runAsync(() async {
        await tester.tap(find.text('Purple'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(sFlexScheme.value, equals(FlexScheme.greyLaw));
    });

    testWidgets('supporter sees 50+ Themes & Fonts tiles instead of upsell', (
      WidgetTester tester,
    ) async {
      donationService.sIsSupporter.value = true;

      await tester.pumpWidget(wrapTestApp(const AppSettingsModal()));
      await tester.pumpAndSettle();

      expect(find.text('Thank you for supporting GYMPLY.'), findsOneWidget);
      expect(find.text('Themes'), findsOneWidget);
      expect(find.text('Fonts'), findsOneWidget);
      expect(find.text('Become a GYMPLY supporter'), findsNothing);
    });
  });

  group('Platform build mode checks (Store vs. GitHub APK)', () {
    testWidgets('DonationModal & MenuModal match active build flavor', (
      WidgetTester tester,
    ) async {
      donationService.sIsSupporter.value = false;
      donationService.sIsEntitlementVerified.value = true;

      await tester.pumpWidget(wrapTestApp(const DonationModal()));
      await tester.pumpAndSettle();

      if (kIsGithubRelease) {
        // Standalone GitHub APK: GitHub Sponsors + honor-system unlock,
        // NO Play Billing / Restore Purchases, NO Cloud Sync.
        expect(cloudSyncService.isPlatformSupported, isFalse);
        expect(find.text('SUPPORT VIA GITHUB SPONSORS'), findsOneWidget);
        expect(
          find.text("I'VE SPONSORED — UNLOCK THEMES & FONTS"),
          findsOneWidget,
        );
        expect(find.text('RESTORE PURCHASES'), findsNothing);

        // Tapping honor-system unlock activates supporter status.
        final Finder unlockBtn = find.text(
          "I'VE SPONSORED — UNLOCK THEMES & FONTS",
        );
        await tester.ensureVisible(unlockBtn);
        await tester.runAsync(() async {
          await tester.tap(unlockBtn);
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();
        expect(donationService.sIsSupporter.value, isTrue);

        // MenuModal now shows GitHub Sponsor and keeps Cloud Sync hidden.
        await tester.pumpWidget(wrapTestApp(const MenuModal()));
        await tester.pumpAndSettle();
        expect(find.text('GitHub Sponsor'), findsOneWidget);
        expect(find.textContaining('Cloud Sync'), findsNothing);
      } else {
        // Store build (Play Store / App Store): NEVER mentions GitHub
        // Sponsors; shows Supporter perks and Restore Purchases.
        expect(
          find.text('You get: 50+ Themes, 50+ Fonts & Auto Cloud Sync!'),
          findsOneWidget,
        );
        expect(find.text('RESTORE PURCHASES'), findsOneWidget);
        expect(find.textContaining('GITHUB SPONSORS'), findsNothing);
      }
    });

    testWidgets('CloudSyncModal gates access on verified Supporter status', (
      WidgetTester tester,
    ) async {
      // Free user sees Supporter Perk upsell.
      donationService.sIsSupporter.value = false;
      donationService.sIsEntitlementVerified.value = true;
      await tester.pumpWidget(wrapTestApp(const CloudSyncModal()));
      await tester.pumpAndSettle();

      expect(find.text('Supporter Perk'), findsOneWidget);
      expect(find.text('BECOME A SUPPORTER / RESTORE'), findsOneWidget);

      // Verified connected Supporter sees DISABLE & SYNC NOW controls.
      donationService.sIsSupporter.value = true;
      cloudSyncService.sIsEnabled.value = true;
      cloudSyncService.sIsConnected.value = true;
      await tester.pumpAndSettle();

      expect(find.text('DISABLE'), findsOneWidget);
      expect(find.text('SYNC NOW'), findsOneWidget);
    });
  });

  group('HomeScreen stop-button sync spinner (Phone & Tablet/PWA layouts)', () {
    for (final (String label, Size viewportSize) in <(String, Size)>[
      ('Phone portrait', const Size(390, 844)),
      ('Tablet / PWA landscape', const Size(1024, 768)),
    ]) {
      testWidgets(
        'toggles stop icon to circular spinner on $label without blocking taps',
        (WidgetTester tester) async {
          tester.view.physicalSize = viewportSize;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          cloudSyncService.sShowSyncSpinner.value = false;
          await tester.pumpWidget(wrapTestApp(const HomeScreen()));
          await tester.pumpAndSettle();

          final Finder stopFab = find.byWidgetPredicate(
            (Widget w) => w is FloatingActionButton && w.heroTag == 'saveFAB',
          );
          expect(stopFab, findsOneWidget);
          expect(
            find.descendant(of: stopFab, matching: find.byIcon(IconUtils.stop)),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: stopFab,
              matching: find.byType(CircularProgressIndicator),
            ),
            findsNothing,
          );

          // Simulate background Cloud Sync turning on the spinner.
          cloudSyncService.sShowSyncSpinner.value = true;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(
            find.descendant(
              of: stopFab,
              matching: find.byType(CircularProgressIndicator),
            ),
            findsOneWidget,
          );
          // FAB remains interactive while spinner is shown.
          expect(
            tester.widget<FloatingActionButton>(stopFab).onPressed,
            isNotNull,
          );

          // Spinner finishes -> stop icon returns smoothly.
          cloudSyncService.sShowSyncSpinner.value = false;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(
            find.descendant(of: stopFab, matching: find.byIcon(IconUtils.stop)),
            findsOneWidget,
          );
        },
      );
    }
  });

  group('Foldable layouts (iPhone Duo & Samsung Fold 8)', () {
    testWidgets(
      'switches live between phone cover screen and split-pane unfolded '
      'layout in portrait without overflow',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        // 1. Folded front cover screen (360 x 840) -> Phone layout.
        tester.view.physicalSize = const Size(360, 840);
        await tester.pumpWidget(wrapTestApp(const HomeScreen()));
        await tester.pumpAndSettle();

        expect(find.byType(VerticalDivider), findsNothing);

        // 2. Unfold into iPhone Duo portrait (669 x 951, width < height but
        //    width >= 600) -> Split-pane tablet layout with zero overflow.
        tester.view.physicalSize = const Size(669, 951);
        await tester.pumpAndSettle();

        expect(find.byType(VerticalDivider), findsOneWidget);

        // 3. Samsung Fold 8 portrait (924 x 1224) -> Split-pane tablet layout.
        tester.view.physicalSize = const Size(924, 1224);
        await tester.pumpAndSettle();

        expect(find.byType(VerticalDivider), findsOneWidget);

        // 4. Fold back shut to front screen (360 x 840) -> Phone layout.
        tester.view.physicalSize = const Size(360, 840);
        await tester.pumpAndSettle();

        expect(find.byType(VerticalDivider), findsNothing);
      },
    );

    testWidgets(
      'renders Statistics, Workout (with superset), and Exercise tabs with '
      'zero RenderFlex overflow across all foldable portrait & landscape sizes',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        // Populate a realistic workout containing a 2-exercise superset with
        // logged strength sets so Workout and Exercise tabs render rich
        // content (starting on Tab 1 and staying on Tabs 1 & 2 while populated
        // avoids flutter_body_atlas spawning a worker isolate in FakeAsync).
        final StrengthExercise bench = StrengthExercise(
          id: 1001,
          exerciseName: 'Bench Press',
          muscleGroup: MuscleGroup.chest,
          equipment: Equipment.barbell,
          imagePath: 'assets/icons/gymplyIcon.png',
          supersetId: 'fold-ss-1',
          sets: const <StrengthSet>[StrengthSet(weight: 100, reps: 8)],
        );
        final StrengthExercise row = StrengthExercise(
          id: 1002,
          exerciseName: 'Bent Over Row',
          muscleGroup: MuscleGroup.back,
          equipment: Equipment.barbell,
          imagePath: 'assets/icons/gymplyIcon.png',
          supersetId: 'fold-ss-1',
          sets: const <StrengthSet>[StrengthSet(weight: 80, reps: 10)],
        );
        sActiveWorkout.value = Workout(
          id: 'fold-workout',
          title: 'Upper Body Push/Pull',
          dateTime: DateTime.now(),
          totalDuration: 3665,
          isRoutine: true,
          exercises: <WorkoutExercise>[bench, row],
        );
        sSelectedExercise.value = bench;

        const List<(String, Size, bool)> viewports = <(String, Size, bool)>[
          ('Fold cover screen', Size(360, 840), false),
          ('Samsung Fold 8 closed (3.25x zoom)', Size(384, 607), false),
          ('Samsung Fold 8 closed (3x default)', Size(416, 657), false),
          ('Tightest 600dp foldable portrait', Size(600, 800), true),
          ('Tightest 800x600 foldable landscape', Size(800, 600), true),
          ('iPhone Duo unfolded portrait', Size(669, 951), true),
          ('iPhone Duo unfolded landscape', Size(951, 669), true),
          ('Samsung Fold 8 unfolded portrait', Size(924, 1224), true),
          ('Samsung Fold 8 unfolded landscape', Size(1224, 924), true),
        ];

        // Start on Workout tab (1) and visit Exercise tab (2) across every
        // foldable portrait & landscape viewport with zero RenderFlex overflow.
        sCurrentTab.value = 1;
        tester.view.physicalSize = viewports.first.$2;
        await tester.pumpWidget(wrapTestApp(const HomeScreen()));
        await tester.pumpAndSettle();

        for (final (String label, Size size, bool expectSplitPane)
            in viewports) {
          tester.view.physicalSize = size;
          await tester.pumpAndSettle();

          expect(
            find.byType(VerticalDivider),
            expectSplitPane ? findsOneWidget : findsNothing,
            reason: 'Layout mismatch on $label ($size)',
          );

          for (final int tabIndex in const <int>[1, 2]) {
            sCurrentTab.value = tabIndex;
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Overflow or exception on $label tab $tabIndex',
            );
          }
        }

        // Verify Statistics tab (0) quarterly heatmap across foldable sizes
        // (including closed Samsung Fold 8 at default 3x and zoomed 3.25x DPI).
        sActiveWorkout.value = Workout(
          id: 'fold-empty',
          title: 'Empty',
          dateTime: DateTime.now(),
          totalDuration: 0,
        );
        sSelectedExercise.value = null;
        await tester.pumpAndSettle();
        sCurrentTab.value = 0;
        for (final Size size in const <Size>[
          Size(384, 607),
          Size(416, 657),
          Size(600, 800),
          Size(669, 951),
          Size(924, 1224),
        ]) {
          tester.view.physicalSize = size;
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'Statistics heatmap overflowed at $size',
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'centers modal bottom sheets horizontally on unfolded Pixel Fold even '
      'when Android reports a center hinge DisplayFeature',
      (WidgetTester tester) async {
        const Size pixelFoldSize = Size(840, 900);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = pixelFoldSize;
        addTearDown(tester.view.reset);

        const DisplayFeature centerHinge = DisplayFeature(
          bounds: Rect.fromLTWH(420, 0, 0, 900),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureFlat,
        );
        const DisplayFeature cameraCutout = DisplayFeature(
          bounds: Rect.fromLTWH(780, 12, 24, 24),
          type: DisplayFeatureType.cutout,
          state: DisplayFeatureState.unknown,
        );

        // Verify cutout is preserved while hinge/fold features are stripped.
        final MediaQueryData normalized =
            DisplayService.normalizeFoldableMediaQuery(
              const MediaQueryData(
                size: pixelFoldSize,
                displayFeatures: <DisplayFeature>[centerHinge, cameraCutout],
              ),
            );
        expect(normalized.displayFeatures, <DisplayFeature>[cameraCutout]);

        // Pump a MaterialApp using DisplayService.wrapFoldableMediaQuery with
        // a simulated Pixel Fold hinge, then open a ModalService bottom sheet.
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: pixelFoldSize,
              displayFeatures: <DisplayFeature>[centerHinge, cameraCutout],
            ),
            child: MaterialApp(
              builder: DisplayService.wrapFoldableMediaQuery,
              home: Scaffold(
                body: Builder(
                  builder: (BuildContext context) {
                    return ElevatedButton(
                      onPressed: () async {
                        await ModalService.showModal(
                          context: context,
                          child: const SizedBox(
                            height: 200,
                            child: Center(child: Text('CENTERED SHEET')),
                          ),
                        );
                      },
                      child: const Text('OPEN'),
                    );
                  },
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('OPEN'));
        await tester.pumpAndSettle();

        final Offset sheetCenter = tester.getCenter(
          find.text('CENTERED SHEET'),
        );
        // Must be centered at x = 420 (half of 840), NOT pinned to left 210!
        expect(sheetCenter.dx, closeTo(420, 1));
      },
    );

    testWidgets(
      'moves BottomAppBar to vertical right rail on closed passport foldables '
      '(iPhone Duo & Samsung Fold 8) with GYMPLY. and Menu -> Stop -> Add',
      (WidgetTester tester) async {
        // Unit-check DisplayService.isPassportCoverScreen classification.
        expect(
          DisplayService.isPassportCoverScreen(
            const Size(393, 852),
            EdgeInsets.zero,
          ),
          isFalse,
          reason: 'Standard iPhone 16 stays on classic bottom bar',
        );
        expect(
          DisplayService.isPassportCoverScreen(
            const Size(375, 667),
            EdgeInsets.zero,
          ),
          isFalse,
          reason: 'iPhone SE stays on classic bottom bar',
        );
        expect(
          DisplayService.isPassportCoverScreen(
            const Size(412, 660),
            EdgeInsets.zero,
          ),
          isTrue,
          reason: 'Samsung Fold 8 (10:16) uses passport right rail',
        );
        expect(
          DisplayService.isPassportCoverScreen(
            const Size(430, 580),
            const EdgeInsets.only(right: 72),
          ),
          isTrue,
          reason: 'Closed iPhone Duo uses passport right rail',
        );
        expect(
          DisplayService.isPassportCoverScreen(
            const Size(669, 951),
            EdgeInsets.zero,
          ),
          isFalse,
          reason: 'Unfolded iPhone Duo uses split-pane tablet layout',
        );

        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        for (final (String label, Size size, FakeViewPadding padding)
            in <(String, Size, FakeViewPadding)>[
              (
                'Closed iPhone Duo',
                const Size(430, 580),
                const FakeViewPadding(right: 72, bottom: 20),
              ),
              (
                'Closed Samsung Fold 8',
                const Size(412, 660),
                const FakeViewPadding(top: 24, bottom: 16),
              ),
            ]) {
          tester.view.physicalSize = size;
          tester.view.padding = padding;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(wrapTestApp(const HomeScreen()));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull, reason: 'Overflow on $label');
          expect(
            find.byType(BottomAppBar),
            findsNothing,
            reason: '$label replaces BottomAppBar with right rail',
          );
          expect(
            find.descendant(
              of: find.byType(RotatedBox),
              matching: find.text('GYMPLY.'),
            ),
            findsOneWidget,
            reason: '$label shows vertical GYMPLY. in the right rail',
          );

          final Offset brandCenter = tester.getCenter(find.text('GYMPLY.'));
          final Offset menuCenter = tester.getCenter(
            find.byWidgetPredicate(
              (Widget w) =>
                  w is FloatingActionButton && w.heroTag == 'menuFAB',
            ),
          );
          final Offset stopCenter = tester.getCenter(
            find.byWidgetPredicate(
              (Widget w) =>
                  w is FloatingActionButton && w.heroTag == 'saveFAB',
            ),
          );
          final Offset addCenter = tester.getCenter(
            find.byWidgetPredicate(
              (Widget w) => w is FloatingActionButton && w.heroTag == 'newFAB',
            ),
          );

          // All right-rail controls share the right column.
          expect(brandCenter.dx, greaterThan(size.width - 80));
          expect(menuCenter.dx, closeTo(brandCenter.dx, 1));
          expect(stopCenter.dx, closeTo(brandCenter.dx, 1));
          expect(addCenter.dx, closeTo(brandCenter.dx, 1));

          // Vertical top-to-bottom order: GYMPLY. -> Menu -> Stop -> Add.
          expect(brandCenter.dy, lessThan(menuCenter.dy));
          expect(menuCenter.dy, lessThan(stopCenter.dy));
          expect(stopCenter.dy, lessThan(addCenter.dy));

          // Verify Cardio and Stretch exercises with rich logged sets also
          // render cleanly without overflow on narrow passport cover screens.
          final CardioExercise cardio = CardioExercise(
            id: 2001,
            exerciseName: 'Treadmill Run',
            equipment: Equipment.machine,
            imagePath: 'assets/icons/gymplyIcon.png',
            sets: const <CardioSet>[
              CardioSet(
                cardioDuration: Duration(minutes: 20),
                restDuration: Duration(minutes: 2),
                totalDuration: Duration(minutes: 22),
                distance: 3.5,
                intensity: 2,
                reps: 10,
              ),
            ],
          );
          final StretchExercise stretch = StretchExercise(
            id: 3001,
            exerciseName: 'Hamstring Stretch',
            imagePath: 'assets/icons/gymplyIcon.png',
            sets: const <StretchSet>[
              StretchSet(
                stretchDuration: Duration(seconds: 60),
                restDuration: Duration(seconds: 15),
                totalDuration: Duration(seconds: 75),
                intensity: 2,
              ),
            ],
          );
          sActiveWorkout.value = Workout(
            id: 'passport-cardio-stretch',
            title: 'Cardio & Mobility',
            dateTime: DateTime.now(),
            totalDuration: 1800,
            isRoutine: true,
            exercises: <WorkoutExercise>[cardio, stretch],
          );
          sCurrentTab.value = 2;
          for (final WorkoutExercise ex in <WorkoutExercise>[cardio, stretch]) {
            sSelectedExercise.value = ex;
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: '${ex.exerciseName} overflowed on $label ($size)',
            );
          }

          // Tapping Menu in the sidebar opens MenuModal strictly inside the
          // shrunk left viewport, leaving the right sidebar visible & usable.
          final double expectedContentWidth = size.width - 80;
          await tester.tap(
            find.byWidgetPredicate(
              (Widget w) =>
                  w is FloatingActionButton && w.heroTag == 'menuFAB',
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byType(MenuModal),
            findsOneWidget,
            reason: 'MenuModal should open on $label',
          );
          final Rect menuModalRect = tester.getRect(find.byType(MenuModal));
          expect(
            menuModalRect.right,
            lessThanOrEqualTo(expectedContentWidth + 0.5),
            reason: '$label MenuModal must stay left of the persistent rail',
          );

          // Pushing ProfileScreen from MenuModal also stays inside the shrunk
          // left viewport beside the sidebar.
          await tester.tap(find.text('Nostr Profile'));
          await tester.pumpAndSettle();

          expect(find.text('PROFILE'), findsOneWidget);
          final Rect profileAppBarRect = tester.getRect(
            find.widgetWithText(AppBar, 'PROFILE'),
          );
          expect(
            profileAppBarRect.right,
            lessThanOrEqualTo(expectedContentWidth + 0.5),
            reason: '$label ProfileScreen must stay left of the sidebar',
          );

          // Tapping Stop in the always-visible sidebar opens SaveWorkoutModal
          // inside the left viewport as well.
          await tester.tap(
            find.byWidgetPredicate(
              (Widget w) =>
                  w is FloatingActionButton && w.heroTag == 'saveFAB',
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(SaveWorkoutModal), findsOneWidget);
          final Rect saveRect = tester.getRect(find.byType(SaveWorkoutModal));
          expect(
            saveRect.right,
            lessThanOrEqualTo(expectedContentWidth + 0.5),
            reason: '$label SaveWorkoutModal must stay left of the sidebar',
          );
        }

        // OnboardingScreen stays full-width with no sidebar or right cutout
        // inset on closed passport foldables.
        const Size duoSize = Size(430, 580);
        tester.view.physicalSize = duoSize;
        tester.view.padding = const FakeViewPadding(right: 72, bottom: 20);
        await tester.pumpWidget(wrapTestApp(const OnboardingScreen()));
        await tester.pumpAndSettle();

        final Rect pageViewRect = tester.getRect(find.byType(PageView));
        expect(pageViewRect.width, closeTo(duoSize.width, 1));
      },
    );
  });
}
