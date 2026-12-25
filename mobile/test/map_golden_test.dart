// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/map/map_store.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';

/// Screen 05 to compare with the drafts, and the previews on the map in screens 03 and 04. Map and
/// route are made up.
void main() {
  final start = DateTime(2026, 12, 24, 7, 12);
  const length = Duration(minutes: 46, seconds: 18);
  const count = 1389;

  /// A loop of 8.4 km in the middle of the made-up map. It is run faster and slower.
  HealthRoute loop() {
    var run = 0.0;
    final points = <RoutePoint>[];
    for (var i = 0; i <= count; i++) {
      final angle = 2 * pi * run / count;
      final far = 1 + 0.12 * sin(5 * angle) + 0.05 * cos(9 * angle);
      points.add(
        RoutePoint(
          time: start.add(length * (i / count)),
          latitude: 0.0107 * far * sin(angle),
          longitude: -0.0105 * far * cos(angle),
          altitude: 35 + 20 * sin(3 * angle) + 3 * sin(11 * angle),
        ),
      );
      run += 1 + 0.18 * sin(12 * pi * i / count);
    }
    return HealthRoute(
      start: start,
      end: start.add(length),
      sourceId: watch,
      sourceName: 'Watch',
      points: points,
    );
  }

  for (final brightness in Brightness.values) {
    testWidgets('screen 05 and the previews in ${brightness.name}', (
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
      await tester.pumpWidget(
        CompanionApp(
          providerKeychain: FakeProviderKeychain(),
          source: FakeHealth()
            ..allWorkouts = [
              workout(
                'run',
                start,
                length: length,
                distanceMeters: 8420,
                sourceName: 'Apple Watch',
              ),
            ]
            ..allRoutes = [loop()]
            ..allSamples = {
              HealthKind.heartRate: [
                for (var i = 0; i < 300; i++)
                  sample(
                    start.add(length * (i / 300)),
                    168 - 50 * exp(-i / 36) - 9 * pow(sin(i / 27), 2),
                  ),
              ],
            },
          store: testStore,
          mac: noMac,
          tiles: FakeTiles(),
          background: inTest,
          now: () => DateTime(2026, 12, 24, 15),
        ),
      );
      Future<void> looksLike(String name) async {
        await drawMaps(tester);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/$name-${brightness.name}.png'),
        );
      }

      await tester.pumpAndSettle();
      await tester.tap(find.text('Tag'));
      await tester.pumpAndSettle();
      await looksLike('03-day-map');
      await tester.tap(find.text('Laufen'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await looksLike('04-activity-map');
      await tester.tap(find.text('Karte öffnen'));
      await tester.pumpAndSettle();
      await looksLike('05-map');
      await tester.tap(find.text('Puls'));
      await tester.pumpAndSettle();
      await looksLike('05-map-heart-rate');
      await tester.tap(find.text('Höhe'));
      await tester.pumpAndSettle();
      await looksLike('05-map-elevation');
    });
  }
}
