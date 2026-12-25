import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/providers.dart';
import 'package:runningmate_companion/providers/garmin/garmin_connect.dart';
import 'package:runningmate_companion/providers/strava/strava.dart';
import 'package:runningmate_companion/screens/provider_screen.dart';
import 'package:runningmate_companion/widgets/app_back_button.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';
import 'package:runningmate_companion/widgets/line_icon.dart';
import 'package:runningmate_companion/widgets/synced_mark.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

/// The providers in the connections, and the screen of each.
void main() {
  late DateTime now;
  late FakeHealth health;
  late FakeMac mac;
  late int settingsOpened;

  setUp(() {
    now = DateTime(2030, 5, 20, 9, 20);
    health = FakeHealth();
    mac = FakeMac(now: () => now);
    testStore = memoryStore(now: () => now);
    settingsOpened = 0;
  });

  void addRun() => health.allWorkouts = [
    workout('a', DateTime(2030, 5, 20, 8), distanceMeters: 5000),
  ];

  void addWeight() => health.allSamples[HealthKind.weight] = [
    HealthSample(
      start: DateTime(2030, 5, 19, 7),
      end: DateTime(2030, 5, 19, 7),
      sourceId: watch,
      sourceName: 'Watch',
      value: 70,
    ),
  ];

  Future<void> open(
    WidgetTester tester, {
    String language = 'en',
    List<ActivityProvider>? providers,
    bool fakeSettings = true,
  }) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    Future<void> openSettings() async => settingsOpened++;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      fakeSettings
          ? CompanionApp(
              providerKeychain: FakeProviderKeychain(),
              source: health,
              store: testStore,
              mac: mac.access,
              tiles: noTiles,
              background: inTest,
              now: () => now,
              providers: providers ?? activityProviders,
              openSystemSettings: openSettings,
            )
          : CompanionApp(
              providerKeychain: FakeProviderKeychain(),
              source: health,
              store: testStore,
              mac: mac.access,
              tiles: noTiles,
              background: inTest,
              now: () => now,
            ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.text(language == 'en' ? 'Connections' : 'Verbindungen'),
    );
    await tester.pumpAndSettle();
  }

  Future<void> comeBack(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  const path = 'In Settings: Health > Data Access & Devices > RunningMate';
  const doubtful = 'Access may be missing';
  const denied = 'No access';
  const read = 'Import · today, 9:20\u202fAM';

  /// The row of Apple Health shows [detail], with the tick if [isTicked], and leads to the
  /// settings of iOS or to its screen.
  Future<void> expectHealth(
    WidgetTester tester,
    String detail, {
    bool isTicked = false,
    bool toSettings = false,
  }) async {
    expect(find.text(detail), findsOneWidget);
    expect(find.text(path), toSettings ? findsOneWidget : findsNothing);
    expect(find.byType(SyncedMark), isTicked ? findsOneWidget : findsNothing);
    expect(find.text('Settings'), toSettings ? findsOneWidget : findsNothing);
    final before = settingsOpened;
    await tester.tap(find.text('Apple Health'));
    await tester.pumpAndSettle();
    expect(settingsOpened, before + (toSettings ? 1 : 0));
    expect(
      find.byType(ProviderScreen),
      toSettings ? findsNothing : findsOneWidget,
    );
    if (!toSettings) {
      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();
    }
  }

  group('Apple Health', () {
    testWidgets('says nothing of its access before anything was read', (
      tester,
    ) async {
      health.accessError = const HealthRequestFailed();
      await open(tester);
      await expectHealth(tester, 'Import');
    });

    testWidgets('has no tick while the first read has found nothing yet', (
      tester,
    ) async {
      health.historyGate = Completer<void>();
      await open(tester);
      await expectHealth(tester, read);
      health.historyGate!.complete();
      await tester.pumpAndSettle();
      await expectHealth(tester, doubtful, toSettings: true);
    });

    testWidgets('is connected with an activity from it', (tester) async {
      addRun();
      await open(tester);
      await expectHealth(tester, read, isTicked: true);
    });

    testWidgets('is connected with daily values alone', (tester) async {
      addWeight();
      await open(tester);
      await expectHealth(tester, read, isTicked: true);
    });

    testWidgets('may lack access if there is nothing in it', (tester) async {
      await open(tester);
      await expectHealth(tester, doubtful, toSettings: true);
    });

    testWidgets('may lack access though the Mac has activities', (
      tester,
    ) async {
      mac
        ..pair()
        ..add(const Origin('garmin', '7'), DateTime(2030, 5, 20, 8));
      await open(tester);
      expect(await testStore.activities(), hasLength(1));
      await expectHealth(tester, doubtful, toSettings: true);
    });

    testWidgets('may lack access though the Mac has activities that were in it '
        'once', (tester) async {
      mac
        ..pair()
        ..add(const Origin('healthkit', 'a'), DateTime(2030, 5, 20, 8));
      await open(tester);
      expect(await testStore.activities(), hasLength(1));
      await expectHealth(tester, doubtful, toSettings: true);
    });

    testWidgets('may lack access once its activities are not found', (
      tester,
    ) async {
      addRun();
      addWeight();
      await open(tester);
      health.allWorkouts = [];
      await comeBack(tester);
      await expectHealth(tester, doubtful, toSettings: true);
      addRun();
      await comeBack(tester);
      await expectHealth(tester, read, isTicked: true);
    });

    testWidgets('may lack access once a kind of value is not found', (
      tester,
    ) async {
      addRun();
      addWeight();
      await open(tester);
      health.allSamples = {};
      await comeBack(tester);
      await expectHealth(tester, doubtful, toSettings: true);
    });

    testWidgets('has no access if it says so, until it can be read', (
      tester,
    ) async {
      health.accessError = const HealthAccessDenied();
      await open(tester);
      await expectHealth(tester, denied, toSettings: true);
      health.accessError = null;
      addRun();
      await comeBack(tester);
      await expectHealth(tester, read, isTicked: true);
      health.accessError = const HealthAccessDenied();
      await comeBack(tester);
      await expectHealth(tester, denied, toSettings: true);
    });

    for (final (name, error) in <(String, Exception)>[
      ('the iPhone is locked', const HealthLocked()),
      ('the request fails', const HealthRequestFailed()),
      ('the read fails', Exception('broken')),
    ]) {
      testWidgets('stays connected if $name', (tester) async {
        addRun();
        await open(tester);
        health.accessError = error;
        await comeBack(tester);
        await expectHealth(tester, read, isTicked: true);
      });
    }

    testWidgets('says in German that access is missing', (tester) async {
      const german =
          'In den Einstellungen: Health > Datenzugriff & Geräte > RunningMate';
      await open(tester, language: 'de');
      expect(find.text('Vielleicht fehlt der Zugriff'), findsOneWidget);
      expect(find.text(german), findsOneWidget);
      health.accessError = const HealthAccessDenied();
      await comeBack(tester);
      expect(find.text('Kein Zugriff'), findsOneWidget);
      expect(find.text(german), findsOneWidget);
    });

    testWidgets('opens the settings of iOS', (tester) async {
      const channel = MethodChannel('com.spencerccf.app_settings/methods');
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await open(tester, fakeSettings: false);
      await tester.tap(find.text('Apple Health'));
      await tester.pumpAndSettle();
      expect(calls.single.method, 'openSettings');
      expect((calls.single.arguments as Map)['type'], 'settings');
    });
  });

  group('the list', () {
    const other = ActivityProvider(
      id: 'example',
      name: 'Example',
      icon: LineIcons.folder,
      canImport: true,
    );
    const outOnly = ActivityProvider(
      id: 'out',
      name: 'Outward',
      icon: LineIcons.folder,
      canExport: true,
    );

    // One that cannot be connected yet.
    const later = ActivityProvider(
      id: 'later',
      name: 'Later',
      icon: LineIcons.folder,
      canImport: true,
      canExport: true,
    );

    test('has a module for each one signs in to', () {
      expect(
        {
          for (final provider in activityProviders)
            if (provider.signsIn) provider.id: provider.service?.call(),
        },
        {'garmin': isA<GarminConnect>(), 'strava': isA<Strava>()},
      );
    });

    testWidgets('has connected ones on top and the others below', (
      tester,
    ) async {
      addRun();
      await open(tester);
      final tops = [
        for (final text in [
          'Mac',
          'Connected',
          'Apple Health',
          'Add',
          'Garmin Connect',
          'Strava',
          'TCX and GPX files',
        ])
          tester.getTopLeft(find.text(text).first).dy,
      ];
      expect(tops, [...tops]..sort());
    });

    testWidgets('gets a row and a screen for every provider in it', (
      tester,
    ) async {
      await open(tester, providers: [...activityProviders, other, outOnly]);
      expect(find.text('Example'), findsOneWidget);
      expect(find.text('Import'), findsOneWidget);
      // Strava and it.
      expect(find.text('Export'), findsNWidgets(2));
      await tester.tap(find.text('Example'));
      await tester.pumpAndSettle();
      expect(find.text('Connect Example'), findsOneWidget);
      expect(find.text('Sign in at Example'), findsOneWidget);
      expect(find.byType(AppSwitch), findsOneWidget);
      expect(find.text('Get new activities from Example'), findsOneWidget);
      expect(find.text('Export'), findsNothing);
      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Outward'));
      await tester.pumpAndSettle();
      expect(find.byType(AppSwitch), findsOneWidget);
      expect(find.text('Upload activities to Outward'), findsOneWidget);
      expect(find.text('Import'), findsNothing);
    });

    testWidgets('has no heading for connected ones without any', (
      tester,
    ) async {
      await open(tester, providers: const [other]);
      expect(find.text('Connected'), findsNothing);
      expect(find.text('Apple Health'), findsNothing);
    });

    for (final (language, texts) in [
      (
        'en',
        [
          'Connections',
          'Connect Later',
          'Choose what is transferred.',
          'Import',
          'Get new activities from Later',
          'Export',
          'Upload activities to Later',
          'Sports',
          'Running',
          'Cycling',
          'Walking',
          'Activities since',
          'Apr 20, 2030',
          'RunningMate detects duplicate activities by start and distance. You only enter your '
              'password at Later.',
          'Sign in at Later',
        ],
      ),
      (
        'de',
        [
          'Verbindungen',
          'Later verbinden',
          'Wähle, was übertragen wird.',
          'Import',
          'Neue Aktivitäten aus Later holen',
          'Export',
          'Aktivitäten zu Later hochladen',
          'Sportarten',
          'Laufen',
          'Radfahren',
          'Gehen',
          'Aktivitäten seit',
          '20.04.2030',
          'Doppelte Aktivitäten erkennt RunningMate an Start und Distanz. Dein Passwort gibst du '
              'nur bei Later ein.',
          'Bei Later anmelden',
        ],
      ),
    ]) {
      testWidgets('shows screen 07, where nothing can be changed ($language)', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await open(
          tester,
          language: language,
          providers: [...activityProviders, later],
        );
        await tester.tap(find.text('Later'));
        await tester.pumpAndSettle();
        final screen = find.byType(ProviderScreen);
        for (final text in texts) {
          expect(
            find.descendant(of: screen, matching: find.text(text)),
            findsOneWidget,
            reason: text,
          );
        }
        final switches = tester.widgetList<AppSwitch>(find.byType(AppSwitch));
        expect(switches.map((s) => (s.value, s.onChanged)), [
          (true, null),
          (true, null),
        ]);
        for (final (index, isPicked) in [(8, true), (9, true), (10, false)]) {
          expect(
            tester.getSemantics(find.text(texts[index])),
            isSemantics(isButton: true, isEnabled: false, isSelected: isPicked),
          );
        }
        for (final index in [11, 14]) {
          expect(
            tester.getSemantics(find.text(texts[index])),
            isSemantics(isButton: true, isEnabled: false),
          );
          await tester.tap(find.text(texts[index]), warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(screen, findsOneWidget);
        }
        semantics.dispose();
      });
    }

    testWidgets('shows of Apple Health only what is transferred', (
      tester,
    ) async {
      addRun();
      await open(tester);
      await tester.tap(find.text('Apple Health'));
      await tester.pumpAndSettle();
      expect(find.text('What is transferred.'), findsOneWidget);
      expect(find.text('Get new activities from Apple Health'), findsOneWidget);
      expect(find.byType(AppSwitch), findsOneWidget);
      for (final text in ['Export', 'Sports', 'Activities since']) {
        expect(find.text(text), findsNothing, reason: text);
      }
      expect(find.textContaining('Sign in'), findsNothing);
      expect(find.textContaining('password'), findsNothing);
    });

    testWidgets('fits a small iPhone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, language: 'de');
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Strava'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Strava'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Strava'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Bei Strava anmelden'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
    });
  });
}
