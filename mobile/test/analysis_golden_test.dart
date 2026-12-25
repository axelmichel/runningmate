// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_store.dart';
import 'geist.dart';

/// Screens 09 and 10 to compare with the drafts, with a made-up run like the one they show.
/// `flutter test --update-goldens test/analysis_golden_test.dart` draws the pictures again.
void main() {
  final start = DateTime(2026, 12, 24, 7, 12);
  const length = Duration(minutes: 46, seconds: 18);
  const meters = 8420.0;
  const count = 463;

  double altitude(double at) =>
      34 + 16 * sin(2 * pi * (1.4 * at - 0.38)) + 7 * sin(2 * pi * 4 * at);

  /// A circle around a made-up place, slower and faster in turn.
  HealthRoute circle() {
    double done(double time) => time + 0.012 * sin(2 * pi * 4 * time);
    const radius = meters / 2 / pi / 111195;
    return HealthRoute(
      start: start,
      end: start.add(length),
      sourceId: watch,
      sourceName: 'Watch',
      points: [
        for (var i = 0; i <= count; i++)
          RoutePoint(
            time: start.add(length * (i / count)),
            latitude: radius * sin(2 * pi * done(i / count)),
            longitude: radius * cos(2 * pi * done(i / count)),
            altitude: altitude(done(i / count)),
          ),
      ],
    );
  }

  for (final (name, hasHeartRate) in [
    ('09-analysis', true),
    ('10-analysis-no-heart-rate', false),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets('$name in ${brightness.name}', (tester) async {
        await tester.runAsync(loadGeist);
        WidgetsApp.debugAllowBannerOverride = false;
        addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        // The status bar of the drafts.
        tester.view.padding = const FakeViewPadding(top: 47);
        tester.platformDispatcher.localesTestValue = [const Locale('de')];
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final health = FakeHealth()
          ..allWorkouts = [
            workout(
              'run',
              start,
              length: length,
              distanceMeters: meters.round(),
            ),
          ]
          ..allRoutes = [circle()]
          ..allSamples = {
            if (hasHeartRate)
              HealthKind.heartRate: [
                for (var i = 0; i <= 200; i++)
                  sample(
                    start.add(length * (i / 200)),
                    158 - 40 * exp(-i / 18) + 5 * sin(i / 14),
                  ),
              ],
          };
        await tester.pumpWidget(
          CompanionApp(
            source: health,
            store: testStore,
            mac: noMac,
            background: inTest,
            now: () => DateTime(2026, 12, 24, 15),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('8,42 km'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Auswertung'));
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(CompanionApp),
          matchesGoldenFile('goldens/$name-${brightness.name}.png'),
        );
      });
    }
  }
}
