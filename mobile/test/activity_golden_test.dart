import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';
import 'training_in_drafts.dart';

/// Screen 04 to compare with the drafts, with the made-up day they show.
/// `flutter test --update-goldens test/activity_golden_test.dart` draws the pictures again.
void main() {
  final start = DateTime(2026, 12, 24, 7, 12);
  const length = Duration(minutes: 46, seconds: 18);

  /// A loop around a made-up place, over a hill.
  HealthRoute loop() => HealthRoute(
    start: start,
    end: start.add(length),
    sourceId: watch,
    sourceName: 'Watch',
    points: [
      for (var i = 0; i <= 200; i++)
        RoutePoint(
          time: start.add(length * (i / 200)),
          latitude:
              0.006 * sin(2 * pi * i / 200) + 0.0015 * sin(10 * pi * i / 200),
          longitude:
              0.013 * cos(2 * pi * i / 200) + 0.002 * sin(6 * pi * i / 200),
          altitude: 100 - 43 * cos(2 * pi * i / 200),
        ),
    ],
  );

  FakeHealth sampleDay() => FakeHealth()
    ..allWorkouts = [
      for (final (day, hour, sport, meters) in [
        (24, 8, 'walking', 3100),
        (23, 14, 'biking', 31600),
        (21, 7, 'running', 6050),
        (20, 9, 'running', 14300),
      ])
        workout(
          '$day $sport',
          DateTime(2026, 12, day, hour),
          sport: sport,
          distanceMeters: meters,
        ),
      workout(
        'run',
        start,
        length: length,
        distanceMeters: 8420,
        energyKcal: 612,
        sourceName: 'Apple Watch',
      ),
    ]
    ..allRoutes = [loop()]
    ..allSamples = {
      HealthKind.heartRate: [
        for (var i = 0; i < 100; i++)
          sample(
            start.add(length * (i / 100)),
            168 - 50 * exp(-i / 12) - 9 * pow(sin(i / 9), 2),
          ),
      ],
    };

  for (final brightness in Brightness.values) {
    testWidgets(
      'activity in ${brightness.name} mode',
      (tester) async {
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
        final now = DateTime(2026, 12, 24, 15);
        await ownGoals(testStore, reachedInDrafts);
        await zonesInDrafts(testStore);
        await addTenKilometers(onIPhone(testStore));
        await tester.pumpWidget(
          CompanionApp(
            providers: withFakeGarmin(),
            providerKeychain: await connectedGarmin(testStore, now),
            source: sampleDay(),
            store: testStore,
            mac: noMac,
            tiles: noTiles,
            background: inTest,
            now: () => now,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('8,42 km'));
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(CompanionApp),
          matchesGoldenFile('goldens/04-activity-${brightness.name}.png'),
        );
        // The rest of the screen, below the fold.
        await tester.drag(find.byType(ListView), const Offset(0, -2000));
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(CompanionApp),
          matchesGoldenFile(
            'goldens/04-activity-${brightness.name}-scrolled.png',
          ),
        );
      },
      // Text is drawn differently on macOS, where the TestFlight build runs the tests.
      skip: !Platform.isLinux,
    );
  }
}
