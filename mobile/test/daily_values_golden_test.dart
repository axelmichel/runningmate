// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_store.dart';
import 'geist.dart';

/// Made-up values that swing around [middle].
double around(double middle, double width, int day, int seed) =>
    middle +
    width * 0.6 * sin(day * 0.07 + seed) +
    width * 0.6 * sin(day * day * 1.3 + seed);

/// The daily values of [count] days up to December 24, 2026.
FakeHealth madeUp(int count) {
  final health = FakeHealth();
  const usual = [
    0, 0, 0, 0, 0, 0, 147, 367, 588, 441, 367, 367, //
    661, 588, 367, 367, 514, 735, 735, 514, 294, 220, 73, 0,
  ];
  final samples = <HealthKind, List<HealthSampleOf>>{};
  void add(HealthKind kind, DateTime at, double value) =>
      samples.putIfAbsent(kind, () => []).add((at, value));
  for (var back = 0; back < count; back++) {
    final day = DateTime(2026, 12, 24 - back);
    DateTime at(int hour, [int minute = 0]) =>
        DateTime(day.year, day.month, day.day, hour, minute);
    for (final (hour, steps) in usual.indexed) {
      if (back == 0 && hour > 9 || steps == 0) continue;
      health.stepsFrom[at(hour, 5)] = (steps * around(1, 0.4, back + hour, 1))
          .round();
    }
    health.sleep.add(
      entry(
        DateTime(day.year, day.month, day.day - 1, 23, 5),
        length: Duration(minutes: around(445, 35, back, 2).round()),
      ),
    );
    add(HealthKind.restingHeartRate, at(7), around(52, 2, back, 3));
    add(HealthKind.hrv, at(6), around(50, 7, back, 4));
    if (back % 3 == 1) add(HealthKind.weight, at(7), around(72, 0.6, back, 5));
    if (back % 2 == 0) {
      final start = back == 0
          ? at(7, 12)
          : at([7, 12, 17, 18, 9][back % 5], 12);
      final minutes = 40 + back % 5 * 6;
      add(HealthKind.vo2max, start, around(48.2, 0.5, back, 6));
      health.allWorkouts.add(
        workout(
          'run$back',
          start,
          distanceMeters: 7000 + back % 5 * 1200,
          length: Duration(minutes: minutes),
        ),
      );
      health.stepsFrom[start.add(const Duration(minutes: 1))] = 160 * minutes;
    }
  }
  health
    ..allWorkouts.add(
      workout(
        'walk',
        DateTime(2026, 12, 24, 8, 31),
        sport: 'walking',
        distanceMeters: 3100,
        length: const Duration(minutes: 37),
      ),
    )
    ..stepsFrom[DateTime(2026, 12, 24, 8, 32)] = 4030
    ..allSamples = {
      for (final MapEntry(key: kind, :value) in samples.entries)
        kind: [for (final (at, value) in value) sample(at, value)],
    };
  return health;
}

typedef HealthSampleOf = (DateTime, double);

const screens = [
  ('11-values-day', 'Tag', 1077.0),
  ('12-values-week', 'Woche', 1207.0),
  ('13-values-month', 'Monat', 1117.0),
  ('14-values-trend', 'Trend anzeigen', 844.0),
];

void main() {
  for (final (name, label, height) in screens) {
    for (final brightness in Brightness.values) {
      testWidgets('screen $name in ${brightness.name}', (tester) async {
        await tester.runAsync(loadGeist);
        WidgetsApp.debugAllowBannerOverride = false;
        addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
        tester.view.physicalSize = Size(390, height);
        tester.view.devicePixelRatio = 1;
        // The status bar and the home indicator of an iPhone.
        tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
        tester.platformDispatcher.localesTestValue = [const Locale('de')];
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        var now = DateTime(2026, 12, 24, 9, 24);
        await tester.pumpWidget(
          CompanionApp(
            source: madeUp(200),
            store: testStore,
            mac: noMac,
            background: inTest,
            now: () => now,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tageswerte'));
        await tester.pumpAndSettle();
        if (label == 'Trend anzeigen') {
          await tester.tap(find.text('Monat'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Ruhepuls'));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        now = now.add(const Duration(minutes: 4));
        await tester.pump(const Duration(seconds: 30));
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/$name-${brightness.name}.png'),
        );
      });
    }
  }
}
