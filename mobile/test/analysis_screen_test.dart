import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/fitness.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/training_effect.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/profile_store.dart';
import 'package:runningmate_companion/screens/activity_screen.dart';
import 'package:runningmate_companion/screens/analysis_screen.dart';
import 'package:runningmate_companion/screens/course_card.dart';
import 'package:runningmate_companion/screens/effect_card.dart';
import 'package:runningmate_companion/screens/first_read_card.dart';
import 'package:runningmate_companion/screens/fitness_card.dart';
import 'package:runningmate_companion/screens/messages.dart';
import 'package:runningmate_companion/screens/zones_card.dart';
import 'package:runningmate_companion/theme/colors.dart';
import 'package:runningmate_companion/widgets/app_card.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';

/// Whose peak EPOCs take as long as [gate] says.
class _SlowStore extends HealthStore {
  _SlowStore() : super(() async => memoryStore().database);

  Completer<void>? gate;
  int calculated = 0;

  @override
  Future<double?> calculatePeakEpoc(String id, HeartRateBasis basis) async {
    calculated++;
    await gate?.future;
    return super.calculatePeakEpoc(id, basis);
  }
}

void main() {
  final monday = DateTime(2030, 5, 20, 8);
  late FakeHealth health;

  /// What the user entered in the settings.
  late Map<Detail, Object> entered;
  setUp(() {
    health = FakeHealth();
    entered = {};
  });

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
    HealthStore? store,
  }) async {
    await tester.runAsync(loadGeist);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    testStore = store ?? memoryStore();
    await ProfileStore(testStore)
        .save(Profile(today: monday, entered: entered));
    await tester.pumpWidget(
      CompanionApp(
        providerKeychain: FakeProviderKeychain(),
        source: health,
        store: testStore,
        mac: noMac,
        tiles: noTiles,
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
    testWidgets('names what there is and leads to it and back', (tester) async {
      final semantics = tester.ensureSemantics();
      add();
      await openActivity(tester);
      expect(
        tester.getSemantics(find.text('Analysis')),
        matchesSemantics(
          label: 'Analysis\nCurves, zones, effect and fitness',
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
        (true, false, 'Curves and effect score'),
        (false, true, 'Curves, zones and effect'),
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
      await tester.tap(find.byTooltip('Next activity'));
      await tester.pump();
      expect(find.text('Analysis'), findsNothing);
      // Whether it has an analysis is not known yet.
      expect(find.byType(EffectCard), findsNothing);
      // Back before the yoga was read: its answer changes nothing.
      health.detailsGate = null;
      await tester.tap(find.byTooltip('Previous activity'));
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
        find.text(
          'Zones and training effect are only there for activities with heart rate.',
        ),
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

  /// Adds runs like that of [add], this many days before it.
  void addEarlier(List<int> days, {double bpm = 150}) {
    for (final day in days) {
      final start = monday.subtract(Duration(days: day));
      health.allWorkouts.add(
        workout(
          'before $day',
          start,
          length: const Duration(minutes: 12),
          distanceMeters: 1990,
        ),
      );
      health.allRoutes.add(twoKilometers(from: start));
      health.allSamples[HealthKind.heartRate]!.addAll([
        for (var i = 0; i < 60; i++)
          sample(start.add(Duration(seconds: 12 * i)), bpm),
      ]);
    }
  }

  /// Every text of the only [card], as one.
  String textsOf(WidgetTester tester, Type card) => [
    for (final text in tester.widgetList<RichText>(
      find.descendant(of: find.byType(card), matching: find.byType(RichText)),
    ))
      text.text.toPlainText(includePlaceholders: false),
  ].join('|');

  List<FitnessDay> trendOf(WidgetTester tester) =>
      tester.widget<FitnessCard>(find.byType(FitnessCard)).trend;

  const tall = Size(390, 3000);
  const known = {Detail.maximumHeartRate: 190};

  group('the lower part:', () {
    testWidgets('zones, effect and trend of a run', (tester) async {
      entered = known;
      // Of the day before; that of the day after does not count.
      health.allSamples[HealthKind.restingHeartRate] = [
        sample(monday.subtract(const Duration(days: 1)), 60),
        sample(monday.add(const Duration(days: 1)), 90),
      ];
      add();
      addEarlier([3, 10]);
      await open(tester, size: tall);
      // 720 seconds from 120 to 180 bpm.
      final zones = textsOf(tester, ZonesCard);
      expect(zones, startsWith('Heart rate zones|Average 150 bpm|Zone 5|'));
      expect(zones, contains('Zone 5|172–190|'));
      expect(zones, contains('Zone 1|95–114|0:00|0%'));
      final effect = textsOf(tester, EffectCard);
      expect(effect, startsWith('Training effect|Aerobic|'));
      expect(effect, contains('|Recovery time|'));
      expect(effect, contains(' ml/kg|'));
      expect(effect, contains('|Effect score|'));
      // Only the VO2max is not known.
      expect(
        effect,
        endsWith('Rated for an average fitness, as there is no VO2max.'),
      );
      expect(effect, isNot(contains('assumed')));
      expect(
        tester
            .widget<EffectCard>(find.byType(EffectCard))
            .effect!
            .basis
            .resting,
        60,
      );
      final trend = textsOf(tester, FitnessCard);
      expect(trend, startsWith('Fitness trend|90 days to May 20|Fitness|'));
      expect(trend, contains('|Mar|Apr|May|'));
      expect(trend, isNot(contains('does not count')));
      expect(find.byType(FirstReadCard), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('the heart rate has the colours of the zones', (tester) async {
      add();
      await open(tester, size: tall);
      // Of the assumed maximum.
      expect(painters(tester)[1].bands.first.upTo, 108);
      await tester.pumpWidget(const SizedBox());
      entered = known;
      await open(tester, size: tall);
      final [elevation, heartRate, pace] = painters(tester);
      expect([...elevation.bands, ...pace.bands], isEmpty);
      final colors = AppColors.light.routeGradient;
      expect(heartRate.bands, [
        (upTo: 114, color: colors[0]),
        (upTo: 133, color: colors[1]),
        (upTo: 152, color: colors[2]),
        (upTo: 171, color: colors[3]),
        (upTo: double.infinity, color: colors[4]),
      ]);
    });

    testWidgets('says what was assumed', (tester) async {
      add();
      await open(tester, size: tall);
      final assumed = textsOf(tester, EffectCard);
      expect(assumed, contains('|Maximum heart rate assumed: 180 bpm.|'));
      expect(assumed, contains('|Resting heart rate assumed: 60 bpm.|'));
      await tester.pumpWidget(const SizedBox());
      entered = {Detail.birthday: DateTime(1980, 1, 1), Detail.sex: Sex.male};
      health.allSamples[HealthKind.vo2max] = [
        sample(monday.subtract(const Duration(days: 5)), 48.25),
        // After the activity.
        sample(monday.add(const Duration(days: 1)), 60),
      ];
      await open(tester, size: tall);
      final other = textsOf(tester, EffectCard);
      expect(
        other,
        contains('|Maximum heart rate estimated from age and sex: 173 bpm.|'),
      );
      expect(other, endsWith('|VO2max 48.3 from Apple Health.'));
    });

    testWidgets('estimates the VO2max from the heart rate of the runs', (
      tester,
    ) async {
      entered = known;
      add();
      // 4 km in 24 minutes at 140 bpm.
      final start = monday.subtract(const Duration(days: 3));
      const length = Duration(minutes: 24);
      health.allWorkouts.add(
        workout('before', start, length: length, distanceMeters: 4000),
      );
      health.allRoutes.add(
        HealthRoute(
          start: start,
          end: start.add(length),
          sourceId: watch,
          sourceName: 'Watch',
          points: [
            for (var i = 0; i <= 240; i++)
              RoutePoint(
                time: start.add(Duration(seconds: 6 * i)),
                latitude: i * 4000 / 240 / 110574,
                longitude: 0,
                altitude: 10,
              ),
          ],
        ),
      );
      health.allSamples[HealthKind.heartRate]!.addAll([
        for (var i = 0; i < 120; i++)
          sample(start.add(Duration(seconds: 12 * i)), 140),
      ]);
      health.allSamples[HealthKind.restingHeartRate] = [sample(start, 45)];
      // Too old to count.
      health.allSamples[HealthKind.vo2max] = [
        sample(monday.subtract(const Duration(days: 91)), 48),
      ];
      await open(tester, size: tall);
      // (3.5 + 0.2 · 166.7 m/min) / (95 / 145).
      expect(
        textsOf(tester, EffectCard),
        endsWith('|VO2max 56.2, estimated from heart rate.'),
      );
    });

    testWidgets('no trend counts a run without heart rate', (tester) async {
      entered = known;
      add(heartRate: false);
      addEarlier([3, 10]);
      await open(tester, size: tall);
      expect(find.text('No heart rate'), findsOneWidget);
      expect(find.byType(ZonesCard), findsNothing);
      expect(
        textsOf(tester, EffectCard),
        'Effect score|The effect score is only calculated with heart rate and a '
        'route with altitude.',
      );
      expect(
        textsOf(tester, FitnessCard),
        endsWith('This activity does not count here, as it has no heart rate.'),
      );
    });

    testWidgets('nothing of a trend without any training', (tester) async {
      add(heartRate: false);
      await open(tester, size: tall);
      expect(find.byType(FitnessCard), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('heart rate that does not fit the route', (tester) async {
      entered = known;
      add();
      // The route begins when the heart rate has ended.
      health.allSamples[HealthKind.heartRate] = [
        sample(monday.add(const Duration(seconds: 5)), 140),
      ];
      health.allRoutes = [
        HealthRoute(
          start: monday.add(const Duration(minutes: 1)),
          end: monday.add(const Duration(minutes: 12)),
          sourceId: watch,
          sourceName: 'Watch',
          points: health.allRoutes.single.points.sublist(10),
        ),
      ];
      await open(tester, size: tall);
      expect(find.text('No heart rate along the route'), findsOneWidget);
      expect(textsOf(tester, EffectCard), startsWith('Effect score|'));
    });

    testWidgets('without a route there is no score, but it counts', (
      tester,
    ) async {
      entered = known;
      add(sport: 'running_treadmill', route: false);
      addEarlier([3]);
      await open(tester, size: tall);
      expect(textsOf(tester, ZonesCard), contains('Average 150 bpm'));
      expect(
        textsOf(tester, EffectCard),
        contains('|The effect score needs a route with altitude.|'),
      );
      expect(textsOf(tester, FitnessCard), isNot(contains('does not count')));
      final trend = trendOf(tester);
      expect(trend.last.fitness, greaterThan(trend[2].fitness));
    });

    testWidgets('points far apart', (tester) async {
      entered = known;
      add();
      change((i, point) => i % 6 == 0 ? point : null);
      await open(tester, size: tall);
      expect(
        textsOf(tester, ZonesCard),
        endsWith('too far apart to count the time in each zone.'),
      );
      expect(
        textsOf(tester, EffectCard),
        contains('|Calculated from averages per kilometre section'),
      );
    });

    testWidgets('reads the activities before it with progress', (tester) async {
      entered = known;
      add();
      addEarlier([3, 120]);
      await openActivity(tester, size: tall);
      final gate = health.detailsGate = Completer<void>();
      await tester.tap(find.text('Analysis'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ZonesCard), findsOneWidget);
      expect(find.byType(EffectCard), findsNothing);
      expect(find.byType(FirstReadCard), findsOneWidget);
      health.detailsGate = null;
      final last = health.detailsGate = Completer<void>();
      gate.complete();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      // The last 90 days are enough for the effect, not for the trend.
      expect(find.byType(EffectCard), findsOneWidget);
      expect(find.byType(FitnessCard), findsNothing);
      expect(
        textsOf(tester, FirstReadCard),
        'Reading your earlier activities with their heart rate once, back to '
        'May 2030 so far',
      );
      last.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FitnessCard), findsOneWidget);
      expect(find.byType(FirstReadCard), findsNothing);
    });

    testWidgets('waits until all activities were read', (tester) async {
      entered = known;
      add();
      addEarlier([3, 120]);
      final gate = health.historyGate = Completer<void>();
      await openActivity(tester, size: tall);
      await tester.tap(find.text('Analysis'));
      await tester.pumpAndSettle();
      expect(find.byType(EffectCard), findsNothing);
      expect(
        textsOf(tester, FirstReadCard),
        startsWith('Reading all your activities once'),
      );
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(EffectCard), findsOneWidget);
      expect(find.byType(FitnessCard), findsOneWidget);
    });

    testWidgets('the effect does not wait for the oldest activities', (
      tester,
    ) async {
      entered = known;
      add();
      addEarlier([3, 200]);
      // The reads go back month by month; this one is before the last 90 days.
      final gate = Completer<void>();
      health.onRead = () {
        final last = health.workoutRanges.lastOrNull?.$1;
        if (last != null && last.isBefore(DateTime(2030, 2, 2))) {
          health.historyGate = gate;
        }
      };
      await openActivity(tester, size: tall);
      await tester.tap(find.text('Analysis'));
      await tester.pumpAndSettle();
      expect(find.byType(EffectCard), findsOneWidget);
      expect(find.byType(FitnessCard), findsNothing);
      expect(
        textsOf(tester, FirstReadCard),
        startsWith('Reading all your activities once'),
      );
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FitnessCard), findsOneWidget);
    });

    testWidgets('does not read what came after it', (tester) async {
      add();
      addEarlier([-1]);
      await open(tester, size: tall);
      expect(find.byType(FitnessCard), findsOneWidget);
      expect(health.heartRateReads, 1);
    });

    testWidgets('says why the activities before it could not be read, and goes '
        'on after pulling down', (tester) async {
      entered = known;
      add();
      addEarlier([3]);
      await openActivity(tester, size: tall);
      health.routesError = const FormatException('broken');
      await tester.tap(find.text('Analysis'));
      await tester.pumpAndSettle();
      expect(find.byType(ReadError), findsOneWidget);
      expect(find.byType(ZonesCard), findsOneWidget);
      expect(find.byType(EffectCard), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      health.routesError = null;
      await tester.fling(find.byType(ListView), const Offset(0, 1000), 1000);
      await tester.pumpAndSettle();
      expect(find.byType(ReadError), findsNothing);
      expect(find.byType(EffectCard), findsOneWidget);
      expect(find.byType(FitnessCard), findsOneWidget);
    });

    testWidgets('says that Apple Health could not be read, without a bar that '
        'would never end', (tester) async {
      entered = known;
      add();
      addEarlier([3, 120]);
      final gate = health.historyGate = Completer<void>();
      await openActivity(tester, size: tall);
      await tester.tap(find.text('Analysis'));
      await tester.pumpAndSettle();
      expect(find.byType(FirstReadCard), findsOneWidget);
      health.historyError = const FormatException('broken');
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(ReadError), findsOneWidget);
      expect(find.byType(FirstReadCard), findsNothing);
      expect(find.byType(ZonesCard), findsOneWidget);
    });

    testWidgets('stops reading when it is left', (tester) async {
      add();
      addEarlier([3, 5, 7, 9]);
      await openActivity(tester, size: tall);
      final gate = health.detailsGate = Completer<void>();
      await tester.tap(find.text('Analysis'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final reads = health.routeReads;
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalysisScreen), findsNothing);
      health.detailsGate = null;
      gate.complete();
      await tester.pumpAndSettle();
      expect(health.routeReads, reads);
    });

    /// Opens the analysis while the first of three peak EPOCs is calculated.
    Future<({_SlowStore store, Completer<void> gate})> openSlowly(
      WidgetTester tester,
    ) async {
      entered = known;
      add();
      addEarlier([3, 120]);
      final store = _SlowStore();
      await openActivity(tester, size: tall, store: store);
      final gate = store.gate = Completer<void>();
      await tester.tap(find.text('Analysis'));
      await tester.pumpAndSettle();
      expect(store.calculated, 1);
      expect(find.byType(EffectCard), findsOneWidget);
      expect(find.byType(FitnessCard), findsNothing);
      return (store: store, gate: gate);
    }

    testWidgets('shows how far the load of the activities is', (tester) async {
      final (:store, :gate) = await openSlowly(tester);
      final last = store.gate = Completer<void>();
      gate.complete();
      await tester.pumpAndSettle();
      expect(store.calculated, 2);
      final card = tester.widget<FirstReadCard>(find.byType(FirstReadCard));
      expect(card.share, closeTo(1 / 3, 1e-9));
      last.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FirstReadCard), findsNothing);
      expect(trendOf(tester), hasLength(91));
    });

    testWidgets('stops calculating the load when it is left', (tester) async {
      final (:store, :gate) = await openSlowly(tester);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalysisScreen), findsNothing);
      gate.complete();
      await tester.pumpAndSettle();
      expect(store.calculated, 1);
    });

    testWidgets('shows no trend of a load that is no longer right', (
      tester,
    ) async {
      final (:store, :gate) = await openSlowly(tester);
      final newer = store.gate = Completer<void>();
      final screen = tester.widget<AnalysisScreen>(find.byType(AnalysisScreen));
      await screen.profile.enter(Detail.maximumHeartRate, 170);
      await tester.pumpAndSettle();
      expect(store.calculated, 2);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FitnessCard), findsNothing);
      newer.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FitnessCard), findsOneWidget);
    });

    testWidgets('a locked iPhone is no error', (tester) async {
      add();
      addEarlier([3]);
      await openActivity(tester, size: tall);
      health.routesError = const HealthLocked();
      await tester.tap(find.text('Analysis'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ReadError), findsNothing);
      expect(find.byType(FirstReadCard), findsOneWidget);
      health.routesError = null;
      for (final state in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.byType(FitnessCard), findsOneWidget);
    });

    testWidgets('an activity found later joins the trend', (tester) async {
      entered = known;
      add();
      await open(tester, size: tall);
      expect(trendOf(tester), hasLength(1));
      addEarlier([3]);
      await tester.fling(find.byType(ListView), const Offset(0, 1000), 1000);
      await tester.pumpAndSettle();
      // With the two rest days between.
      expect(trendOf(tester), hasLength(4));
    });

    testWidgets('a rest day lowers the trend, and so does one without heart '
        'rate', (tester) async {
      entered = known;
      add(heartRate: false);
      addEarlier([3, 200]);
      await open(tester, size: tall);
      final trend = trendOf(tester);
      // 90 days and the day itself, from the curve that began before them.
      expect(trend, hasLength(91));
      expect(trend.first.fitness, greaterThan(0));
      expect(trend[87].fitness, greaterThan(trend[86].fitness));
      expect(trend[88].fitness, lessThan(trend[87].fitness));
      expect(trend.last.fitness, lessThan(trend[88].fitness));
      expect(trend.last.fatigue, lessThan(trend[88].fatigue));
    });

    testWidgets('the trend follows the maximum and resting heart rate', (
      tester,
    ) async {
      entered = known;
      add();
      addEarlier([3]);
      await open(tester, size: tall);
      // The days up to the last are only those of the activity before.
      final first = trendOf(tester)[0].fitness;
      final screen = tester.widget<AnalysisScreen>(find.byType(AnalysisScreen));
      await screen.profile.enter(Detail.maximumHeartRate, 170);
      await tester.pumpAndSettle();
      final higher = trendOf(tester)[0].fitness;
      expect(higher, greaterThan(first));
      health.allSamples[HealthKind.restingHeartRate] = [
        sample(monday.subtract(const Duration(days: 5)), 80),
      ];
      await tester.fling(find.byType(ListView), const Offset(0, 1000), 1000);
      await tester.pumpAndSettle();
      expect(trendOf(tester)[0].fitness, lessThan(higher));
    });

    testWidgets('VoiceOver reads effect, score and charts', (tester) async {
      final semantics = tester.ensureSemantics();
      entered = known;
      add();
      await open(tester, size: tall);
      for (final label in [
        RegExp(r'^Zone 4\n153–171\n\d+:\d\d\n\d+%$'),
        RegExp(r'^Aerobic: \d\.\d of 5, [A-Z]'),
        RegExp(r'^Effect score \d+ of 12$'),
        'Fitness and fatigue over 90 days',
        'Form over 90 days',
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: '$label');
      }
      semantics.dispose();
    });

    testWidgets('speaks German', (tester) async {
      add();
      addEarlier([3]);
      await open(tester, language: 'de', size: tall);
      final effect = textsOf(tester, EffectCard);
      expect(effect, startsWith('Trainingseffekt|Aerob|'));
      expect(effect, contains('|Maximalpuls angenommen: 180 S/min.|'));
      expect(effect, contains('|Ruhepuls angenommen: 60 S/min.|'));
      expect(
        textsOf(tester, FitnessCard),
        startsWith('Fitness-Trend|90 Tage bis 20. Mai|Fitness|'),
      );
    });

    testWidgets('fits with large text on the narrowest iPhone', (tester) async {
      for (final scale in [1.94, 3.1]) {
        for (final details in [known, <Detail, Object>{}]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          entered = details;
          add();
          addEarlier([3]);
          await open(tester, language: 'de', size: const Size(320, 7000));
          expect(find.byType(FitnessCard), findsOneWidget);
          expect(tester.takeException(), isNull, reason: '$scale');
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  });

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

  testWidgets('a change of 5 ml/kg fills the charts of the trend', (
    tester,
  ) async {
    Future<Finder> drawn(CustomPainter painter) async {
      await tester.pumpWidget(
        Center(
          child: CustomPaint(painter: painter, size: const Size(100, 58)),
        ),
      );
      return find.byType(CustomPaint);
    }

    const one = Color(0xff112233);
    const two = Color(0xff445566);
    expect(
      await drawn(
        const FitnessPainter(
          [(at: 0, fitness: 10, fatigue: 15)],
          fitness: one,
          fatigue: two,
          grid: one,
        ),
      ),
      paints
        ..circle(y: 4, color: two)
        ..circle(y: 54, color: one),
    );
    expect(
      await drawn(
        const FormPainter([(at: 0, form: -5)], color: two, grid: one),
      ),
      paints
        ..line(color: one)
        ..line(p1: const Offset(0, 2), p2: const Offset(0, 56), color: two),
    );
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
