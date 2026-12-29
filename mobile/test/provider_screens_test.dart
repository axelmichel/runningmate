import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoDatePicker;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/providers/provider_service.dart';
import 'package:runningmate_companion/providers/provider_store.dart';
import 'package:runningmate_companion/screens/activity_screen.dart';
import 'package:runningmate_companion/screens/provider_screen.dart';
import 'package:runningmate_companion/screens/synced_with.dart';
import 'package:runningmate_companion/screens/tab_header.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';
import 'package:runningmate_companion/widgets/app_back_button.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';
import 'package:runningmate_companion/widgets/synced_mark.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

/// Connecting a provider, and what comes of it, as the user sees it. Garmin is a fake.
void main() {
  final morning = DateTime(2030, 5, 20, 8);
  late DateTime now;
  late FakeHealth health;
  late FakeMac mac;
  late FakeProvider garmin;
  late FakeProvider other;
  late FakeProviderKeychain keychain;

  setUp(() {
    now = DateTime(2030, 5, 20, 9, 20);
    health = FakeHealth();
    mac = FakeMac(now: () => now)..found = [];
    garmin = FakeProvider(id: 'garmin', name: 'Garmin Connect');
    other = FakeProvider();
    keychain = FakeProviderKeychain();
    testStore = memoryStore(now: () => now);
  });

  void addRun([DateTime? start]) {
    health.allWorkouts.add(
      workout('a', start ?? morning, distanceMeters: 5000),
    );
    health.allRoutes.add(route(start ?? morning, const Duration(hours: 1)));
  }

  Future<void> open(WidgetTester tester, {String language = 'en'}) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      CompanionApp(
        source: health,
        store: testStore,
        mac: mac.access,
        tiles: noTiles,
        background: inTest,
        now: () => now,
        providers: [...withFakeGarmin(garmin), other.provider],
        providerKeychain: keychain,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byType(AppBackButton).last);
    await tester.pumpAndSettle();
  }

  /// The tab, and the screen of Garmin.
  Future<void> openGarmin(WidgetTester tester, {String language = 'en'}) async {
    await open(tester, language: language);
    await tap(tester, language == 'en' ? 'Connections' : 'Verbindungen');
    await tap(tester, 'Garmin Connect');
  }

  List<bool> switches(WidgetTester tester) => [
    for (final one in tester.widgetList<AppSwitch>(find.byType(AppSwitch)))
      one.value,
  ];

  Future<TransferSettings> stored() async =>
      (await ProviderStore(testStore).all())['garmin']!.settings;

  Future<void> syncFromTab(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(TabHeader),
        matching: find.byType(IconButton),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (language, t) in [
    (
      'en',
      (
        connect: 'Connect Garmin Connect',
        signIn: 'Sign in at Garmin Connect',
        sync: 'Sync now',
        both: 'Import and export · today, 9:20\u202fAM',
        import: 'Import · today, 9:20\u202fAM',
        none: 'Nothing is transferred',
        out: 'Sign out',
        ask: 'Sign out of Garmin Connect?',
        hint:
            'Your activities stay on this iPhone and at Garmin Connect. What you chose here '
            'is reset.',
        cancel: 'Cancel',
        unconnected: 'Import and export',
      ),
    ),
    (
      'de',
      (
        connect: 'Garmin Connect verbinden',
        signIn: 'Bei Garmin Connect anmelden',
        sync: 'Jetzt synchronisieren',
        both: 'Import und Export · heute, 09:20',
        import: 'Import · heute, 09:20',
        none: 'Es wird nichts übertragen',
        out: 'Abmelden',
        ask: 'Bei Garmin Connect abmelden?',
        hint:
            'Deine Aktivitäten bleiben auf diesem iPhone und bei Garmin Connect. Was du hier '
            'gewählt hast, wird zurückgesetzt.',
        cancel: 'Abbrechen',
        unconnected: 'Import und Export',
      ),
    ),
  ]) {
    testWidgets('signs in, transfers at once, and signs out ($language)', (
      tester,
    ) async {
      garmin.add('7', morning);
      await openGarmin(tester, language: language);
      expect(find.text(t.connect), findsOneWidget);
      // Import is on, export only if the user wants it.
      expect(switches(tester), [true, false]);
      await tap(tester, t.signIn);
      expect(find.text(t.connect), findsNothing);
      expect(find.text(t.signIn), findsNothing);
      expect(find.text(t.sync), findsOneWidget);
      expect(switches(tester), [true, false]);
      expect(keychain.stored, {'garmin': 'secret'});
      await back(tester);
      expect(find.text(t.import), findsOneWidget);
      expect(find.byType(SyncedMark), findsOneWidget);
      await tap(tester, 'Garmin Connect');
      await tester.tap(find.byType(AppSwitch).last);
      await tester.pumpAndSettle();
      expect(switches(tester), [true, true]);
      await back(tester);
      expect(find.text(t.both), findsOneWidget);
      await tap(tester, 'Garmin Connect');
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byType(AppSwitch).at(i));
        await tester.pumpAndSettle();
      }
      await back(tester);
      expect(find.text(t.none), findsOneWidget);
      await tap(tester, 'Garmin Connect');
      await tap(tester, t.out);
      expect(find.text(t.ask), findsOneWidget);
      expect(find.text(t.hint), findsOneWidget);
      await tap(tester, t.cancel);
      expect(keychain.stored, isNotEmpty);
      await tap(tester, t.out);
      await tap(tester, t.out);
      expect(find.text(t.signIn), findsOneWidget);
      expect(switches(tester), [true, false]);
      expect(keychain.stored, isEmpty);
      await back(tester);
      // The test provider and it; Strava is only for export.
      expect(find.text(t.unconnected), findsNWidgets(2));
      await tap(tester, language == 'en' ? 'Activities' : 'Aktivitäten');
      expect(find.byType(WorkoutTile), findsOneWidget);
    });
  }

  testWidgets('what is chosen is stored, before and after signing in', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await openGarmin(tester);
    await tap(tester, 'Walking');
    expect((await stored()).sports, hasLength(3));
    await tap(tester, 'Sign in at Garmin Connect');
    expect(
      tester.getSemantics(find.text('Walking')),
      isSemantics(isButton: true, isEnabled: true, isSelected: true),
    );
    await tap(tester, 'Running');
    expect(
      tester.getSemantics(find.text('Running')),
      isSemantics(isButton: true, isEnabled: true, isSelected: false),
    );
    expect((await stored()).sports, hasLength(2));
    // Closed without a choice, the day stays.
    await tap(tester, 'Activities since');
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(find.text('Apr 20, 2030'), findsOneWidget);
    await tap(tester, 'Activities since');
    final picker = tester.widget<CupertinoDatePicker>(
      find.byType(CupertinoDatePicker),
    );
    expect(picker.initialDateTime, DateTime(2030, 4, 20));
    expect(picker.maximumDate, now);
    picker.onDateTimeChanged(DateTime(2030, 1, 5));
    await tap(tester, 'Done');
    expect(find.text('Jan 5, 2030'), findsOneWidget);
    expect((await stored()).since, DateTime(2030, 1, 5));
    garmin.requests.clear();
    await tap(tester, 'Sync now');
    expect(garmin.requests, ['list 2030-01-05']);
    semantics.dispose();
  });

  testWidgets('says that a choice was not stored', (tester) async {
    await openGarmin(tester);
    await (await testStore.database).execute('DROP TABLE providers');
    await tester.tap(find.byType(AppSwitch).last);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(switches(tester), [true, false]);
  });

  testWidgets('says that signing out did not work', (tester) async {
    await openGarmin(tester);
    await tap(tester, 'Sign in at Garmin Connect');
    keychain.error = Exception('locked');
    await tap(tester, 'Sign out');
    await tap(tester, 'Sign out');
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Sync now'), findsOneWidget);
  });

  testWidgets('leaving the page of the provider changes nothing', (
    tester,
  ) async {
    garmin.login = null;
    await openGarmin(tester);
    await tap(tester, 'Sign in at Garmin Connect');
    expect(find.text('Connect Garmin Connect'), findsOneWidget);
    expect(find.byType(ProviderScreen), findsOneWidget);
    // Not even a read of Apple Health.
    expect(garmin.requests, ['log in']);
  });

  testWidgets('the button to sign in is dimmed while one does', (tester) async {
    final semantics = tester.ensureSemantics();
    final gate = Completer<void>();
    garmin.onRequest = (_) => gate.future;
    await openGarmin(tester);
    Matcher button({required bool isEnabled}) =>
        isSemantics(isButton: true, isEnabled: isEnabled);
    final signIn = find.text('Sign in at Garmin Connect');
    expect(tester.getSemantics(signIn), button(isEnabled: true));
    await tester.tap(signIn);
    await tester.pump();
    await tester.pump();
    expect(tester.getSemantics(signIn), button(isEnabled: false));
    garmin.login = null;
    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.getSemantics(signIn), button(isEnabled: true));
    semantics.dispose();
  });

  testWidgets(
    "what the provider's app wrote to Apple Health is not shown twice",
    (tester) async {
      keychain.stored['garmin'] = 'secret';
      garmin.add('7', morning);
      // It measured differently, so only its bundle identifier tells.
      health.allWorkouts.add(
        workout(
          'a',
          morning,
          distanceMeters: 5400,
          sourceId: 'com.garmin.connect.mobile',
        ),
      );
      await open(tester);
      await syncFromTab(tester);
      expect(find.byType(WorkoutTile), findsOneWidget);
      expect(find.textContaining('5.40'), findsNothing);
    },
  );

  testWidgets('says that it is syncing, and cannot begin twice', (
    tester,
  ) async {
    keychain.stored['garmin'] = 'secret';
    await openGarmin(tester);
    final gate = Completer<void>();
    garmin.onRequest = (_) => gate.future;
    garmin.requests.clear();
    await tester.tap(find.text('Sync now'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Syncing…'), findsOneWidget);
    await tester.tap(find.text('Syncing…'));
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Sync now'), findsOneWidget);
    expect(garmin.requests, hasLength(1));
  });

  for (final (language, problems) in [
    (
      'en',
      [
        (
          const ProviderUnreachable(),
          'Not reached',
          'Garmin Connect was not reached or has trouble right now. Try again later.',
        ),
        (
          const ProviderUnavailable('list of activities: HTTP 403'),
          'Unavailable at the moment',
          'Garmin Connect works differently at the moment from what RunningMate knows, so '
              'signing in or transferring is not possible. Everything else keeps working. '
              '(list of activities: HTTP 403)',
        ),
        (
          const SignInExpired(),
          'Sign-in expired',
          'Your sign-in at Garmin Connect no longer counts. Sign in again to go on syncing.',
        ),
        (
          Exception('?'),
          'Did not work',
          'Something did not work on this iPhone. Try again.',
        ),
      ],
    ),
    (
      'de',
      [
        (
          const ProviderUnreachable(),
          'Nicht erreicht',
          'Garmin Connect wurde nicht erreicht oder hat gerade eine Störung. Versuche es '
              'später noch einmal.',
        ),
        (
          const ProviderUnavailable('list of activities: HTTP 403'),
          'Zurzeit nicht verfügbar',
          'Garmin Connect funktioniert zurzeit anders, als RunningMate es kennt. Anmelden oder '
              'Übertragen geht deshalb nicht. Alles andere läuft weiter. '
              '(list of activities: HTTP 403)',
        ),
        (
          const SignInExpired(),
          'Anmeldung abgelaufen',
          'Deine Anmeldung bei Garmin Connect gilt nicht mehr. Melde dich neu an, um weiter '
              'abzugleichen.',
        ),
        (
          Exception('?'),
          'Hat nicht geklappt',
          'Auf diesem iPhone hat etwas nicht geklappt. Versuche es noch einmal.',
        ),
      ],
    ),
  ]) {
    for (final (error, short, long) in problems) {
      testWidgets('says why an exchange did not work: $short', (tester) async {
        keychain.stored['garmin'] = 'secret';
        garmin.error = error;
        addRun();
        await open(tester, language: language);
        // Apple Health is there all the same, and nothing is said unasked.
        expect(find.byType(WorkoutTile), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        await syncFromTab(tester);
        // That button is not about the providers.
        expect(find.textContaining(short), findsNothing);
        await tap(tester, language == 'en' ? 'Connections' : 'Verbindungen');
        expect(find.text(short), findsOneWidget);
        // Only the tick of Apple Health.
        expect(find.byType(SyncedMark), findsOneWidget);
        final signIn = language == 'en' ? 'Sign in' : 'Anmelden';
        final isExpired = error is SignInExpired;
        expect(find.text(signIn), isExpired ? findsOneWidget : findsNothing);
        await tap(tester, 'Garmin Connect');
        expect(find.text(long), findsOneWidget);
        expect(
          find.text(
            language == 'en'
                ? 'Sign in at Garmin Connect'
                : 'Bei Garmin Connect anmelden',
          ),
          isExpired ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('says that some were not transferred ($language)', (
      tester,
    ) async {
      final (short, long) = language == 'en'
          ? (
              'Not everything was transferred',
              'Some activities could not be transferred, the others were.',
            )
          : (
              'Nicht alles übertragen',
              'Einige Aktivitäten konnten nicht übertragen werden, die anderen schon.',
            );
      keychain.stored['garmin'] = 'secret';
      garmin
        ..add('7', morning)
        ..refuses['7'] = const ProviderRefusal('no', isFinal: false);
      await open(tester, language: language);
      await tap(tester, language == 'en' ? 'Connections' : 'Verbindungen');
      expect(find.text(short), findsOneWidget);
      await tap(tester, 'Garmin Connect');
      expect(find.text(long), findsOneWidget);
    });
  }

  testWidgets('says that signing in is not possible at the moment', (
    tester,
  ) async {
    garmin.login = const ProviderUnavailable('sign-in page: HTTP 404');
    addRun();
    await openGarmin(tester);
    await tap(tester, 'Sign in at Garmin Connect');
    expect(find.textContaining('(sign-in page: HTTP 404)'), findsOneWidget);
    await back(tester);
    expect(find.text('Unavailable at the moment'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    await tap(tester, 'Activities');
    expect(find.byType(WorkoutTile), findsOneWidget);
    // The button is not about the providers.
    await syncFromTab(tester);
    expect(find.textContaining('Garmin'), findsNothing);
  });

  testWidgets('the button beside the title leaves the providers alone', (
    tester,
  ) async {
    keychain.stored['garmin'] = 'secret';
    await open(tester);
    expect(find.byTooltip('Sync now'), findsNothing);
    garmin
      ..requests.clear()
      ..add('7', morning);
    await syncFromTab(tester);
    expect(garmin.requests, isEmpty);
    await tap(tester, 'Connections');
    await tap(tester, 'Garmin Connect');
    await tap(tester, 'Sync now');
    expect(garmin.requests, isNotEmpty);
    await back(tester);
    await tap(tester, 'Activities');
    expect(find.byType(WorkoutTile), findsOneWidget);
  });

  testWidgets('new activities come when the app is shown again', (
    tester,
  ) async {
    keychain.stored['garmin'] = 'secret';
    await open(tester);
    garmin.add('7', morning);
    now = now.add(const Duration(minutes: 5));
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
    expect(find.byType(WorkoutTile), findsOneWidget);
  });

  testWidgets('a Mac that is not reached is said without the providers', (
    tester,
  ) async {
    mac.pair();
    keychain.stored['garmin'] = 'secret';
    garmin.error = const ProviderUnreachable();
    await open(tester);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sync now'));
    await tester.pump(const Duration(seconds: 7));
    await tester.pump();
    expect(find.text('The Mac was not reached'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('the sync with the Mac does not wait for a provider', (
    tester,
  ) async {
    mac = FakeMac(now: () => now)..pair();
    keychain.stored['garmin'] = 'secret';
    final gate = Completer<void>();
    garmin.onRequest = (_) => gate.future;
    addRun();
    await open(tester);
    // Garmin has not answered yet.
    expect(mac.activities, hasLength(1));
    await syncFromTab(tester);
    expect(find.text('Everything is synced'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('the sync with a provider does not ask the Mac', (tester) async {
    mac = FakeMac(now: () => now)..pair();
    keychain.stored['garmin'] = 'secret';
    await openGarmin(tester);
    mac.requests.clear();
    await tap(tester, 'Sync now');
    expect(mac.requests, isEmpty);
  });

  group('an activity', () {
    List<String?> rows(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(
        find.descendant(
          of: find.byType(SyncedWith),
          matching: find.byType(Text),
        ),
      ))
        text.data,
    ];

    Future<void> openActivity(WidgetTester tester) async {
      await tester.tap(find.byType(WorkoutTile).first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byType(SyncedWith),
        200,
        scrollable: find.byType(Scrollable).first,
      );
    }

    testWidgets('of a provider the screens know nothing of looks like any', (
      tester,
    ) async {
      keychain.stored['test'] = 'secret';
      other.add('9', morning, energy: 321);
      addRun();
      await open(tester);
      expect(find.byType(WorkoutTile), findsOneWidget);
      await tester.tap(find.byType(WorkoutTile));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsOneWidget);
      expect(find.text('Open map'), findsOneWidget);
      expect(find.text('No heart rate'), findsNothing);
      await tester.scrollUntilVisible(
        find.byType(SyncedWith),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(rows(tester), [
        'Synced with',
        'Test provider',
        'Source',
        'RunningMate on the Mac',
        'Connect',
        'Apple Health',
        'Is there, too',
      ]);
    });

    for (final (language, uploaded, there, refused, waiting, leftOut) in [
      (
        'en',
        'Uploaded today, 9:20\u202fAM',
        'Is there, too',
        'Not uploaded: Garmin Connect could not use it',
        'Not uploaded yet',
        'Is not uploaded',
      ),
      (
        'de',
        'Hochgeladen heute, 09:20',
        'Auch dort vorhanden',
        'Nicht hochgeladen: Garmin Connect konnte damit nichts anfangen',
        'Noch nicht hochgeladen',
        'Wird nicht hochgeladen',
      ),
    ]) {
      for (final (name, prepare, text, exports)
          in <(String, void Function(), String, bool)>[
            ('uploaded', addRun, uploaded, true),
            (
              'there',
              () {
                addRun();
                garmin.add('7', morning);
                // The better one is that of Apple Health.
                garmin.files['7'] = '<TrainingCenterDatabase/>';
                health.allSamples[HealthKind.heartRate] = [
                  sample(morning, 100),
                ];
              },
              there,
              true,
            ),
            (
              'refused',
              () {
                addRun();
                garmin.refusesUpload = const ProviderRefusal(
                  'no',
                  isFinal: true,
                );
              },
              refused,
              true,
            ),
            (
              'waiting for its route',
              () => health.allWorkouts = [workout('a', morning)],
              waiting,
              true,
            ),
            ('without export', addRun, leftOut, false),
          ]) {
        testWidgets('says of the provider: $name ($language)', (tester) async {
          keychain = await connectedGarmin(testStore, now);
          if (!exports) await ProviderStore(testStore).forget('garmin');
          prepare();
          await open(tester, language: language);
          await openActivity(tester);
          expect(rows(tester).skip(rows(tester).length - 2), [
            'Garmin Connect',
            text,
          ]);
          expect(
            find.descendant(
              of: find.byType(SyncedWith),
              matching: find.byType(SyncedMark),
            ),
            text == uploaded || text == there ? findsOneWidget : findsNothing,
          );
        });
      }
    }

    testWidgets('follows an exchange while it is open', (tester) async {
      keychain = await connectedGarmin(testStore, now);
      garmin.error = const ProviderUnreachable();
      addRun();
      await open(tester);
      await openActivity(tester);
      expect(rows(tester), contains('Not uploaded yet'));
      garmin.error = null;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(rows(tester), contains(startsWith('Uploaded today')));
    });
  });

  testWidgets('fits a small iPhone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    keychain.stored['garmin'] = 'secret';
    garmin.error = const SignInExpired();
    addRun();
    await open(tester, language: 'de');
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpAndSettle();
    await tap(tester, 'Verbindungen');
    await tester.scrollUntilVisible(
      find.text('Garmin Connect'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Garmin Connect'));
    await tester.pumpAndSettle();
    await tap(tester, 'Garmin Connect');
    await tester.ensureVisible(find.text('Aktivitäten seit'));
    await tester.pumpAndSettle();
    await tap(tester, 'Aktivitäten seit');
    await tester.ensureVisible(find.text('Fertig'));
    await tester.pumpAndSettle();
    await tap(tester, 'Fertig');
    await tester.ensureVisible(find.text('Abmelden'));
    await tester.pumpAndSettle();
    await tap(tester, 'Abmelden');
    await tap(tester, 'Abbrechen');
    expect(keychain.stored, isNotEmpty);
  });
}
