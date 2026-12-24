// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/main.dart';

import 'fake_health.dart';

/// Loads the fonts of the app; without this tests draw boxes instead of letters.
Future<void> loadFonts() async {
  Future<void> load(String family, List<String> assets) {
    final loader = FontLoader(family);
    for (final asset in assets) {
      loader.addFont(rootBundle.load(asset));
    }
    return loader.load();
  }

  await load('Geist', [
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold'])
      'assets/fonts/Geist-$weight.ttf',
  ]);
  await load('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
}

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

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('screen 01, the month, in ${brightness.name}', (tester) async {
      await tester.runAsync(loadFonts);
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
      var now = DateTime(2026, 12, 24, 15);
      await tester.pumpWidget(CompanionApp(source: health, now: () => now));
      await tester.pumpAndSettle();
      now = now.add(const Duration(minutes: 4));
      await tester.pump(const Duration(seconds: 30));

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/01-month-${brightness.name}.png'),
      );
    });
  }
}
