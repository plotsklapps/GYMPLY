import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymply/models/workout_model.dart';
import 'package:gymply/screens/statisticsscreen/statistics_screen.dart';
import 'package:gymply/signals/activeworkout_signal.dart';
import 'package:gymply/signals/workouthistory_signal.dart';
import 'package:material_ui/material_ui.dart';

import '../test_helpers.dart';

void main() {
  group('computeStatisticsQuarterRange', () {
    test(
      'empty history on Dec 14, 2026 spans only Q4 2026 through Q1 2027',
      () {
        final DateTime now = DateTime(2026, 12, 14);
        final ({int minQuarter, int maxQuarter}) range =
            computeStatisticsQuarterRange(
              now: now,
              workoutDates: const <DateTime>[],
            );

        expect(range.minQuarter, equals(quarterIndexOf(DateTime(2026, 10))));
        expect(range.maxQuarter, equals(quarterIndexOf(DateTime(2027))));
        expect(range.maxQuarter - range.minQuarter + 1, equals(2));
      },
    );

    test(
      '15-year-old first workout reaches back to 2011 and stops at next '
      'upcoming quarter',
      () {
        final DateTime now = DateTime(2026, 12, 14);
        final ({int minQuarter, int maxQuarter}) range =
            computeStatisticsQuarterRange(
              now: now,
              workoutDates: <DateTime>[
                DateTime(2011, 3, 10),
                DateTime(2026, 12, 14),
              ],
            );

        expect(range.minQuarter, equals(quarterIndexOf(DateTime(2011))));
        expect(range.maxQuarter, equals(quarterIndexOf(DateTime(2027))));
        // 16 full years (2011..2026 = 64 quarters) + Q1 2027 = 65 quarters.
        expect(range.maxQuarter - range.minQuarter + 1, equals(65));
      },
    );

    test(
      'on Jan 1, 2027 allows swiping back to 2026 and forward only to Q2 2027',
      () {
        final DateTime now = DateTime(2027);
        final ({int minQuarter, int maxQuarter}) range =
            computeStatisticsQuarterRange(
              now: now,
              workoutDates: <DateTime>[
                DateTime(2026, 1, 5),
                DateTime(2026, 12, 28),
              ],
            );

        expect(range.minQuarter, equals(quarterIndexOf(DateTime(2026))));
        expect(range.maxQuarter, equals(quarterIndexOf(DateTime(2027, 4))));
        expect(range.maxQuarter - range.minQuarter + 1, equals(6));
      },
    );
  });

  group('StatisticsScreen multi-year quarterly heatmap UI', () {
    late Directory tempDir;

    setUpAll(() async {
      tempDir = await setUpTestEnvironment();
    });

    setUp(resetTestSignals);

    tearDownAll(() async {
      await tearDownTestEnvironment(tempDir);
    });

    testWidgets(
      'opens on current quarter with compact year label, swipes into Q1 2027 '
      'and back to first workout quarter without overshooting, and stays '
      'anchored when older history arrives',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final DateTime fakeNow = DateTime(2026, 12, 14);
        sActiveWorkout.value = Workout(
          id: 'stat-empty-active',
          title: 'Active',
          dateTime: fakeNow,
          totalDuration: 0,
          isRoutine: true,
        );
        sWorkoutHistory.value = <Workout>[
          Workout(
            id: 'w-q3-2026',
            title: 'Summer Push',
            dateTime: DateTime(2026, 8, 10),
            totalDuration: 1800,
          ),
          Workout(
            id: 'w-q4-2026',
            title: 'Winter Pull',
            dateTime: DateTime(2026, 12, 14),
            totalDuration: 2400,
          ),
        ];

        await tester.pumpWidget(
          wrapTestApp(StatisticsScreen(nowOverride: fakeNow)),
        );
        await tester.pumpAndSettle();

        // Opens on Q4 2026 with compact "'26" year suffix inline on the first
        // month so both share one exact baseline and font size.
        expect(find.text("Oct '26", findRichText: true), findsOneWidget);
        expect(find.text('Nov', findRichText: true), findsOneWidget);
        expect(find.text('Dec', findRichText: true), findsOneWidget);

        // Even though Nov 2026 spans 6 calendar rows while Oct and Dec span 5,
        // all three month headers must align horizontally on the exact same
        // top Y-coordinate.
        final double octTop = tester
            .getTopLeft(find.text("Oct '26", findRichText: true))
            .dy;
        final double novTop = tester
            .getTopLeft(find.text('Nov', findRichText: true))
            .dy;
        final double decTop = tester
            .getTopLeft(find.text('Dec', findRichText: true))
            .dy;
        expect(novTop, equals(octTop));
        expect(decTop, equals(octTop));

        // Swipe left (forward in time) into Q1 2027.
        final Finder pageView = find.byType(PageView);
        await tester.fling(pageView, const Offset(-300, 0), 1000);
        await tester.pumpAndSettle();

        expect(find.text("Jan '27", findRichText: true), findsOneWidget);
        expect(find.text('Feb', findRichText: true), findsOneWidget);
        expect(find.text('Mar', findRichText: true), findsOneWidget);

        // Swiping forward again stops at Q1 2027 (no Q2 2027).
        await tester.fling(pageView, const Offset(-300, 0), 1000);
        await tester.pumpAndSettle();
        expect(find.text("Jan '27", findRichText: true), findsOneWidget);
        expect(find.text('Apr', findRichText: true), findsNothing);

        // Swipe right twice (back in time) -> Q4 2026 -> Q3 2026.
        await tester.fling(pageView, const Offset(300, 0), 1000);
        await tester.pumpAndSettle();
        expect(find.text("Oct '26", findRichText: true), findsOneWidget);

        await tester.fling(pageView, const Offset(300, 0), 1000);
        await tester.pumpAndSettle();
        expect(find.text("Jul '26", findRichText: true), findsOneWidget);
        expect(find.text('Aug', findRichText: true), findsOneWidget);
        expect(find.text('Sep', findRichText: true), findsOneWidget);

        // Swiping further back stops at Q3 2026 (quarter of earliest workout).
        await tester.fling(pageView, const Offset(300, 0), 1000);
        await tester.pumpAndSettle();
        expect(find.text("Jul '26", findRichText: true), findsOneWidget);
        expect(find.text('Apr', findRichText: true), findsNothing);

        // Simulate Cloud Sync / backup restore adding a 2015 workout:
        // visible quarter must remain anchored on Q3 2026, not jump to 2015.
        sWorkoutHistory.value = <Workout>[
          ...sWorkoutHistory.value,
          Workout(
            id: 'w-2015',
            title: 'Legacy Workout',
            dateTime: DateTime(2015, 5, 20),
            totalDuration: 1500,
          ),
        ];
        await tester.pumpAndSettle();

        expect(find.text("Jul '26", findRichText: true), findsOneWidget);
      },
    );
  });
}
