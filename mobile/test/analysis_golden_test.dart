// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/profile_store.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';

/// Screens 09 and 10 to compare with the drafts, with a made-up run like the one they show and runs
/// before it.
/// `flutter test --update-goldens test/analysis_golden_test.dart` draws the pictures again.
void main() {
  final start = DateTime(2026, 12, 24, 7, 12);
  const length = Duration(minutes: 46, seconds: 18);
  const meters = 8420.0;
  const count = 463;

  double altitude(double at) =>
      34 + 16 * sin(2 * pi * (1.4 * at - 0.38)) + 7 * sin(2 * pi * 4 * at);

  /// A circle around a made-up place, slower and faster in turn.
  HealthRoute circle(DateTime start) {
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

  List<HealthSample> beats(DateTime start, double most) => [
    for (var i = 0; i <= 200; i++)
      sample(
        start.add(length * (i / 200)),
        most - 40 * exp(-i / 18) + 5 * sin(i / 14),
      ),
  ];

  // Easier and harder weeks up to the day before the last one.
  final earlier = [
    for (var day = 88; day > 1; day -= day % 5 == 0 ? 3 : 2)
      (
        start: DateTime(2026, 12, 24 - day, 7, 12),
        most: 150 + 9 * sin(day / 9) + 5 * cos(day * 1.7),
      ),
  ];

  for (final (name, hasHeartRate, isScrolled, height) in [
    ('09-analysis', true, false, 844.0),
    ('09-analysis', true, true, 1010.0),
    ('10-analysis-no-heart-rate', false, false, 844.0),
  ]) {
    final picture = isScrolled ? '$name-scrolled' : name;
    for (final brightness in Brightness.values) {
      testWidgets('$picture in ${brightness.name}', (tester) async {
        await tester.runAsync(loadGeist);
        WidgetsApp.debugAllowBannerOverride = false;
        addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
        tester.view.physicalSize = Size(390, height);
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
            for (final (:start, most: _) in earlier)
              workout(
                'run ${start.toIso8601String()}',
                start,
                length: length,
                distanceMeters: 8400,
              ),
          ]
          ..allRoutes = [
            circle(start),
            for (final (:start, most: _) in earlier) circle(start),
          ]
          ..allSamples = {
            HealthKind.heartRate: [
              for (final (:start, :most) in earlier) ...beats(start, most),
              if (hasHeartRate) ...beats(start, 158),
            ],
          };
        await ProfileStore(testStore).save(
          Profile(
            today: start,
            entered: const {
              Detail.maximumHeartRate: 186,
              Detail.restingHeartRate: 52,
            },
          ),
        );
        await tester.pumpWidget(
          CompanionApp(
            providerKeychain: FakeProviderKeychain(),
            source: health,
            store: testStore,
            mac: noMac,
            tiles: noTiles,
            background: inTest,
            now: () => DateTime(2026, 12, 24, 15),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('8,42 km'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Auswertung'));
        await tester.pumpAndSettle();
        if (isScrolled) {
          await tester.drag(find.byType(ListView), const Offset(0, -2000));
          await tester.pumpAndSettle();
        }
        await expectLater(
          find.byType(CompanionApp),
          matchesGoldenFile('goldens/$picture-${brightness.name}.png'),
        );
      });
    }
  }
}
