import 'dart:io';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymply/modals/appsettings_modal.dart';
import 'package:gymply/modals/cloudsync_modal.dart';
import 'package:gymply/modals/donation_modal.dart';
import 'package:gymply/modals/menu_modal.dart';
import 'package:gymply/modals/saveworkout_modal.dart';
import 'package:gymply/modals/sharetosocials_modal.dart';
import 'package:gymply/models/exercise_model.dart';
import 'package:gymply/models/strength_model.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/screens/home_screen.dart';
import 'package:gymply/services/build_config.dart';
import 'package:gymply/services/cloudsync_service.dart';
import 'package:gymply/services/donation_service.dart';
import 'package:gymply/services/nostr_service.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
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
}
