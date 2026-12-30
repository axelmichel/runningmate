// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/providers.dart';
import 'package:runningmate_companion/providers/provider_controller.dart';
import 'package:runningmate_companion/screens/provider_screen.dart';
import 'package:runningmate_companion/screens/pairing_screen.dart';
import 'package:runningmate_companion/texts.dart';
import 'package:runningmate_companion/theme/theme.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_strava.dart';
import 'fake_tiles.dart';
import 'geist.dart';
import 'sync_flyout.dart';

/// The screens of the connection with the Mac as the drafts show them.
void main() {
  Future<void> prepare(WidgetTester tester, Brightness brightness) async {
    await tester.runAsync(loadGeist);
    WidgetsApp.debugAllowBannerOverride = false;
    addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    tester.platformDispatcher.localesTestValue = [const Locale('de')];
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }

  for (final brightness in Brightness.values) {
    testWidgets('screen 06, the connections, in ${brightness.name}', (
      tester,
    ) async {
      await prepare(tester, brightness);
      var now = DateTime(2026, 12, 24, 9, 20);
      final mac = FakeMac(now: () => now)..pair();
      final keychain = await connectedGarmin(testStore, now);
      await tester.pumpWidget(
        CompanionApp(
          providers: withFakeGarmin(),
          providerKeychain: keychain,
          // Something from Apple Health, so that it is known that it may be read.
          source: FakeHealth()
            ..allWorkouts = [workout('a', DateTime(2026, 12, 20, 8))],
          store: testStore,
          mac: mac.access,
          tiles: noTiles,
          background: inTest,
          now: () => now,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verbindungen'));
      await tester.pumpAndSettle();
      now = now.add(const Duration(minutes: 4));
      await tester.pump(const Duration(seconds: 30));

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/06-connections-${brightness.name}.png'),
      );
      // The provider with its own sync.
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/06-connections-scrolled-${brightness.name}.png',
        ),
      );
      await tester.tap(find.text('Aktivitäten'));
      await tester.pumpAndSettle();
      await tester.tap(syncButton);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/06-sync-flyout-${brightness.name}.png'),
      );
    });

    testWidgets('screen 07, connecting Strava, in ${brightness.name}', (
      tester,
    ) async {
      await prepare(tester, brightness);
      final health = FakeHealth();
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          localizationsDelegates: const [
            Texts.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: Texts.supportedLocales,
          home: ProviderScreen(
            providerOf('strava')!,
            providers: ProviderController(
              providers: activityProviders,
              health: HealthController(
                health,
                testStore,
                now: () => DateTime(2026, 12, 24, 9, 20),
              ),
              source: health,
              healthStore: testStore,
              keychain: FakeProviderKeychain(),
            ),
            now: () => DateTime(2026, 12, 24, 9, 20),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/07-connect-${brightness.name}.png'),
      );
    });

    testWidgets('the key for Strava, in ${brightness.name}', (tester) async {
      await prepare(tester, brightness);
      final now = DateTime(2026, 12, 24, 9, 20);
      await tester.pumpWidget(
        CompanionApp(
          providers: FakeStrava(() => now).providers(),
          providerKeychain: FakeProviderKeychain()
            ..stored['strava_key'] = '{"id":"123456","secret":"geheim"}',
          source: FakeHealth(),
          store: testStore,
          mac: noMac,
          tiles: noTiles,
          background: inTest,
          now: () => now,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verbindungen'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Strava'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Strava'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CompanionApp),
        matchesGoldenFile('goldens/07-key-${brightness.name}.png'),
      );
      await tester.tap(find.text('Client-ID'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CompanionApp),
        matchesGoldenFile('goldens/07-key-sheet-${brightness.name}.png'),
      );
    });

    testWidgets('screen 07 of Garmin, connected, in ${brightness.name}', (
      tester,
    ) async {
      await prepare(tester, brightness);
      final now = DateTime(2026, 12, 24, 9, 20);
      await tester.pumpWidget(
        CompanionApp(
          providers: withFakeGarmin(),
          providerKeychain: await connectedGarmin(testStore, now),
          source: FakeHealth(),
          store: testStore,
          mac: noMac,
          tiles: noTiles,
          background: inTest,
          now: () => now,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verbindungen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Garmin Connect'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CompanionApp),
        matchesGoldenFile('goldens/07-connected-${brightness.name}.png'),
      );
      await tester.tap(find.text('Aktivitäten seit'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CompanionApp),
        matchesGoldenFile('goldens/07-since-${brightness.name}.png'),
      );
    });

    testWidgets('screen 08, pairing, in ${brightness.name}', (tester) async {
      await prepare(tester, brightness);
      final health = FakeHealth();
      final mac = MacController(
        health: HealthController(health, testStore),
        profile: profileOf(
          HealthController(health, testStore),
          health,
          testStore,
        ),
        source: health,
        healthStore: testStore,
        access: FakeMac().access,
        background: inTest,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          localizationsDelegates: const [
            Texts.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: Texts.supportedLocales,
          home: PairingScreen(
            mac,
            from: 'Verbindungen',
            newCode: () => '482913',
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/08-pairing-${brightness.name}.png'),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
