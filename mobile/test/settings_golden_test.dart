// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/profile_store.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_store.dart';
import 'geist.dart';

/// The settings and the heart rate zones as the drafts show them, with their made-up values.
void main() {
  final now = DateTime(2026, 12, 24, 9, 20);

  Future<void> openSettings(
    WidgetTester tester,
    Brightness brightness, {
    required bool isFilled,
    double height = 844,
  }) async {
    await tester.runAsync(loadGeist);
    WidgetsApp.debugAllowBannerOverride = false;
    addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
    tester.view.physicalSize = Size(390, height);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    tester.platformDispatcher.localesTestValue = [const Locale('de')];
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final health = FakeHealth();
    final mac = FakeMac(now: () => now);
    if (isFilled) {
      mac.pair();
      health.allSamples[HealthKind.weight] = [
        sample(DateTime(2026, 12, 21, 7), 72.1),
      ];
      await ProfileStore(testStore).save(
        Profile(
          today: now,
          entered: {
            Detail.birthday: DateTime(1984, 6, 12),
            Detail.sex: Sex.male,
            Detail.maximumHeartRate: 185,
            Detail.restingHeartRate: 51,
          },
          fillsFromHealth: true,
        ),
      );
    }
    await tester.pumpWidget(
      CompanionApp(
        source: health,
        store: testStore,
        mac: mac.access,
        background: inTest,
        now: () => now,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verbindungen'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Einstellungen'));
    await tester.pumpAndSettle();
  }

  Future<void> looksLike(String name, Brightness brightness) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name-${brightness.name}.png'),
  );

  for (final brightness in Brightness.values) {
    testWidgets('screens 16 and 18 in ${brightness.name}', (tester) async {
      await openSettings(tester, brightness, isFilled: true, height: 956);
      await looksLike('16-settings', brightness);
      await tester.tap(find.text('Gewicht'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      await looksLike('16b-settings-input', brightness);
      await tester.tap(find.byTooltip('Schließen, ohne zu ändern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Geburtstag'));
      await tester.pumpAndSettle();
      await looksLike('16b-settings-birthday', brightness);
      await tester.tap(find.byTooltip('Schließen, ohne zu ändern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Geschlecht'));
      await tester.pumpAndSettle();
      await looksLike('16b-settings-sex', brightness);
      await tester.tap(find.byTooltip('Schließen, ohne zu ändern'));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(390, 844);
      await tester.tap(find.text('Herzfrequenzzonen'));
      await tester.pumpAndSettle();
      await looksLike('18-zones', brightness);
      await tester.tap(find.text('Eigene Grenzen'));
      await tester.pumpAndSettle();
      await looksLike('18-zones-own', brightness);
    });

    testWidgets('screens 17 and 19 in ${brightness.name}', (tester) async {
      await openSettings(tester, brightness, isFilled: false, height: 854);
      await looksLike('17-settings-empty', brightness);
      tester.view.physicalSize = const Size(390, 844);
      await tester.tap(find.text('Herzfrequenzzonen'));
      await tester.pumpAndSettle();
      await looksLike('19-zones-empty', brightness);
    });
  }
}
