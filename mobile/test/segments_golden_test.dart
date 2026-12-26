// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/map/map_store.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';
import 'map_golden_test.dart' show madeUpLoop;

/// The segments as screens 04, 05, 21 and 29 to 31 show them, with their made-up values.
/// `flutter test --update-goldens test/segments_golden_test.dart` draws the pictures again.
void main() {
  final now = DateTime(2026, 12, 24, 15);
  final start = DateTime(2026, 12, 24, 7, 12);
  const length = Duration(minutes: 46, seconds: 18);

  /// So many metres to the east and north, evenly uphill to the [heights].
  List<List<double>> course(
    List<(double east, double north)> corners,
    double meters,
    List<double> heights,
  ) {
    const parts = 60;
    final steps = [
      for (var i = 1; i < corners.length; i++)
        sqrt(
          pow(corners[i].$1 - corners[i - 1].$1, 2) +
              pow(corners[i].$2 - corners[i - 1].$2, 2),
        ),
    ];
    final total = steps.reduce((a, b) => a + b);
    double between(double from, double to, double share) =>
        from + (to - from) * share;
    return [
      for (var i = 0; i <= parts; i++)
        () {
          var left = total * i / parts;
          var corner = 0;
          while (corner < steps.length - 1 && left > steps[corner]) {
            left -= steps[corner++];
          }
          final share = min(1.0, left / steps[corner]);
          final height = i / parts * (heights.length - 1);
          final below = min(height.floor(), heights.length - 2);
          final (from, to) = (corners[corner], corners[corner + 1]);
          return [
            between(from.$2, to.$2, share) / 111195,
            between(from.$1, to.$1, share) / 111195,
            between(heights[below], heights[below + 1], height - below),
            meters * i / parts,
          ];
        }(),
    ];
  }

  for (final brightness in Brightness.values) {
    testWidgets('screens 04, 05, 21, 29, 30 and 31 in ${brightness.name}', (
      tester,
    ) async {
      await tester.runAsync(loadGeist);
      WidgetsApp.debugAllowBannerOverride = false;
      addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      tester.platformDispatcher.localesTestValue = [const Locale('de')];
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await MapStore(testStore).saveLoads(true);
      final health = FakeHealth()
        ..allWorkouts = [
          workout(
            'run',
            start,
            length: length,
            distanceMeters: 8420,
            sourceName: 'Apple Watch',
          ),
        ]
        ..allRoutes = [madeUpLoop()];
      final mac = FakeMac(now: () => now);

      /// Passes every [days] days, the last one in the run of today; the others are in activities of
      /// their own.
      List<EffortOnMac> passes(
        String name,
        List<int> seconds, {
        double from = 0,
        double to = 1,
        int days = 14,
        String sport = 'running',
      }) => [
        for (final (back, time) in seconds.reversed.indexed)
          () {
            final isToday = back == 0 && sport == 'running' && to > 1;
            final id = isToday ? 'run' : '$name$back';
            final at = isToday
                ? start
                : DateTime(2026, 12, 24 - back * days - (to > 1 ? 0 : 2), 17);
            if (!isToday) {
              health.allWorkouts.add(
                workout(id, at, sport: sport, distanceMeters: 6000),
              );
              mac.add(Origin.of(id), at);
            }
            return (
              activity: id,
              start: at,
              seconds: time.toDouble(),
              startKm: from,
              endKm: to,
            );
          }(),
      ];

      mac.segments.addAll([
        SegmentOnMac(
          1,
          'Parkanstieg',
          passes(
            'park',
            [425, 412, 391, 372, 404, 398, 383],
            from: 2.6,
            to: 3.65,
          ),
          points: course(
            const [
              (0, 0),
              (90, 110),
              (0, 420),
              (210, 520),
              (460, 520),
              (560, 660),
            ],
            1050,
            const [13, 17, 19, 23, 33, 45, 54],
          ),
        ),
        SegmentOnMac(
          2,
          'Lindenallee',
          passes(
            'alley',
            [440, 401, 405, 431, 433, 425, 418, 422, 436, 428, 441, 420],
            from: 6.1,
            to: 7.5,
            days: 7,
          ),
          meters: 1400,
          grade: -1.1,
          points: course(
            const [
              (700, 700),
              (460, 740),
              (330, 480),
              (400, 260),
              (330, 160),
              (60, 140),
              (0, 0),
            ],
            1400,
            const [40, 32, 25],
          ),
        ),
        SegmentOnMac(
          3,
          'Dorfhügel',
          passes('hill', [260, 229, 248, 238, 242]),
          meters: 620,
          grade: 5.8,
          points: course(
            const [
              (0, 0),
              (100, 20),
              (170, 80),
              (290, -20),
              (380, 90),
              (350, 220),
            ],
            620,
            const [20, 56],
          ),
        ),
        SegmentOnMac(
          4,
          'Kanalweg',
          passes('canal', [
            700,
            690,
            638,
            645,
            672,
            668,
            680,
            675,
            651,
          ], sport: 'biking'),
          view: 'Cycling',
          meters: 5200,
          grade: 0.1,
          points: course(
            const [
              (0, 0),
              (600, 200),
              (700, 900),
              (500, 1700),
              (700, 2600),
              (350, 3000),
            ],
            5200,
            const [20, 24, 21, 25],
          ),
        ),
      ]);
      await tester.pumpWidget(
        CompanionApp(
          providerKeychain: FakeProviderKeychain(),
          source: health,
          store: testStore,
          mac: mac.access,
          tiles: FakeTiles(),
          background: inTest,
          now: () => now,
        ),
      );
      await tester.pumpAndSettle();

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder.last);
        await tester.pumpAndSettle();
        await tester.tap(finder.last);
        await tester.pumpAndSettle();
      }

      Future<void> looksLike(String name) async {
        await drawMaps(tester);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/$name-${brightness.name}.png'),
        );
      }

      await tap(find.text('Mehr'));
      await tap(find.text('Strecken'));
      await looksLike('31-routes-empty');
      mac.pair();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        CompanionApp(
          providerKeychain: FakeProviderKeychain(),
          source: health,
          store: testStore,
          mac: mac.access,
          tiles: FakeTiles(),
          background: inTest,
          now: () => now,
        ),
      );
      await tester.pumpAndSettle();
      await tap(find.text('Mehr'));
      await looksLike('21-more');
      await tap(find.text('Strecken'));
      await looksLike('29-routes');
      await tap(find.text('Parkanstieg'));
      tester.view.physicalSize = const Size(390, 1200);
      await tester.pumpAndSettle();
      await looksLike('30-segment');
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await tap(find.textContaining('· zuletzt'));
      await tester.ensureVisible(find.text('Lindenallee').last);
      await tester.pumpAndSettle();
      await looksLike('04-activity-segments');
      await tap(find.text('Karte öffnen'));
      await looksLike('05-map-segments');
    });
  }
}
