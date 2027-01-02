// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/main.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';

/// Making and changing goals as the drafts 27, 27b, 28 and 33 show it.
void main() {
  final now = DateTime(2026, 12, 24, 9, 24);

  Future<void> open(
    WidgetTester tester,
    Brightness brightness, {
    required double height,
    List<Map<String, Object?>> goals = const [],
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
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await ownGoals(testStore, goals);
    await tester.pumpWidget(
      CompanionApp(
        providerKeychain: FakeProviderKeychain(),
        source: FakeHealth(),
        store: testStore,
        mac: noMac,
        tiles: noTiles,
        background: inTest,
        now: () => now,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mehr'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ziele'));
    await tester.pumpAndSettle();
  }

  for (final brightness in Brightness.values) {
    Future<void> expectScreen(String name) => expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name-${brightness.name}.png'),
    );

    Future<void> tap(WidgetTester tester, String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    testWidgets('without goals, and a new one, in ${brightness.name}', (
      tester,
    ) async {
      await open(tester, brightness, height: 844);
      await expectScreen('33-goals-empty');
      await tap(tester, 'Ziel anlegen');
      await expectScreen('27-goal-new');
      tester.view.physicalSize = const Size(390, 1240);
      await tap(tester, 'Distanz');
      await tap(tester, 'Radfahren');
      await tester.enterText(find.byType(TextField).first, '30');
      FocusManager.instance.primaryFocus?.unfocus();
      await tap(tester, 'Woche');
      await expectScreen('27b-goal-filled');
      await tap(tester, 'In einer Aktivität');
      await tester.enterText(find.byType(TextField).last, '1:15:00');
      FocusManager.instance.primaryFocus?.unfocus();
      await tap(tester, 'Anzahl Tage');
      await expectScreen('27c-goal-days');
    });

    testWidgets('changing and deleting one in ${brightness.name}', (
      tester,
    ) async {
      await open(
        tester,
        brightness,
        height: 1024,
        goals: [
          goalOnMac(name: '3 Aktivitäten jede Woche', start: '2026-10-05'),
        ],
      );
      await tap(tester, 'Bearbeiten');
      await expectScreen('28-goal-edit');
      await tap(tester, 'Ende');
      await expectScreen('28-goal-end');
      await tap(tester, 'Kein Enddatum');
      await tap(tester, 'Ziel löschen');
      await expectScreen('28-goal-delete');
    });
  }
}
