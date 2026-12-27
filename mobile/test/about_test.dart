import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/open_link.dart';
import 'package:runningmate_companion/screens/about_section.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';

/// "About" in the settings, and the credits of the map it leads to.
void main() {
  const links = MethodChannel('runningmate/open_link');
  const packageInfo = MethodChannel('dev.fluttercommunity.plus/package_info');

  void answer(
    WidgetTester tester,
    MethodChannel channel,
    Future<Object?> Function(MethodCall) handler,
  ) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  void version(String buildNumber) => PackageInfo.setMockInitialValues(
    appName: 'RunningMate',
    packageName: 'test',
    version: '7.8.9',
    buildNumber: buildNumber,
    buildSignature: '',
  );

  Future<void> openSettings(
    WidgetTester tester, {
    String language = 'en',
    OpenLink? openLink,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    await tester.runAsync(loadGeist);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final health = FakeHealth();
    await tester.pumpWidget(
      openLink == null
          // As the app does it itself.
          ? CompanionApp(
              providerKeychain: FakeProviderKeychain(),
              source: health,
              store: testStore,
              mac: noMac,
              tiles: noTiles,
              background: inTest,
            )
          : CompanionApp(
              providerKeychain: FakeProviderKeychain(),
              source: health,
              store: testStore,
              mac: noMac,
              tiles: noTiles,
              background: inTest,
              openLink: openLink,
            ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(language == 'de' ? 'Mehr' : 'More'));
    await tester.pumpAndSettle();
    final settings = find.text(language == 'de' ? 'Einstellungen' : 'Settings');
    await tester.ensureVisible(settings);
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
  }

  Future<void> tapRow(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Finder inAbout(String text) =>
      find.descendant(of: find.byType(AboutSection), matching: find.text(text));

  // First, as a version that was read once is kept.
  testWidgets('without a readable version the row has no value', (
    tester,
  ) async {
    answer(
      tester,
      packageInfo,
      (_) async => throw PlatformException(code: 'broken'),
    );
    await openSettings(tester);
    expect(inAbout('Version'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AboutSection),
        matching: find.textContaining(RegExp(r'\d\.\d')),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows version and build number of the app', (tester) async {
    answer(
      tester,
      packageInfo,
      (_) async => {
        'appName': 'RunningMate',
        'packageName': 'test',
        'version': '4.5.6',
        'buildNumber': '123',
      },
    );
    await openSettings(tester);
    expect(inAbout('4.5.6 (123)'), findsOneWidget);
  });

  testWidgets('shows the version alone without a build number', (tester) async {
    version('');
    await openSettings(tester);
    expect(inAbout('7.8.9'), findsOneWidget);
  });

  testWidgets('is the last section, with four rows', (tester) async {
    version('1');
    final semantics = tester.ensureSemantics();
    await openSettings(tester);
    // Also below the button that removes what was entered, which needs an entry.
    await tapRow(tester, 'Weight');
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Open-source licences'));
    await tester.pumpAndSettle();
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    final order = [
      top('Delete all details'),
      top('About'),
      top('Version'),
      top('Map data'),
      top('Font'),
      top('Open-source licences'),
    ];
    expect(order, [...order]..sort());
    expect(inAbout('Geist · SIL Open Font License'), findsOneWidget);
    for (final name in ['Map data', 'Font', 'Open-source licences']) {
      expect(
        tester.getSemantics(find.text(name)),
        isSemantics(isButton: true, hasTapAction: true),
      );
    }
    expect(
      tester.getSemantics(find.text('Version')),
      isSemantics(isButton: false, hasTapAction: false),
    );
    semantics.dispose();
  });

  testWidgets('"Map data" opens the credits, and each entry its page', (
    tester,
  ) async {
    final opened = <String>[];
    var fails = false;
    await openSettings(
      tester,
      openLink: (url) async {
        opened.add('$url');
        if (fails) throw PlatformException(code: 'not_opened');
      },
    );
    await tapRow(tester, 'Map data');
    for (final name in [
      '© OpenStreetMap contributors',
      '© OpenMapTiles',
      'OpenFreeMap',
    ]) {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }
    expect(opened, [
      'https://www.openstreetmap.org/copyright',
      'https://openmaptiles.org',
      'https://openfreemap.org',
    ]);
    final failed = find.text('The page could not be opened.');
    expect(failed, findsNothing);
    fails = true;
    await tester.tap(find.text('OpenFreeMap'));
    await tester.pumpAndSettle();
    expect(failed, findsOneWidget);
    fails = false;
    await tester.tap(find.text('OpenFreeMap'));
    await tester.pumpAndSettle();
    expect(failed, findsNothing);
    // What VoiceOver says of the space beside the sheet.
    expect(
      find.byWidgetPredicate(
        (widget) => widget is ModalBarrier && widget.semanticsLabel == 'Close',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('OpenFreeMap'), findsNothing);
  });

  testWidgets('the app opens the pages in the browser of the iPhone', (
    tester,
  ) async {
    final calls = <(String, Object?)>[];
    answer(tester, links, (call) async {
      calls.add((call.method, call.arguments));
      return null;
    });
    await openSettings(tester);
    await tapRow(tester, 'Map data');
    await tester.tap(find.text('OpenFreeMap'));
    await tester.pumpAndSettle();
    expect(calls, [('open', 'https://openfreemap.org')]);
  });

  testWidgets('without a way to open pages it says so', (tester) async {
    await openSettings(tester);
    await tapRow(tester, 'Map data');
    await tester.tap(find.text('OpenFreeMap'));
    // The answer that there is none comes from outside the test.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.text('The page could not be opened.'), findsOneWidget);
  });

  testWidgets('"Font" shows the licence of Geist', (tester) async {
    await openSettings(tester);
    await tapRow(tester, 'Font');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    final text = find.textContaining('SIL OPEN FONT LICENSE Version 1.1');
    expect(text, findsOneWidget);
    final shown = tester.widget<Text>(text).data!;
    // Without the line breaks of the file within a paragraph, but with the others.
    expect(shown, contains('to stimulate worldwide development of'));
    expect(shown, contains('PREAMBLE\n'));
    expect(shown, contains('-----\nSIL OPEN FONT LICENSE'));
  });

  test('the licence of the font is the one of the design', () {
    expect(
      File('assets/fonts/geist-LICENSE.txt').readAsStringSync(),
      File('../mobile-screens/html/geist-LICENSE.txt').readAsStringSync(),
    );
  });

  testWidgets('"Open-source licences" opens the page of Flutter', (
    tester,
  ) async {
    await openSettings(tester);
    await tapRow(tester, 'Open-source licences');
    expect(find.byType(LicensePage), findsOneWidget);
  });

  testWidgets('is in German, too', (tester) async {
    version('1');
    await openSettings(
      tester,
      language: 'de',
      openLink: (_) async {
        throw PlatformException(code: 'not_opened');
      },
    );
    for (final text in [
      'Über die App',
      'Version',
      'Kartendaten',
      'Schrift',
      'Open-Source-Lizenzen',
    ]) {
      expect(inAbout(text), findsOneWidget, reason: text);
    }
    await tapRow(tester, 'Kartendaten');
    await tester.tap(find.text('© OpenStreetMap-Mitwirkende'));
    await tester.pumpAndSettle();
    expect(
      find.text('Die Seite konnte nicht geöffnet werden.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Schließen'));
    await tester.pumpAndSettle();
    expect(find.text('© OpenStreetMap-Mitwirkende'), findsNothing);
  });

  testWidgets('large text does not overflow', (tester) async {
    version('1');
    await openSettings(tester, size: const Size(320, 568), textScale: 2);
    await tester.ensureVisible(find.text('Open-source licences'));
    await tester.pumpAndSettle();
    await tapRow(tester, 'Map data');
    expect(tester.takeException(), isNull);
  });
}
