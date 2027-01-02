// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/gear/gear.dart';
import 'package:runningmate_companion/gear/gear_store.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/widgets/app_back_button.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';

/// Shoes and bikes as the drafts show them, with their made-up values.
/// `flutter test --update-goldens test/gear_golden_test.dart` draws the pictures again.
void main() {
  final now = DateTime(2026, 12, 24, 15);

  for (final brightness in Brightness.values) {
    testWidgets('screens 32, 32b and 04b in ${brightness.name}', (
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
      final entries = EntryStore(testStore);
      final health = FakeHealth();
      final chosen = <String, String>{};
      for (final (index, (kind, name, kilometers, weight, isInUse)) in const [
        (GearKind.shoes, 'Laufschuh blau', 412, null, true),
        (GearKind.shoes, 'Trailschuh', 186, null, true),
        (GearKind.shoes, 'Laufschuh grau', 874, null, false),
        (GearKind.bikes, 'Rennrad', 2140, 8.4, true),
        (GearKind.bikes, 'Stadtrad', 655, null, true),
      ].indexed) {
        final id = await entries.add(kind.entries, {
          'name': name,
          'weight': weight,
          'inUse': isInUse,
        });
        health.allWorkouts.add(
          workout(
            name,
            DateTime(2026, 12, 24 - index, 8),
            sport: kind == GearKind.bikes ? 'biking' : 'running',
            distanceMeters: kilometers * 1000,
          ),
        );
        chosen[name] = id;
      }
      await testStore.mergeActivities(
        DateTime(2026),
        now,
        health.allWorkouts,
        readAt: now,
      );
      for (final MapEntry(key: activity, value: id) in chosen.entries) {
        await GearStore(testStore).choose(activity, id);
      }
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

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder.last);
        await tester.pumpAndSettle();
        await tester.tap(finder.last);
        await tester.pumpAndSettle();
      }

      Future<void> looksLike(String name) => expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name-${brightness.name}.png'),
      );

      await tap(find.textContaining('412'));
      await tap(find.text('Laufschuh blau'));
      await looksLike('04b-activity-shoes');
      await tap(find.text('Abbrechen'));
      await tap(find.byType(AppBackButton));
      await tap(find.text('Mehr'));
      await tap(find.text('Einstellungen'));
      await tap(find.text('Schuhe und Räder'));
      await looksLike('32-gear');
      await tap(find.text('Rennrad'));
      await looksLike('32b-gear-input');
      await tap(find.text('Löschen'));
      await looksLike('32b-gear-delete');
    });
  }
}
