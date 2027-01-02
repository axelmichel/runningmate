import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/period.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/calendar_strip.dart';
import 'package:runningmate_companion/screens/daily_values_view.dart';
import 'package:runningmate_companion/screens/day_course.dart';
import 'package:runningmate_companion/screens/day_values.dart';
import 'package:runningmate_companion/screens/month_values.dart';
import 'package:runningmate_companion/screens/period_card.dart';
import 'package:runningmate_companion/screens/trend_screen.dart';
import 'package:runningmate_companion/screens/week_values.dart';
import 'package:runningmate_companion/theme/colors.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'sync_flyout.dart';
import 'geist.dart';

/// The tab of the daily values and the trends, in the whole app.
void main() {
  late FakeHealth health;
  late DateTime now;
  setUp(() {
    testStore = memoryStore();
    health = FakeHealth();
    // A Thursday; its week is May 20 to 26.
    now = DateTime(2030, 5, 23, 15);
  });

  DateTime may(int day, [int hour = 0, int minute = 0]) =>
      DateTime(2030, 5, day, hour, minute);

  /// [kind] measured in the morning of days in May; days before it are below 1.
  void measure(HealthKind kind, Map<int, double> values) =>
      health.allSamples[kind] = [
        for (final MapEntry(key: day, :value) in values.entries)
          sample(may(day, 7), value),
      ];

  Future<void> open(
    WidgetTester tester, {
    String? view,
    String language = 'en',
    Size size = const Size(390, 1600),
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      CompanionApp(
        providerKeychain: FakeProviderKeychain(),
        source: health,
        store: testStore,
        mac: noMac,
        tiles: noTiles,
        background: inTest,
        now: () => now,
      ),
    );
    if (settle) await tester.pumpAndSettle();
    await tester.tap(
      find.text(language == 'de' ? 'Tageswerte' : 'Daily values'),
    );
    settle ? await tester.pumpAndSettle() : await tester.pump();
    if (view != null) {
      await tester.tap(find.text(view));
      await tester.pumpAndSettle();
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// All texts in [of], from the top.
  List<String> texts(WidgetTester tester, Finder of) => [
    for (final text in tester.widgetList<RichText>(
      find.descendant(of: of, matching: find.byType(RichText)),
    ))
      text.text.toPlainText(),
  ];

  Finder row(HealthKind kind) => find.byKey(ValueKey(kind));
  Finder inStrip(String day) =>
      find.descendant(of: find.byType(CalendarStrip), matching: find.text(day));
  final spinner = find.byType(CircularProgressIndicator);

  DayCoursePainter chart(WidgetTester tester) => tester
      .widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(DayCourseCard),
          matching: find.byType(CustomPaint),
        ),
      )
      .map((paint) => paint.painter)
      .whereType<DayCoursePainter>()
      .single;

  /// The label of the chart for VoiceOver.
  String spoken(WidgetTester tester) => tester
      .widgetList<Semantics>(
        find.descendant(
          of: find.byType(DayCourseCard),
          matching: find.byType(Semantics),
        ),
      )
      .map((semantics) => semantics.properties)
      .singleWhere((properties) => properties.image ?? false)
      .label!;

  group('the day', () {
    final card = find.byType(DayCourseCard);

    setUp(() {
      health
        ..allWorkouts = [workout('run', may(23, 8, 30))]
        ..stepsFrom = {
          may(23, 7, 30): 640,
          may(23, 8, 40): 5000,
          may(23, 9, 5): 7029,
          for (var back = 1; back <= 20; back++) may(23 - back, 9, 30): 2000,
        }
        ..sleep = [
          entry(may(22, 23), length: const Duration(hours: 7, minutes: 23)),
        ];
    });

    testWidgets('shows the steps of Apple Health, split without a rest', (
      tester,
    ) async {
      await open(tester);
      expect(texts(tester, card), containsAll(['12,669', 'usual until now']));
      expect(
        spoken(tester),
        '12,669 steps, Everyday 640, Training 12,029, Sleep 7 h 23 min, '
        'Running 8:30\u202fAM to 9:30\u202fAM',
      );
      final painter = chart(tester);
      // 2000 usual steps fill the height.
      expect(painter.everyday[7], 0.32);
      expect(painter.everyday[8], 0);
      expect(painter.usual[9], 1);
      expect(painter.now, 15 / 24);
      final (from, to, color) = painter.training.single;
      expect((from, to), (8.5 / 24, 9.5 / 24));
      expect(color, AppColors.light.running);
      expect(painter.asleep.single.$1, 0);
      expect(
        texts(tester, card),
        containsAllInOrder(['Sleep', 'Everyday', 'Running', 'usual']),
      );
    });

    testWidgets('that is over is compared with a whole day and has no line for '
        'now', (tester) async {
      await open(tester, language: 'de');
      expect(find.text('üblich bis jetzt'), findsOneWidget);
      await tap(tester, inStrip('22'));
      expect(
        texts(tester, card),
        containsAllInOrder(['Schritte', '2.000', 'üblich am Tag', '2.000']),
      );
      final painter = chart(tester);
      expect(painter.now, isNull);
      // The evening belongs to the next night.
      expect(painter.asleep, [(23 / 24, 1.0)]);
      expect(find.text('Laufen'), findsNothing);
    });

    testWidgets('of another day never shows the course of the one before', (
      tester,
    ) async {
      await open(tester);
      await (await testStore.database).delete('day_courses');
      health.hoursGate = Completer();
      await tester.tap(inStrip('22'));
      await tester.pump();
      expect(chart(tester).everyday, isEmpty);
      expect(chart(tester).asleep, isEmpty);
      // The answer for a day that is no longer shown changes nothing.
      await tester.tap(inStrip('21'));
      await tester.pump();
      health.hoursGate!.complete();
      await tester.pumpAndSettle();
      expect(chart(tester).everyday[9], 1);
      expect(chart(tester).asleep, isEmpty);
    });

    testWidgets('stays as it was if it cannot be read once more', (
      tester,
    ) async {
      await open(tester);
      final database = await testStore.database;
      await database.delete('day_courses');
      health.stepsError = const FormatException('broken');
      await tester
          .widget<DailyValuesView>(find.byType(DailyValuesView))
          .health
          .reload();
      await tester.pumpAndSettle();
      expect(chart(tester).everyday[7], 0.32);
      expect(find.textContaining('could not be read'), findsNothing);
    });

    testWidgets('without steps does not call it none', (tester) async {
      health.stepsFrom.removeWhere((time, _) => dayOf(time) == may(23));
      await open(tester);
      expect(texts(tester, card).take(2), ['Steps', '–']);
      expect(find.text('Everyday'), findsNothing);
      expect(spoken(tester), startsWith('Sleep 7 h 23 min'));
    });

    testWidgets('without sleep has no block and no row for it', (tester) async {
      health.sleep = [];
      await open(tester);
      expect(chart(tester).asleep, isEmpty);
      expect(find.text('Sleep'), findsNothing);
    });

    testWidgets('does not say what is usual before 14 days', (tester) async {
      health.stepsFrom.removeWhere((time, _) => time.isBefore(may(10)));
      await open(tester);
      expect(find.textContaining('usual'), findsNothing);
      expect(chart(tester).usual, isEmpty);
    });

    testWidgets('says that the hours could not be read, and shows the rest', (
      tester,
    ) async {
      await open(tester);
      final database = await testStore.database;
      await database.delete('day_courses');
      await database.delete('stretch_steps');
      health
        ..accessError = const HealthLocked()
        ..stepsError = const FormatException('broken');
      await open(tester);
      expect(
        find.descendant(
          of: card,
          matching: find.textContaining('could not be read'),
        ),
        findsOneWidget,
      );
      expect(texts(tester, card), contains('12,669'));
      // Not called everyday, as that is not known.
      expect(spoken(tester), startsWith('12,669 steps, Sleep'));
      expect(find.text('Everyday'), findsNothing);
    });

    testWidgets('puts each value into its usual range, without judging', (
      tester,
    ) async {
      measure(HealthKind.restingHeartRate, {
        for (var day = 1; day < 23; day++) day: 50.0 + day % 5,
        23: 48,
      });
      measure(HealthKind.hrv, {
        for (var day = 1; day < 23; day++) day: 50.0 + day % 5,
        23: 52,
      });
      measure(HealthKind.vo2max, {
        for (var day = 1; day < 23; day++) day: 48,
        23: 48.7,
      });
      // Too few to say what is usual, and none today.
      measure(HealthKind.weight, {
        for (var day = 9; day <= 20; day++) day: 72.14,
      });
      await open(tester);
      expect(texts(tester, row(HealthKind.restingHeartRate)), [
        'Resting heart rate lower than usual',
        '48 bpm',
      ]);
      expect(texts(tester, row(HealthKind.hrv)), ['HRV as usual', '52 ms']);
      expect(texts(tester, row(HealthKind.vo2max)), [
        'VO2max higher than usual',
        '48.7',
      ]);
      expect(texts(tester, row(HealthKind.weight)), [
        'Weight last Mon, May 20',
        '72.1 kg',
      ]);
      // Sleep was recorded only once.
      expect(texts(tester, row(HealthKind.sleep)), ['Sleep', '7 h 23 min']);
      expect(find.byType(RangeBar), findsNWidgets(3));
      expect(find.text('your usual range'), findsOneWidget);
    });

    test('a value outside of the range stretches the bar', () {
      final inside = placesOnBar((low: 50, high: 60), 55);
      expect(inside.value, closeTo(0.5, 1e-9));
      expect(inside.low, closeTo(0.3, 1e-9));
      expect(inside.high, closeTo(0.7, 1e-9));
      expect(placesOnBar((low: 50, high: 60), 20).value, 0.03);
      expect(placesOnBar((low: 50, high: 60), 90).value, 0.97);
      // Always the same value.
      expect(placesOnBar((low: 50, high: 50), 50).value, 0.5);
    });

    testWidgets('pages through the weeks on the same weekday', (tester) async {
      await open(tester);
      await tester.fling(
        find.byType(CalendarStrip),
        const Offset(300, 0),
        1000,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<CalendarStrip>(find.byType(CalendarStrip)).selected,
        may(16),
      );
      expect(tester.widget<DayCourseCard>(card).day, may(16));
    });
  });

  group('the week', () {
    final card = find.byType(PeriodCard);
    Finder bar(int day) => find.byKey(ValueKey(('steps', may(day))));
    double height(WidgetTester tester, int day) =>
        tester.getSize(bar(day)).height;

    setUp(() {
      health
        ..allWorkouts = [
          workout('run', may(20, 8)),
          workout('ride', may(22, 8), sport: 'biking'),
        ]
        ..stepsFrom = {
          may(20, 8, 10): 6000,
          may(20, 12): 4000,
          may(22, 12): 5000,
          may(23, 9): 1500,
        };
    });

    testWidgets('splits the steps of each day into everyday and training', (
      tester,
    ) async {
      await open(tester, view: 'Week');
      expect(tester.widget<PeriodCard>(card).title, 'May 20–26');
      expect(
        texts(tester, card),
        containsAll(['10.0k', '5.0k', '1.5k', 'Everyday', 'Training']),
      );
      expect(height(tester, 20), 120);
      expect(height(tester, 22), 63);
      final training = find.descendant(
        of: bar(20),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == AppColors.light.running,
        ),
      );
      expect(tester.getSize(training).height, closeTo(0.6 * 120, 0.5));
      expect(
        find.bySemanticsLabel(
          'Monday, May 20, 10,000 steps, Everyday 4,000, Training 6,000',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Thursday, May 23, today, 1,500 steps, Everyday 1,500, Training 0',
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Tuesday, May 21'), findsOneWidget);
      // Today counts in the total, but not in the average: it is not over.
      expect(
        texts(tester, card),
        containsAllInOrder(['7,500 steps on average', '16,500 in total']),
      );
      expect(find.byKey(const ValueKey('usual')), findsNothing);
    });

    testWidgets('calls no steps everyday before it knows the training', (
      tester,
    ) async {
      await open(tester);
      await (await testStore.database).delete('stretch_steps');
      health.stepsError = const FormatException('broken');
      await tap(tester, find.text('Week'));
      Color color() =>
          (tester.widget<Container>(bar(20)).decoration! as BoxDecoration)
              .color!;
      expect(color(), AppColors.light.usualSteps);
      expect(find.textContaining('could not be read'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Monday, May 20, 10,000 steps'),
        findsOneWidget,
      );
      health.stepsError = null;
      await tapSync(tester);
      await tester.pumpAndSettle();
      expect(color(), AppColors.light.primary);
      expect(find.textContaining('could not be read'), findsNothing);
      expect(find.text('Daily values updated'), findsOneWidget);
    });

    testWidgets('leads to the trend of a value', (tester) async {
      measure(HealthKind.weight, {20: 72});
      await open(tester, view: 'Week');
      await tap(tester, row(HealthKind.weight));
      expect(
        tester.widget<TrendCard>(find.byType(TrendCard)).trend.kind,
        HealthKind.weight,
      );
    });

    testWidgets('splits the steps of an earlier week, too', (tester) async {
      health.allWorkouts.add(workout('before', may(14, 8)));
      health.stepsFrom[may(14, 8, 10)] = 3000;
      await open(tester, view: 'Week');
      await tap(tester, find.byTooltip('Previous week'));
      expect(
        find.bySemanticsLabel(
          'Tuesday, May 14, 3,000 steps, Everyday 0, Training 3,000',
        ),
        findsOneWidget,
      );
    });

    testWidgets('has a line for the usual steps from 14 days before it', (
      tester,
    ) async {
      for (var day = 6; day < 20; day++) {
        health.stepsFrom[may(day, 9)] = 4960;
      }
      await open(tester, view: 'Woche', language: 'de');
      expect(find.text('üblich 5.000'), findsOneWidget);
      final line = tester.getRect(find.byKey(const ValueKey('usual')));
      final top = tester.getRect(bar(22)).bottom - (6 + 0.496 * 114);
      expect(line.center.dy, closeTo(top, 1));
      health.stepsFrom.remove(may(6, 9));
      testStore = memoryStore();
      await open(tester, view: 'Woche', language: 'de');
      expect(find.byKey(const ValueKey('usual')), findsNothing);
    });

    testWidgets('averages each value and compares it with the week before', (
      tester,
    ) async {
      measure(HealthKind.restingHeartRate, {20: 50, 22: 53, 14: 52, 16: 53});
      measure(HealthKind.weight, {20: 72.12, 13: 72.1});
      measure(HealthKind.vo2max, {21: 48});
      // Only the week before.
      measure(HealthKind.hrv, {15: 50});
      health.sleep = [
        entry(may(19, 23), length: const Duration(hours: 7)),
        entry(may(12, 23), length: const Duration(hours: 7, minutes: 9)),
      ];
      await open(tester, view: 'Week');
      expect(texts(tester, row(HealthKind.sleep)), [
        'Sleep',
        '7 h 00 min',
        '−9 min',
      ]);
      expect(texts(tester, row(HealthKind.restingHeartRate)), [
        'Resting heart rate',
        '52 bpm',
        '−1',
      ]);
      expect(texts(tester, row(HealthKind.weight)), [
        'Weight',
        '72.1 kg',
        'same',
      ]);
      // Nothing to compare it with.
      expect(texts(tester, row(HealthKind.vo2max)).take(2), ['VO2max', '48.0']);
      expect(row(HealthKind.hrv), findsNothing);
      expect(find.text('Average, against the week before'), findsOneWidget);
    });

    testWidgets('turns to other weeks, also across the turn of the year', (
      tester,
    ) async {
      now = DateTime(2030, 1, 2, 15);
      health.stepsFrom = {
        DateTime(2029, 12, 31, 9): 3000,
        DateTime(2030, 1, 1, 9): 5000,
        DateTime(2029, 12, 24, 9): 700,
      };
      await open(tester, view: 'Week');
      expect(find.text('Dec 31, 2029 – Jan 6, 2030'), findsOneWidget);
      expect(texts(tester, card), contains('8,000 in total'));
      await tap(tester, find.byTooltip('Previous week'));
      expect(texts(tester, card), contains('700 in total'));
      await tap(tester, find.byTooltip('Previous week'));
      expect(find.textContaining('in total'), findsNothing);
      expect(find.text('Training'), findsNothing);
      await tap(tester, find.byTooltip('Next week'));
      await tap(tester, find.byTooltip('Next week'));
      expect(texts(tester, card), contains('8,000 in total'));
    });

    testWidgets('without steps on whole days has no average', (tester) async {
      health.stepsFrom = {may(23, 9): 1500};
      await open(tester, view: 'Week');
      expect(find.textContaining('steps on average'), findsNothing);
      expect(texts(tester, card), contains('1,500 in total'));
    });
  });

  group('the month', () {
    final view = find.byType(MonthValues);
    Finder day(int day) => find.byKey(ValueKey(('value', may(day))));

    setUp(() {
      health.stepsFrom = {
        may(1, 9): 10000,
        may(2, 9): 5000,
        may(23, 9): 300,
        DateTime(2030, 4, 30, 9): 6000,
      };
      measure(HealthKind.restingHeartRate, {3: 50, 4: 60, 5: 60});
    });

    testWidgets('sums up its days, today only once it is over', (tester) async {
      await open(tester, view: 'Month');
      expect(
        texts(tester, view),
        containsAllInOrder([
          'Average in May',
          '7,500',
          'Highest',
          '10,000',
          'Wed, May 1',
          'Lowest',
          '5,000',
          'Thu, May 2',
          'Change',
          '+1,500',
          'to the month before',
          'Show trend',
        ]),
      );
      expect(
        find.bySemanticsLabel('Thursday, May 23, today, Steps 300'),
        findsOneWidget,
      );
    });

    testWidgets('shows another value when it is chosen', (tester) async {
      await open(tester, view: 'Month');
      await tap(tester, find.text('Resting heart rate'));
      expect(
        texts(tester, view),
        containsAllInOrder([
          '57 bpm',
          '60',
          'Sat, May 4',
          '50',
          'Fri, May 3',
          // Nothing in April.
          '–',
        ]),
      );
    });

    test('fills steps from zero, others from a little below the lowest', () {
      expect(fillOf(HealthKind.steps, 5000, 1000, 10000), 0.5);
      expect(
        fillOf(HealthKind.restingHeartRate, 50, 50, 60),
        closeTo(3.5 / 13.5, 1e-9),
      );
      expect(fillOf(HealthKind.restingHeartRate, 60, 50, 60), 1);
      // All the same.
      expect(fillOf(HealthKind.weight, 70, 70, 70), 1);
      expect(fillOf(HealthKind.steps, 0, 0, 0), 1);
    });

    testWidgets('shows a picked day until it is picked again', (tester) async {
      health.stepsFrom[may(4, 9)] = 6000;
      await open(tester, view: 'Monat', language: 'de');
      final average = find.text('Schnitt im Mai');
      await tap(tester, day(2));
      expect(texts(tester, view), containsAllInOrder(['Do, 2. Mai', '5.000']));
      final ring = find.descendant(
        of: view,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              switch (widget.decoration) {
                BoxDecoration(border: Border(top: BorderSide(width: 2))) =>
                  true,
                _ => false,
              },
        ),
      );
      expect(tester.getCenter(ring).dx, tester.getCenter(day(2)).dx);
      expect(average, findsNothing);
      await tap(tester, day(2));
      expect(average, findsOneWidget);
      // A day without a value cannot be picked.
      await tap(tester, day(8));
      expect(average, findsOneWidget);
      await tap(tester, day(4));
      expect(average, findsNothing);
      await tap(tester, find.text('Ruhepuls'));
      expect(average, findsOneWidget);
      await tap(tester, day(4));
      await tap(tester, find.byTooltip('Voriger Monat'));
      await tap(tester, find.byTooltip('Nächster Monat'));
      expect(average, findsOneWidget);
    });

    testWidgets('without values has neither average nor tiles', (tester) async {
      await open(tester, view: 'Month');
      await tester.ensureVisible(find.text('HRV'));
      await tap(tester, find.text('HRV'));
      expect(find.textContaining('Average'), findsNothing);
      expect(find.text('Highest'), findsNothing);
      expect(find.text('Show trend'), findsOneWidget);
    });

    testWidgets('leads to the trend of its value', (tester) async {
      await open(tester, view: 'Month');
      await tap(tester, find.text('Resting heart rate'));
      await tap(tester, find.text('Show trend'));
      expect(find.text('Trends'), findsOneWidget);
      expect(
        tester.widget<TrendCard>(find.byType(TrendCard)).trend.kind,
        HealthKind.restingHeartRate,
      );
      await tap(tester, find.byTooltip('Back'));
      expect(view, findsOneWidget);
    });
  });

  testWidgets('goals are left out until they can be shown', (tester) async {
    health.stepsFrom = {may(23, 9): 1500};
    await open(tester, language: 'de');
    for (final view in ['Woche', 'Monat']) {
      await tap(tester, find.text(view));
      expect(find.text('Ziele'), findsNothing);
    }
  });

  group('a trend', () {
    final card = find.byType(TrendCard);

    setUp(() {
      health.stepsFrom = {may(23, 9): 1500};
      measure(HealthKind.restingHeartRate, {
        for (var back = 0; back < 40; back++) 23 - back: back < 7 ? 50 : 54,
        -170: 60,
      });
      health.allWorkouts = [workout('run', may(21, 8), distanceMeters: 8000)];
    });

    Future<void> openTrend(
      WidgetTester tester, {
      HealthKind kind = HealthKind.restingHeartRate,
      String language = 'en',
    }) async {
      await open(tester, language: language);
      await tap(tester, row(kind));
    }

    testWidgets('opens from a value, with the last 7 days', (tester) async {
      await openTrend(tester);
      expect(
        texts(tester, card),
        containsAllInOrder(['7 days to today', '50 bpm']),
      );
      expect(
        texts(tester, card),
        containsAll([
          '−4',
          'Feb 23',
          'May 23',
          '7-day average',
          'single days',
          'usual range',
        ]),
      );
      expect(find.textContaining('km per week'), findsOneWidget);
      expect(
        texts(tester, find.byType(TrendScreen)),
        containsAllInOrder(['Average', '53', 'Lowest', '50', 'Highest', '54']),
      );
    });

    testWidgets('is read at the day the finger is on', (tester) async {
      await openTrend(tester, language: 'de');
      final chart = tester.getRect(
        find
            .descendant(
              of: card,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is CustomPaint && widget.painter is TrendPainter,
              ),
            )
            .first,
      );
      // 13 of 89 days back.
      await tester.tapAt(chart.centerLeft + Offset(chart.width * 76 / 89, 0));
      await tester.pump();
      expect(find.text('7 Tage bis 10. Mai'), findsOneWidget);
      expect(find.text('54 S/min'), findsOneWidget);
      // Before the first value.
      await tester.dragFrom(chart.center, Offset(-chart.width, 0));
      await tester.pump();
      expect(find.text('7 Tage bis 23. Feb.'), findsOneWidget);
      expect(texts(tester, card), contains('–'));
      // Another span begins today again.
      await tap(tester, find.text('1 Monat'));
      expect(find.text('7 Tage bis heute'), findsOneWidget);
    });

    testWidgets('is moved by VoiceOver', (tester) async {
      final semantics = tester.ensureSemantics();
      await openTrend(tester);
      final axis = find.semantics.byLabel('Day of the trend');
      expect(axis.evaluate().single.value, '7 days to today, 50 bpm');
      tester.semantics.performAction(axis, SemanticsAction.decrease);
      await tester.pump();
      expect(
        axis.evaluate().single.value,
        allOf(startsWith('7 days to May '), endsWith(' bpm')),
      );
      semantics.dispose();
    });

    testWidgets('covers up to a year', (tester) async {
      await openTrend(tester);
      expect(find.text('60'), findsNothing);
      await tap(tester, find.text('1 year'));
      expect(find.text('60'), findsOneWidget);
      expect(tester.widget<TrendCard>(card).kilometers, hasLength(52));
    });

    testWidgets('of what is measured seldom averages 14 days', (tester) async {
      measure(HealthKind.weight, {12: 72, 20: 70});
      await openTrend(tester, kind: HealthKind.weight, language: 'de');
      expect(
        texts(tester, card),
        containsAll(['14 Tage bis heute', '71,0 kg', '14-Tage-Schnitt']),
      );
      expect(find.text('üblicher Bereich'), findsNothing);
    });

    testWidgets('without values says so', (tester) async {
      await openTrend(tester);
      await tap(tester, find.text('HRV'));
      expect(find.text('No values in this time'), findsOneWidget);
      expect(find.text('Highest'), findsNothing);
    });

    testWidgets('has no kilometres without a run or walk', (tester) async {
      health.allWorkouts = [
        workout('ride', may(21, 8), sport: 'biking', distanceMeters: 30000),
      ];
      await openTrend(tester);
      expect(find.textContaining('km per week'), findsNothing);
    });

    testWidgets('has no kilometres before the activities are read', (
      tester,
    ) async {
      health.historyError = const HealthAccessDenied();
      await openTrend(tester);
      expect(card, findsOneWidget);
      expect(find.textContaining('km per week'), findsNothing);
    });

    testWidgets('says that its beginning is still being read', (tester) async {
      health.onRead = () {
        // April is read by then.
        if (health.workoutRanges.length == 2) health.historyGate = Completer();
      };
      await open(tester, settle: false);
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      await tap(tester, row(HealthKind.restingHeartRate));
      final reading = find.textContaining('Reading all your daily values once');
      expect(reading, findsOneWidget);
      await tap(tester, find.text('1 month'));
      expect(reading, findsNothing);
      await tap(tester, find.text('3 months'));
      expect(reading, findsOneWidget);
      health.historyGate!.complete();
      await tester.pumpAndSettle();
      expect(reading, findsNothing);
    });

    testWidgets('brings its value into view', (tester) async {
      measure(HealthKind.vo2max, {20: 48});
      await openTrend(tester, kind: HealthKind.vo2max);
      expect(
        tester.getRect(find.text('VO2max').last).right,
        lessThanOrEqualTo(390),
      );
    });
  });

  group('reading', () {
    testWidgets('is shown until there is something to show', (tester) async {
      health
        ..stepsFrom = {may(23, 9): 1500}
        ..gate = Completer();
      await open(tester, settle: false);
      expect(spinner, findsOneWidget);
      expect(find.byType(DayCourseCard), findsNothing);
      expect(find.text('No daily values found'), findsNothing);
      health.gate!.complete();
      await tester.pumpAndSettle();
      expect(spinner, findsNothing);
      expect(find.text('From Apple Health · just now'), findsOneWidget);
    });

    testWidgets('goes on with earlier days, and says so', (tester) async {
      health
        ..stepsFrom = {
          may(23, 9): 1500,
          may(11, 9): 1400,
          DateTime(2030, 3, 5, 9): 7000,
        }
        ..historyGate = Completer();
      measure(HealthKind.weight, {11: 70});
      await open(tester, settle: false);
      await tester.pump();
      expect(
        find.textContaining('Reading all your daily values once'),
        findsOneWidget,
      );
      // The day is known already, but none of the first days of May, of which May 11 was read.
      expect(find.byType(DayCourseCard), findsOneWidget);
      final values = tester
          .widget<DailyValuesView>(find.byType(DailyValuesView))
          .health;
      values.showValues(day: may(2));
      await tester.pump();
      expect(find.byType(DayCourseCard), findsNothing);
      expect(spinner, findsOneWidget);
      values.showValues(view: PeriodKind.week, day: may(11));
      await tester.pump();
      expect(find.textContaining('in total'), findsNothing);
      expect(row(HealthKind.weight), findsNothing);
      expect(spinner, findsOneWidget);
      await tester.tap(find.text('Month'));
      await tester.pump();
      // The month is not known from its first day on.
      expect(spinner, findsOneWidget);
      expect(find.text('Highest'), findsNothing);
      health.historyGate!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Reading all'), findsNothing);
      await tap(tester, find.byTooltip('Previous month'));
      await tap(tester, find.byTooltip('Previous month'));
      expect(find.text('Highest'), findsOneWidget);
    });

    testWidgets('is over though a kind may no longer be read', (tester) async {
      health
        ..stepsFrom = {may(23, 9): 1500}
        ..historyError = const HealthAccessDenied();
      await open(tester);
      // It does not go on after an error.
      expect(find.textContaining('Reading all'), findsNothing);
      health
        ..stepsFrom = {}
        ..historyError = null;
      await open(tester);
      expect(find.textContaining('Reading all'), findsNothing);
      expect(texts(tester, find.byType(DayCourseCard)), contains('1,500'));
      // There is nothing more to wait for, however far one turns back.
      tester
          .widget<DailyValuesView>(find.byType(DailyValuesView))
          .health
          .showValues(view: PeriodKind.month, day: DateTime(2014, 3));
      await tester.pumpAndSettle();
      expect(find.text('March 2014'), findsOneWidget);
      expect(spinner, findsNothing);
      // Once it may be read again, its earlier values follow.
      health.stepsFrom = {may(23, 9): 1500, DateTime(2030, 3, 5, 9): 7000};
      await open(tester, view: 'Month');
      await tap(tester, find.byTooltip('Previous month'));
      await tap(tester, find.byTooltip('Previous month'));
      expect(find.text('Highest'), findsOneWidget);
    });

    testWidgets('completes what is shown while it goes on', (tester) async {
      final database = await testStore.database;
      health.stepsFrom = {
        for (var back = 0; back <= 30; back++) may(23 - back, 9): 2000,
      };
      measure(HealthKind.weight, {23: 70});
      await open(tester);
      expect(find.text('usual until now'), findsOneWidget);
      // As after an update from a version that only read the last 14 days: all activities are
      // there, but not all daily values.
      await database.delete('state', where: "name LIKE 'days_%'");
      await database.delete('daily_values');
      await database.delete('day_courses');
      health.daysGate = Completer();
      await open(tester, settle: false);
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      expect(find.byType(DayCourseCard), findsOneWidget);
      expect(find.text('usual until now'), findsNothing);
      health.daysGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('usual until now'), findsOneWidget);
    });

    testWidgets('of earlier activities splits the steps shown', (tester) async {
      final monday = DateTime(2015, 3, 2);
      health
        ..stepsFrom = {
          may(23, 9): 1500,
          monday.add(const Duration(hours: 9)): 3000,
        }
        ..allWorkouts = [
          workout('run', may(23, 8)),
          workout('old', monday.add(const Duration(hours: 9))),
        ]
        // All daily values are read by then.
        ..onRead = () {
          if (health.workoutRanges.length == 80) {
            health.historyGate = Completer();
          }
        };
      await open(tester, settle: false);
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      tester
          .widget<DailyValuesView>(find.byType(DailyValuesView))
          .health
          .showValues(view: PeriodKind.week, day: monday);
      await tester.pumpAndSettle();
      Color color() =>
          (tester
                      .widget<Container>(
                        find.byKey(ValueKey(('steps', monday))),
                      )
                      .decoration!
                  as BoxDecoration)
              .color!;
      expect(color(), AppColors.light.usualSteps);
      health.historyGate!.complete();
      await tester.pumpAndSettle();
      expect(color(), AppColors.light.primary);
    });

    testWidgets('has its own time', (tester) async {
      health.stepsFrom = {may(23, 9): 1500};
      await open(tester);
      now = now.add(const Duration(minutes: 5));
      // The daily values are read before the activities.
      health.onRead = () => throw const FormatException('broken');
      await open(tester);
      await open(tester);
      expect(find.text('From Apple Health · just now'), findsOneWidget);
      await tap(tester, find.text('Activities'));
      expect(find.textContaining('just now'), findsNothing);
    });

    testWidgets('that found nothing says so instead of an empty day', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('No daily values found'), findsOneWidget);
      expect(find.byType(DayCourseCard), findsNothing);
      expect(spinner, findsNothing);
    });

    testWidgets('that failed says why', (tester) async {
      health.accessError = const HealthAccessDenied();
      await open(tester);
      expect(find.textContaining('Privacy'), findsOneWidget);
      expect(spinner, findsNothing);
    });

    testWidgets('happens for a day that began since', (tester) async {
      health.stepsFrom = {may(23, 9): 1500};
      now = may(23, 23, 50);
      await open(tester);
      now = may(24, 8);
      health.stepsFrom = {may(23, 9): 1500, may(24, 7): 88};
      await tap(tester, find.text('Week'));
      await tap(tester, find.text('Day'));
      expect(find.text('88'), findsWidgets);
      expect(
        tester.widget<CalendarStrip>(find.byType(CalendarStrip)).selected,
        may(24),
      );
    });

    testWidgets('without a new answer keeps to the time of the last one', (
      tester,
    ) async {
      health.stepsFrom = {
        for (var day = 1; day <= 23; day++) may(day, 9): 1500,
      };
      now = may(23, 21);
      await open(tester);
      now = may(24, 8);
      health.accessError = const HealthAccessDenied();
      await open(tester);
      await tap(tester, inStrip('23'));
      expect(find.text('usual until 9:00\u202fPM'), findsOneWidget);
      expect(chart(tester).now, isNull);
    });
  });

  testWidgets('a new day also comes when it was first seen in the activities', (
    tester,
  ) async {
    health.stepsFrom = {may(23, 9): 1500};
    now = may(23, 23, 50);
    await open(tester);
    await tap(tester, find.text('Activities'));
    now = may(24, 8);
    await tap(tester, find.text('Week'));
    await tapSync(tester);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Daily values'));
    expect(
      tester.widget<CalendarStrip>(find.byType(CalendarStrip)).selected,
      may(24),
    );
  });

  testWidgets('activities and daily values have their own period', (
    tester,
  ) async {
    health
      ..stepsFrom = {may(23, 9): 1500}
      ..allWorkouts = [workout('run', may(21, 8))];
    await open(tester, view: 'Week');
    await tap(tester, find.byTooltip('Previous week'));
    await tap(tester, find.text('Activities'));
    expect(find.text('May 13–19'), findsNothing);
    await tap(tester, find.text('Daily values'));
    expect(find.text('May 13–19'), findsOneWidget);
  });

  testWidgets('fits a narrow iPhone with very large text', (tester) async {
    await tester.runAsync(loadGeist);
    for (var back = 0; back < 60; back++) {
      health.stepsFrom[may(23 - back, 9)] = 22345;
      health.sleep.add(
        entry(may(22 - back, 23), length: const Duration(hours: 7)),
      );
    }
    for (final kind in [
      HealthKind.restingHeartRate,
      HealthKind.hrv,
      HealthKind.vo2max,
      HealthKind.weight,
    ]) {
      measure(kind, {for (var back = 0; back < 60; back++) 23 - back: 100.5});
    }
    health.allWorkouts = [
      workout('run', may(23, 8), distanceMeters: 9000),
      workout('hiit', may(23, 12), sport: 'high_intensity_interval_training'),
    ];
    tester.platformDispatcher.textScaleFactorTestValue = 1.94;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in [const Size(375, 812), const Size(375, 5000)]) {
      await open(tester, language: 'de', size: size);
      expect(tester.takeException(), isNull);
      for (final view in ['Woche', 'Monat']) {
        await tap(tester, find.text(view));
        expect(tester.takeException(), isNull, reason: view);
      }
      await tester.ensureVisible(find.text('Trend anzeigen'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Trend anzeigen'));
      expect(find.byType(TrendScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  test('bars are relative to the highest', () {
    expect(stepsBar(10000, 10000), 120);
    expect(stepsBar(0, 10000), 6);
    expect(stepsBar(0, 0), 6);
  });
}
