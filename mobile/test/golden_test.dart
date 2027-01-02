// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';

import 'fake_health.dart' hide sample;
import 'fake_health.dart' as fakes show sample;
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';
import 'training_in_drafts.dart';

/// The made-up activities of the drafts: day of December, sport, hour, minute, meters, seconds.
const sample = [
  (24, 'walking', 8, 31, 3100, 2194),
  (24, 'running', 7, 12, 8420, 2778),
  (23, 'biking', 14, 5, 31600, 5045),
  (21, 'running', 7, 20, 6050, 2042),
  (20, 'running', 9, 48, 14300, 4968),
  (18, 'running', 7, 15, 5200, 1706),
  (16, 'biking', 13, 40, 24800, 4110),
  (15, 'running', 7, 10, 7000, 2331),
  (13, 'running', 10, 2, 12600, 4435),
  (12, 'walking', 15, 20, 5400, 3812),
  (10, 'running', 7, 18, 6400, 2125),
  (8, 'running', 7, 14, 5800, 1938),
  (6, 'biking', 11, 30, 38200, 6240),
  (3, 'running', 7, 22, 6100, 2050),
  (1, 'running', 7, 11, 5000, 1690),
];

/// A loop around a made-up place, for the route of the activity [index] of [sample].
HealthRoute loop(int index, double east, double north) {
  final (day, _, hour, minute, _, seconds) = sample[index];
  final start = DateTime(2026, 12, day, hour, minute);
  final length = Duration(seconds: seconds);
  return HealthRoute(
    start: start,
    end: start.add(length),
    sourceId: watch,
    sourceName: 'Watch',
    points: [
      for (var i = 0; i <= 100; i++)
        RoutePoint(
          time: start.add(length * (i / 100)),
          latitude:
              north * sin(2 * pi * i / 100) + 0.0015 * sin(10 * pi * i / 100),
          longitude:
              east * cos(2 * pi * i / 100) + 0.002 * sin(6 * pi * i / 100),
        ),
    ],
  );
}

const screens = [
  ('01', 'month', 'Monat'),
  ('02', 'week', 'Woche'),
  ('03', 'day', 'Tag'),
];

void main() {
  for (final (number, name, label) in screens) {
    for (final brightness in Brightness.values) {
      testWidgets('screen $number, the $name, in ${brightness.name}', (
        tester,
      ) async {
        await tester.runAsync(loadGeist);
        WidgetsApp.debugAllowBannerOverride = false;
        addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        // The status bar and the home indicator of an iPhone of this size.
        tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
        tester.platformDispatcher.localesTestValue = [const Locale('de')];
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final health = FakeHealth()
          ..allWorkouts = [
            for (final (index, (day, sport, hour, minute, meters, seconds))
                in sample.indexed)
              workout(
                '$index',
                DateTime(2026, 12, day, hour, minute),
                sport: sport,
                distanceMeters: meters,
                length: Duration(seconds: seconds),
              ),
          ];
        health.allRoutes = [loop(0, 0.006, 0.004), loop(1, 0.013, 0.006)];
        // Above zone 2 in the run of today.
        health.allSamples = {
          HealthKind.heartRate: [
            for (var minute = 12; minute < 58; minute++)
              fakes.sample(DateTime(2026, 12, 24, 7, minute), 151),
          ],
        };
        health.stepsFrom = {DateTime(2026, 12, 24, 7, 15): 12669};
        await ownGoals(testStore, reachedInDrafts);
        await zonesInDrafts(testStore);
        await addTenKilometers(onIPhone(testStore));
        var now = DateTime(2026, 12, 24, 15);
        // The three the draft marks as new.
        await openedBefore(health, added: const {'0', '1', '2'});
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
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        now = now.add(const Duration(minutes: 4));
        await tester.pump(const Duration(seconds: 30));

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/$number-$name-${brightness.name}.png'),
        );
      });
    }
  }
}
