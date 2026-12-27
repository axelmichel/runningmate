// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';

/// The steps to a new training plan as screens 24, 36 and 37 show them, with the made-up values of the
/// drafts.
/// `flutter test --update-goldens test/new_plan_golden_test.dart` draws the pictures again.
void main() {
  for (final brightness in Brightness.values) {
    Future<void> expectScreen(String name) => expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name-${brightness.name}.png'),
    );

    Future<void> tap(WidgetTester tester, String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    /// Runs of [meters] each, evenly over the 8 weeks before [now].
    Future<void> open(
      WidgetTester tester, {
      required DateTime now,
      required List<int> meters,
      double? vo2max,
    }) async {
      await tester.runAsync(loadGeist);
      WidgetsApp.debugAllowBannerOverride = false;
      addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
      tester.view.physicalSize = const Size(390, 881);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      tester.platformDispatcher.localesTestValue = [const Locale('de')];
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final health = FakeHealth()
        ..allWorkouts = [
          for (final (index, length) in meters.indexed)
            workout(
              '$index',
              now.subtract(
                Duration(hours: 24 + index * 54 * 24 ~/ meters.length),
              ),
              distanceMeters: length,
              length: Duration(seconds: length * 360 ~/ 1000),
            ),
        ]
        ..allSamples = {
          HealthKind.vo2max: [
            if (vo2max != null)
              sample(now.subtract(const Duration(days: 3)), vo2max),
          ],
        };
      await tester.pumpWidget(
        CompanionApp(
          providerKeychain: FakeProviderKeychain(),
          source: health,
          store: testStore,
          mac: FakeMac(now: () => now).access,
          tiles: noTiles,
          background: inTest,
          now: () => now,
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Mehr');
      await tap(tester, 'Training');
      await tap(tester, 'Trainingsplan erstellen');
    }

    Future<void> targetTime(WidgetTester tester, String time) async {
      await tester.enterText(find.byType(TextField), time);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    }

    /// 20 km a week with 2.6 runs, the longest of 14.1 km.
    const often = [
      14100, 9000, 9000, 9000, 9000, 9000, 7000, 7000, 7000, 7000, 7000, //
      7000, 7000, 7000, 7000, 7000, 7000, 6500, 6400, 5000, 5000,
    ];

    testWidgets('screens 24, 24b and 24c in ${brightness.name}', (
      tester,
    ) async {
      await open(
        tester,
        now: DateTime(2026, 11, 26, 15),
        meters: often,
        vo2max: 48,
      );
      await targetTime(tester, '45:00');
      await expectScreen('24-new-plan');
      await tap(tester, 'Weiter');
      await expectScreen('24b-new-plan-days');
      await tap(tester, 'Weiter');
      tester.view.physicalSize = const Size(390, 984);
      await tester.pumpAndSettle();
      await expectScreen('24c-new-plan-preview');
    });

    testWidgets('screen 36 in ${brightness.name}', (tester) async {
      await open(
        tester,
        now: DateTime(2026, 12, 24, 15),
        meters: often,
        vo2max: 48,
      );
      await targetTime(tester, '38:00');
      await tap(tester, 'Weiter');
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('−'));
        await tester.pumpAndSettle();
      }
      await tap(tester, 'Weiter');
      tester.view.physicalSize = const Size(390, 978);
      await tester.pumpAndSettle();
      await expectScreen('36-new-plan-short');
    });

    testWidgets('screen 37 in ${brightness.name}', (tester) async {
      await open(
        tester,
        now: DateTime(2026, 12, 24, 15),
        meters: const [5200, 5200, 5200, 5200, 5200, 5200],
      );
      await tap(tester, 'Weiter');
      await tap(tester, 'Weiter');
      tester.view.physicalSize = const Size(390, 1200);
      await tester.pumpAndSettle();
      await expectScreen('37-new-plan-little');
    });
  }
}
