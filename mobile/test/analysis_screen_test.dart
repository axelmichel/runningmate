import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/activity_screen.dart';
import 'package:runningmate_companion/screens/analysis_screen.dart';
import 'package:runningmate_companion/screens/course_card.dart';
import 'package:runningmate_companion/theme/colors.dart';
import 'package:runningmate_companion/widgets/app_card.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_store.dart';
import 'geist.dart';

void main() {
  final monday = DateTime(2030, 5, 20, 8);
  late FakeHealth health;
  setUp(() => health = FakeHealth());

  /// 2 km to the north in 12 minutes, up 5 % when [climbing].
  HealthRoute twoKilometers({
    DateTime? from,
    bool withAltitude = true,
    bool climbing = true,
  }) {
    final start = from ?? monday;
    return HealthRoute(
      start: start,
      end: start.add(const Duration(minutes: 12)),
      sourceId: watch,
      sourceName: 'Watch',
      points: [
        for (var i = 0; i <= 120; i++)
          RoutePoint(
            time: start.add(Duration(seconds: 6 * i)),
            latitude: i * 2000 / 120 / 110574,
            longitude: 0,
            altitude: withAltitude ? 10 + (climbing ? i * 100 / 120 : 0) : null,
          ),
      ],
    );
  }

  /// From 120 to 180 bpm; the last one just before the end, whose own second is not read.
  List<HealthSample> beats() => [
    for (var i = 0; i < 60; i++)
      sample(monday.add(Duration(seconds: 12 * i)), 120.0 + i),
    sample(monday.add(const Duration(seconds: 719)), 180),
  ];

  void add({
    String sport = 'running',
    bool route = true,
    bool altitude = true,
    bool climbing = true,
    bool heartRate = true,
  }) {
    health.allWorkouts = [
      workout(
        'a',
        monday,
        sport: sport,
        length: const Duration(minutes: 12),
        distanceMeters: 2000,
      ),
    ];
    health.allRoutes = [
      if (route) twoKilometers(withAltitude: altitude, climbing: climbing),
    ];
    health.allSamples[HealthKind.heartRate] = heartRate ? beats() : [];
  }

  Future<void> openActivity(
    WidgetTester tester, {
    String language = 'en',
    Size size = const Size(390, 1400),
  }) async {
    await tester.runAsync(loadGeist);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    testStore = memoryStore();
    await tester.pumpWidget(
      CompanionApp(
        source: health,
        store: testStore,
        mac: noMac,
        background: inTest,
        now: () => DateTime(2030, 5, 22, 15),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.textContaining(language == 'de' ? '2,00 km' : '2.00 km');
    for (var i = 0; i < 10 && row.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(row.first);
    await tester.pumpAndSettle();
    await tester.tap(row.first);
    await tester.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester tester, {
    String language = 'en',
    Size size = const Size(390, 1400),
  }) async {
    await openActivity(tester, language: language, size: size);
    final row = find.text(language == 'de' ? 'Auswertung' : 'Analysis');
    for (var i = 0; i < 20 && row.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -150));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(AnalysisScreen), findsOneWidget);
  }

  /// Every text of the card with the curves, as one.
  String card(WidgetTester tester) => [
    for (final text in tester.widgetList<RichText>(
      find.descendant(
        of: find.byType(CourseCard),
        matching: find.byType(RichText),
      ),
    ))
      text.text.toPlainText(includePlaceholders: false),
  ].join('|');

  List<CoursePainter> painters(WidgetTester tester) => [
    for (final paint in tester.widgetList<CustomPaint>(
      find.descendant(
        of: find.byType(CourseCard),
        matching: find.byType(CustomPaint),
      ),
    ))
      if (paint.painter case final CoursePainter painter) painter,
  ];

  group('the row "Analysis"', () {
    testWidgets('names the curves and leads to them and back', (tester) async {
      final semantics = tester.ensureSemantics();
      add();
      await openActivity(tester);
      expect(
        tester.getSemantics(find.text('Analysis')),
        matchesSemantics(
          label: 'Analysis\nElevation, heart rate, pace and GAP',
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      await tester.tap(find.text('Analysis'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Running · Mon, May 20 · 8:00'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalysisScreen), findsNothing);
      expect(find.byType(ActivityScreen), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('is missing without route and heart rate', (tester) async {
      for (final (hasRoute, hasHeartRate, parts) in [
        (false, false, null),
        (true, false, 'Elevation, pace and GAP'),
        (false, true, 'Heart rate'),
      ]) {
        add(route: hasRoute, heartRate: hasHeartRate);
        await openActivity(tester);
        expect(
          find.text('Analysis'),
          parts == null ? findsNothing : findsOneWidget,
        );
        if (parts != null) {
          final row = find.ancestor(
            of: find.text('Analysis'),
            matching: find.byType(AppCard),
          );
          expect(
            find.descendant(of: row, matching: find.text(parts)),
            findsOneWidget,
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('is missing when the route is a single point', (tester) async {
      add(heartRate: false);
      final whole = health.allRoutes.single;
      health.allRoutes = [
        HealthRoute(
          start: whole.start,
          end: whole.end,
          sourceId: watch,
          sourceName: 'Watch',
          points: [whole.points.first],
        ),
      ];
      await openActivity(tester);
      expect(find.text('Open map'), findsOneWidget);
      expect(find.text('Analysis'), findsNothing);
    });

    testWidgets('belongs to the activity picked, also while it is read', (
      tester,
    ) async {
      add();
      health.allWorkouts.add(
        workout('b', DateTime(2030, 5, 20, 18), sport: 'yoga'),
      );
      await openActivity(tester);
      expect(find.text('Analysis'), findsOneWidget);
      final gate = health.detailsGate = Completer<void>();
      await tester.tap(find.textContaining('Yoga'));
      await tester.pump();
      expect(find.text('Analysis'), findsNothing);
      // Back before the yoga was read: its answer changes nothing.
      health.detailsGate = null;
      await tester.tap(find.textContaining('2.00 km'));
      await tester.pumpAndSettle();
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Analysis'), findsOneWidget);
    });
  });

  group('what appears when:', () {
    testWidgets('all curves of a run on one axis', (tester) async {
      add();
      await open(tester);
      expect(
        card(tester),
        'Curves|km 1.0 after 6:00|'
        'Elevation 10–110 m|60 m|'
        'Heart rate 120–180 bpm|150 bpm|'
        'Pace and GAP faster at the top|Pace 6:00 /km|GAP 4:37 /km|'
        '0 km|0.5|1.0|1.5|2.0',
      );
      final colors = AppColors.light;
      final charts = painters(tester);
      expect(
        [
          for (final chart in charts)
            [for (final line in chart.lines) line.color],
        ],
        [
          [colors.elevation],
          [colors.heartRate],
          // The pace is behind the GAP.
          [colors.paceBehind, colors.primary],
        ],
      );
      expect(charts.map((chart) => chart.position), everyElement(0.5));
      expect(charts.map((chart) => chart.ticks).toSet(), hasLength(3));
      for (final chart in charts) {
        expect(chart.ticks.first, closeTo(0.25, 1e-3));
      }
      expect(charts.map((chart) => chart.lowestAtTop), [false, false, true]);
      expect(find.text('No heart rate'), findsNothing);
      // They come later, and nothing pretends they were there.
      for (final later in ['zone', 'effect', 'trend']) {
        expect(
          find.textContaining(RegExp(later, caseSensitive: false)),
          findsNothing,
        );
      }
    });

    testWidgets('on the flat the GAP is the pace', (tester) async {
      add(climbing: false);
      await open(tester);
      expect(card(tester), contains('Elevation 10 m|10 m|'));
      expect(card(tester), contains('Pace 6:00 /km|GAP 6:00 /km|'));
    });

    testWidgets('no elevation and no GAP without altitude', (tester) async {
      add(altitude: false);
      await open(tester);
      expect(
        card(tester),
        'Curves|km 1.0 after 6:00|Heart rate 120–180 bpm|150 bpm|'
        'Pace faster at the top|6:00 /km|0 km|0.5|1.0|1.5|2.0',
      );
      expect(painters(tester).last.lines.single.color, AppColors.light.primary);
    });

    testWidgets('only the speed of a ride', (tester) async {
      add(sport: 'biking');
      await open(tester);
      expect(card(tester), contains('|Speed faster at the top|10.0 km/h|'));
      expect(card(tester), isNot(contains('GAP')));
      expect(card(tester), isNot(contains('Pace')));
      expect(painters(tester).last.lowestAtTop, isFalse);
    });

    testWidgets('a hint without heart rate', (tester) async {
      add(heartRate: false);
      await open(tester);
      expect(card(tester), isNot(contains('Heart rate')));
      expect(painters(tester), hasLength(2));
      expect(find.text('No heart rate'), findsOneWidget);
      expect(
        find.text('RunningMate found none in Apple Health along this route.'),
        findsOneWidget,
      );
    });

    testWidgets('minutes without a route', (tester) async {
      add(sport: 'running_treadmill', route: false);
      await open(tester);
      expect(
        card(tester),
        'Curves|after 6:00|Heart rate 120–180 bpm|150 bpm|'
        '0 min|5|10',
      );
      expect(painters(tester), hasLength(1));
      expect(find.text('No heart rate'), findsNothing);
    });

    testWidgets('a dash where nothing was measured', (tester) async {
      add(route: false);
      health.allSamples[HealthKind.heartRate] = [sample(monday, 140)];
      await open(tester);
      expect(card(tester), contains('Heart rate 140 bpm|– bpm|'));
      expect(find.byType(CourseCard), paints..circle(radius: 2));
      await tester.tapAt(tester.getTopLeft(chart(0)));
      await tester.pumpAndSettle();
      expect(card(tester), contains('Heart rate 140 bpm|140 bpm|'));
    });
  });

  /// Replaces the route of [add] by one with other points.
  void change(RoutePoint? Function(int i, RoutePoint point) other) {
    final whole = health.allRoutes.single;
    health.allRoutes = [
      HealthRoute(
        start: whole.start,
        end: whole.end,
        sourceId: watch,
        sourceName: 'Watch',
        points: [
          for (final (i, point) in whole.points.indexed) ?other(i, point),
        ],
      ),
    ];
  }

  testWidgets('a line breaks where the position jumped', (tester) async {
    add(altitude: false, heartRate: false);
    Future<int> lines() async {
      await open(tester);
      var count = 0;
      expect(
        chart(0),
        paints..everything((method, _) {
          if (method == #drawPath) count++;
          return true;
        }),
      );
      await tester.pumpWidget(const SizedBox());
      return count;
    }

    expect(await lines(), 1);
    change(
      (i, point) => RoutePoint(
        time: point.time,
        latitude: point.latitude,
        longitude: i == 60 ? 0.01 : 0,
      ),
    );
    expect(await lines(), 2);
  });

  testWidgets('small changes look small', (tester) async {
    Future<List<(double, double)>> scales(String sport) async {
      add(sport: sport);
      // 11.6 to 12.4 m.
      change(
        (i, point) => RoutePoint(
          time: point.time,
          latitude: point.latitude,
          longitude: 0,
          altitude: i.isEven ? 11.6 : 12.4,
        ),
      );
      health.allSamples[HealthKind.heartRate] = [
        sample(monday, 140),
        sample(monday.add(const Duration(minutes: 6)), 144),
      ];
      await open(tester);
      final result = [
        for (final chart in painters(tester)) (chart.lowest, chart.highest),
      ];
      await tester.pumpWidget(const SizedBox());
      return result;
    }

    Matcher spans(double lowest, double highest) => isA<(double, double)>()
        .having((scale) => scale.$1, 'lowest', closeTo(lowest, 0.05))
        .having((scale) => scale.$2, 'highest', closeTo(highest, 0.05));
    expect(await scales('running'), [
      spans(2, 22),
      spans(132, 152),
      spans(5.5, 6.5),
    ]);
    expect((await scales('biking')).last, spans(7.5, 12.5));
  });

  testWidgets('a larger change fills the chart', (tester) async {
    add();
    await open(tester);
    final chart = painters(tester).first;
    expect(chart.lowest, 10);
    expect(chart.highest, closeTo(110, 1e-9));
  });

  testWidgets('a short route below sea level', (tester) async {
    add(heartRate: false);
    change(
      (i, point) => i > 30
          ? null
          : RoutePoint(
              time: point.time,
              latitude: point.latitude,
              longitude: 0,
              altitude: i / 5 - 3,
            ),
    );
    await open(tester);
    expect(card(tester), startsWith('Curves|km 0.25 after 1:30|'));
    expect(card(tester), contains('Elevation -3 to 3 m|'));
    expect(card(tester), endsWith('0 km|0.1|0.2|0.3|0.4|0.5'));
  });

  testWidgets('large text has fewer marks on the axis', (tester) async {
    add();
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await open(tester);
    expect(card(tester), endsWith('0 km|1|2'));
  });

  group('a finger', () {
    testWidgets('moves one line through all curves', (tester) async {
      add();
      await open(tester);
      final area = tester.getRect(chart(1));
      final finger = await tester.startGesture(area.center);
      await finger.moveBy(const Offset(30, 0));
      await finger.moveTo(Offset(area.left + area.width * 0.75, area.top));
      await tester.pump();
      for (final painter in painters(tester)) {
        expect(painter.position, closeTo(0.75, 1e-6));
      }
      // The handle below the axis goes with it.
      final handle = find.byWidgetPredicate(
        (widget) => widget is Positioned && widget.top == -13,
      );
      expect(
        tester.getCenter(handle).dx,
        closeTo(area.left + area.width * 0.75, 1e-3),
      );
      expect(card(tester), contains('km 1.5 after 9:00|'));
      expect(card(tester), contains('Elevation 10–110 m|85 m|'));
      expect(card(tester), contains('|165 bpm|'));
      // Beyond the end it stays there.
      await finger.moveTo(Offset(area.right + 50, area.top));
      await finger.up();
      await tester.pumpAndSettle();
      expect(card(tester), contains('km 2.0 after 12:00|'));
      await tester.tapAt(Offset(area.left + area.width / 4, area.center.dy));
      await tester.pumpAndSettle();
      expect(card(tester), contains('km 0.5 after 3:00|'));
    });

    testWidgets('that moves up scrolls and leaves the line', (tester) async {
      add();
      await open(tester, size: const Size(390, 400));
      final before = tester.getTopLeft(chart(0)).dy;
      await tester.drag(find.byType(CourseCard), const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(chart(0)).dy, lessThan(before - 50));
      expect(painters(tester).first.position, 0.5);
    });
  });

  testWidgets('VoiceOver reads the curves and moves the line', (tester) async {
    final semantics = tester.ensureSemantics();
    add();
    await open(tester);
    for (final label in [
      'Elevation over 2.0 km: 10 to 110 m',
      'Heart rate over 2.0 km: 120 to 180 bpm',
      RegExp(r'^Pace over 2\.0 km: 6:00 /km; GAP over 2\.0 km: .* /km$'),
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: '$label');
    }
    final axis = find.semantics.byLabel('Position on the curves');
    SemanticsNode node() => axis.evaluate().single;
    expect(
      node().value,
      'Kilometer 1.0, after 6:00, Elevation 60 m, Heart rate 150 bpm, '
      'Pace 6:00 /km, GAP 4:37 /km',
    );
    expect(node().increasedValue, startsWith('Kilometer 1.1, after 6:36'));
    expect(node().decreasedValue, startsWith('Kilometer 0.9, after 5:24'));
    tester.semantics.increase(axis);
    await tester.pumpAndSettle();
    expect(painters(tester).first.position, closeTo(0.55, 1e-9));
    tester.semantics.decrease(axis);
    tester.semantics.decrease(axis);
    await tester.pumpAndSettle();
    expect(node().value, startsWith('Kilometer 0.9, after 5:24'));
    semantics.dispose();
  });

  testWidgets('VoiceOver reads minutes without a route', (tester) async {
    final semantics = tester.ensureSemantics();
    add(route: false);
    await open(tester);
    expect(
      find.bySemanticsLabel('Heart rate over 12:00: 120 to 180 bpm'),
      findsOneWidget,
    );
    expect(
      find.semantics.byLabel('Position on the curves').evaluate().single.value,
      'after 6:00, Heart rate 150 bpm',
    );
    semantics.dispose();
  });

  testWidgets('speaks German', (tester) async {
    add();
    await open(tester, language: 'de');
    expect(find.text('Laufen · Mo, 20. Mai · 08:00'), findsOneWidget);
    expect(
      card(tester),
      'Verlauf|km 1,0 nach 6:00|Höhe 10–110 m|60 m|'
      'Herzfrequenz 120–180 S/min|150 S/min|'
      'Tempo und GAP oben schneller|Tempo 6:00 /km|GAP 4:37 /km|'
      '0 km|0,5|1,0|1,5|2,0',
    );
  });

  testWidgets('wraps with large text on the narrowest iPhone', (tester) async {
    for (final scale in [1.94, 3.1]) {
      for (final heartRate in [true, false]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        add(heartRate: heartRate);
        await open(tester, language: 'de', size: const Size(320, 568));
        expect(tester.takeException(), isNull, reason: '$scale');
        await tester.drag(find.byType(ListView), const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$scale');
        await tester.pumpWidget(const SizedBox());
      }
    }
  });
}

/// The chart [index] from the top.
Finder chart(int index) => find
    .byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is CoursePainter,
    )
    .at(index);
