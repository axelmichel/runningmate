import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/providers/provider_store.dart';
import 'package:runningmate_companion/screens/key_sheet.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';
import 'package:runningmate_companion/widgets/app_back_button.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';
import 'package:runningmate_companion/widgets/synced_mark.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_strava.dart';
import 'fake_tiles.dart';

/// Strava in the app, from the key of the user's own app to the upload. Only its page and its answers
/// are made up.
void main() {
  final morning = DateTime(2030, 5, 20, 8);
  late DateTime now;
  late FakeHealth health;
  late FakeStrava strava;
  late FakeProvider garmin;
  late FakeProviderKeychain keychain;
  late List<Uri> opened;
  Exception? cannotOpen;
  const storedKey = '{"id":"123","secret":"geheim"}';

  setUp(() async {
    now = DateTime(2030, 5, 20, 9, 20);
    health = FakeHealth();
    strava = FakeStrava(() => now);
    garmin = FakeProvider(id: 'garmin', name: 'Garmin Connect');
    keychain = FakeProviderKeychain();
    testStore = memoryStore(now: () => now);
    await ProviderStore(testStore).setKeepsAllInSync(true);
    opened = [];
    cannotOpen = null;
  });

  void addRun([String id = 'a', DateTime? start, String sourceId = watch]) {
    final at = start ?? morning;
    health.allWorkouts.add(
      workout(id, at, distanceMeters: 5000, sourceId: sourceId),
    );
    health.allRoutes.add(
      route(at, const Duration(hours: 1), sourceId: sourceId),
    );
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
        mac: noMac,
        tiles: noTiles,
        background: inTest,
        now: () => now,
        providers: strava.providers(garmin),
        providerKeychain: keychain,
        openLink: (url) async {
          opened.add(url);
          if (cannotOpen case final error?) throw error;
        },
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

  Future<void> openStrava(WidgetTester tester, {String language = 'en'}) async {
    await open(tester, language: language);
    await tap(tester, language == 'en' ? 'Connections' : 'Verbindungen');
    await tap(tester, 'Strava');
  }

  /// Fills the sheet in.
  Future<void> enter(
    WidgetTester tester, {
    String id = ' 123 ',
    String secret = 'geheim\n',
    String done = 'Done',
  }) async {
    final fields = find.descendant(
      of: find.byType(KeySheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, id);
    await tester.enterText(fields.last, secret);
    await tap(tester, done);
  }

  /// As after signing in, with the export switched on.
  Future<void> connect({bool exports = true}) async {
    keychain.stored
      ..['strava'] = FakeStrava.credentials
      ..['strava_key'] = storedKey;
    await ProviderStore(testStore).save('strava', (
      settings: TransferSettings.initial(now)
          .copyWith(imports: false, exports: exports),
      listedAt: null,
      syncedAt: null,
    ));
  }

  /// The import and the export: whether it is on, and whether it can be changed.
  List<(bool, bool)> switches(WidgetTester tester) => [
    for (final s in tester.widgetList<AppSwitch>(find.byType(AppSwitch)))
      (s.value, s.onChanged != null),
  ];

  Iterable<Sent> uploads() =>
      strava.to('uploads').where((request) => request.method == 'POST');

  /// Where the activities are, too: at which provider, under which ID, and how.
  Future<List<(Object?, Object?, Object?)>> copies() async => [
    for (final row in await (await testStore.database).query('copies'))
      (row['place'], row['place_id'], row['how']),
  ];

  for (final (language, t) in [
    (
      'en',
      (
        connect: 'Connect Strava',
        import: 'Get new activities from Strava',
        signIn: 'Sign in at Strava',
        sheet: 'Your app at Strava',
        hint:
            'Strava asks for an app of your own. Create one on its page, with “localhost” as the '
            'Authorization Callback Domain. Then enter its client ID and client secret here.',
        stays:
            'Both are kept in the keychain of this iPhone, and are only sent to sign in and stay '
            'signed in.',
        page: 'Open the page of Strava',
        done: 'Done',
        both: 'Enter both the client ID and the client secret.',
        id: 'Client ID',
        secret: 'Client secret',
        none: 'Nothing is transferred',
        sync: 'Sync now',
        at: 'Export · today, 9:20\u202fAM',
        out: 'Sign out',
        ask: 'Sign out of Strava?',
        outHint:
            'Your activities stay on this iPhone and at Strava. What you chose here is reset. The '
            'client ID and secret stay in the keychain until you remove them.',
        remove: 'Remove',
      ),
    ),
    (
      'de',
      (
        connect: 'Strava verbinden',
        import: 'Neue Aktivitäten aus Strava holen',
        signIn: 'Bei Strava anmelden',
        sheet: 'Deine App bei Strava',
        hint:
            'Strava verlangt eine eigene App. Lege sie auf der Seite von Strava an, mit '
            '„localhost“ als Authorization Callback Domain. Gib danach hier ihre Client-ID und '
            'ihr Client-Secret ein.',
        stays:
            'Beides liegt im Schlüsselbund dieses iPhones und wird nur gesendet, um dich '
            'anzumelden und angemeldet zu halten.',
        page: 'Seite von Strava öffnen',
        done: 'Fertig',
        both: 'Gib die Client-ID und das Client-Secret ein.',
        id: 'Client-ID',
        secret: 'Client-Secret',
        none: 'Es wird nichts übertragen',
        sync: 'Jetzt synchronisieren',
        at: 'Export · heute, 09:20',
        out: 'Abmelden',
        ask: 'Bei Strava abmelden?',
        outHint:
            'Deine Aktivitäten bleiben auf diesem iPhone und bei Strava. Was du hier gewählt '
            'hast, wird zurückgesetzt. Client-ID und Secret bleiben im Schlüsselbund, bis du sie '
            'entfernst.',
        remove: 'Entfernen',
      ),
    ),
  ]) {
    testWidgets('from the key to the upload, and back ($language)', (
      tester,
    ) async {
      addRun();
      await openStrava(tester, language: language);
      expect(find.text(t.connect), findsOneWidget);
      // The import is still to come: it is off, and stays so.
      expect(find.text('Import'), findsOneWidget);
      expect(find.text(t.import), findsOneWidget);
      expect(switches(tester), [(false, false), (false, true)]);
      await tester.tap(find.byType(AppSwitch).first);
      await tester.pumpAndSettle();
      expect(switches(tester), [(false, false), (false, true)]);
      expect(find.text(t.id), findsNothing);

      await tap(tester, t.signIn);
      for (final text in [t.sheet, t.hint, t.stays, t.id, t.secret]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await tap(tester, t.page);
      expect(opened, [Uri.parse('https://www.strava.com/settings/api')]);
      expect(
        tester
            .widgetList<TextField>(find.byType(TextField))
            .map((f) => f.obscureText),
        [false, true],
      );
      // Half of it is not enough.
      await enter(tester, secret: '', done: t.done);
      expect(find.text(t.both), findsOneWidget);
      expect(strava.page, isNull);
      await enter(tester, done: t.done);
      expect(find.byType(KeySheet), findsNothing);
      expect(strava.page!.queryParameters['client_id'], '123');
      expect(keychain.stored, {
        'strava_key': storedKey,
        'strava': FakeStrava.credentials,
      });
      expect(find.text(t.sync), findsOneWidget);
      expect(find.text(t.id), findsNothing);
      await back(tester);
      expect(find.text(t.none), findsOneWidget);
      expect(uploads(), isEmpty);

      await tap(tester, 'Strava');
      await tester.tap(find.byType(AppSwitch).last);
      await tester.pumpAndSettle();
      expect(switches(tester), [(false, false), (true, true)]);
      await tap(tester, t.sync);
      expect(uploads().single.body, contains('<TrainingCenterDatabase'));
      expect(await copies(), [('strava', '77', 'uploaded')]);
      await back(tester);
      expect(find.text(t.at), findsOneWidget);
      // Once.
      await tap(tester, 'Strava');
      await tap(tester, t.sync);
      expect(uploads(), hasLength(1));

      await tap(tester, t.out);
      expect(find.text(t.ask), findsOneWidget);
      expect(find.text(t.outHint), findsOneWidget);
      await tap(tester, t.out);
      expect(strava.to('deauthorize'), hasLength(1));
      expect(keychain.stored, {'strava_key': storedKey});
      // Entered once: the next login does not ask again.
      strava.page = null;
      await tap(tester, t.signIn);
      expect(find.byType(KeySheet), findsNothing);
      expect(strava.page, isNotNull);
      await tap(tester, t.out);
      await tap(tester, t.out);

      await tap(tester, '123');
      // The secret is not shown again.
      expect(find.text('geheim'), findsNothing);
      await tap(tester, t.remove);
      expect(keychain.stored, isEmpty);
      expect(find.text('123'), findsNothing);
      await tap(tester, t.signIn);
      expect(find.byType(KeySheet), findsOneWidget);
    });

    testWidgets('says what is wrong with the login ($language)', (
      tester,
    ) async {
      final (refused, missing, short, shortMissing) = language == 'en'
          ? (
              'Strava does not accept the client ID or secret. Sign in again and enter both anew.',
              'RunningMate may not do everything at Strava that syncing needs. Sign in again and '
                  'leave all boxes ticked there.',
              'Client ID or secret refused',
              'Permission missing',
            )
          : (
              'Strava nimmt die Client-ID oder das Secret nicht an. Melde dich neu an und gib '
                  'beides noch einmal ein.',
              'RunningMate darf bei Strava nicht alles, was der Abgleich braucht. Melde dich neu '
                  'an und lass dort alle Häkchen gesetzt.',
              'Client-ID oder Secret abgelehnt',
              'Berechtigung fehlt',
            );
      keychain.stored['strava_key'] = '{"id":"9","secret":"x"}';
      strava.answers['oauth/token'] = [FakeStrava.wrong(401, 'Application')];
      await openStrava(tester, language: language);
      await tap(tester, t.signIn);
      expect(find.text(refused), findsOneWidget);
      await back(tester);
      expect(find.text(short), findsOneWidget);
      await tap(tester, 'Strava');
      // Asks for the key again, with the ID to correct.
      await tap(tester, t.signIn);
      expect(find.widgetWithText(TextField, '9'), findsOneWidget);
      strava.allows = {'code': 'c', 'scope': 'read,activity:write'};
      await enter(tester, done: t.done);
      expect(keychain.stored, {'strava_key': storedKey});
      expect(find.text(refused), findsNothing);
      expect(find.text(missing), findsOneWidget);
      await back(tester);
      expect(find.text(shortMissing), findsOneWidget);
    });
  }

  testWidgets('a refused key that was changed is not asked for once more', (
    tester,
  ) async {
    keychain.stored['strava_key'] = '{"id":"9","secret":"x"}';
    strava.answers['oauth/token'] = [FakeStrava.wrong(401, 'Application')];
    await openStrava(tester);
    await tap(tester, 'Sign in at Strava');
    strava.allows = null;
    await tap(tester, 'Sign in at Strava');
    await enter(tester);
    // The page was left without signing in.
    expect(find.textContaining('does not accept'), findsNothing);
    strava.page = null;
    await tap(tester, 'Sign in at Strava');
    expect(find.byType(KeySheet), findsNothing);
    expect(strava.page!.queryParameters['client_id'], '123');
  });

  testWidgets('removing a refused key signs in nowhere', (tester) async {
    keychain.stored['strava_key'] = '{"id":"9","secret":"x"}';
    strava.answers['oauth/token'] = [FakeStrava.wrong(401, 'Application')];
    await openStrava(tester);
    await tap(tester, 'Sign in at Strava');
    strava.page = null;
    await tap(tester, 'Sign in at Strava');
    await tap(tester, 'Remove');
    expect(strava.page, isNull);
    expect(keychain.stored, isEmpty);
    expect(find.textContaining('does not accept'), findsNothing);
  });

  testWidgets('a key the keychain did not hand over at first is found', (
    tester,
  ) async {
    keychain
      ..stored['strava_key'] = storedKey
      ..error = Exception('locked');
    await openStrava(tester);
    keychain.error = null;
    await tap(tester, 'Sign in at Strava');
    expect(find.byType(KeySheet), findsNothing);
    expect(strava.page!.queryParameters['client_id'], '123');
  });

  testWidgets('closing the sheet signs in nowhere', (tester) async {
    await openStrava(tester);
    await tap(tester, 'Sign in at Strava');
    await tester.tap(find.byTooltip('Close without changing'));
    await tester.pumpAndSettle();
    expect(strava.page, isNull);
    expect(keychain.stored, isEmpty);
  });

  testWidgets('a key that is not stored signs in nowhere', (tester) async {
    await openStrava(tester);
    await tap(tester, 'Sign in at Strava');
    keychain.error = Exception('locked');
    await enter(tester);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(strava.page, isNull);
    expect(find.textContaining('does not accept'), findsNothing);
  });

  testWidgets('says that the page of Strava could not be opened', (
    tester,
  ) async {
    cannotOpen = Exception('no browser');
    await openStrava(tester);
    await tap(tester, 'Sign in at Strava');
    await tap(tester, 'Open the page of Strava');
    expect(find.text('The page could not be opened.'), findsOneWidget);
    cannotOpen = null;
    await tap(tester, 'Open the page of Strava');
    expect(find.text('The page could not be opened.'), findsNothing);
  });

  testWidgets('the key cannot be changed while one signs in', (tester) async {
    keychain.stored['strava_key'] = storedKey;
    final gate = Completer<void>();
    keychain.onWrite = () => gate.future;
    await openStrava(tester);
    await tester.tap(find.text('Sign in at Strava'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('123'));
    await tester.pump();
    expect(find.byType(KeySheet), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('what is at Strava, or came from its app, is not uploaded', (
    tester,
  ) async {
    await connect();
    addRun();
    addRun('b', DateTime(2030, 5, 19, 8), 'com.strava.stravaride');
    strava.pages = [
      [
        {
          'id': 42,
          'sport_type': 'Run',
          'start_date': morning.toUtc().toIso8601String(),
          'moving_time': 3600,
          'distance': 5010.0,
        },
      ],
    ];
    await open(tester);
    expect(uploads(), isEmpty);
    expect(await copies(), [('strava', '42', 'there')]);
    // Nothing came from there.
    expect(await testStore.activities(), hasLength(2));
  });

  testWidgets('an activity only Strava has does not come', (tester) async {
    await connect();
    strava.pages = [
      [
        {
          'id': 42,
          'sport_type': 'Run',
          'start_date': morning.toUtc().toIso8601String(),
          'moving_time': 3600,
          'distance': 5010.0,
        },
      ],
    ];
    await open(tester);
    expect(await testStore.activities(), isEmpty);
    await tap(tester, 'Connections');
    expect(find.text('Export · today, 9:20\u202fAM'), findsOneWidget);
  });

  testWidgets('trouble with Strava is only said there, the rest goes on', (
    tester,
  ) async {
    await connect();
    keychain.stored['garmin'] = 'secret';
    garmin.add('7', DateTime(2030, 5, 20, 6));
    addRun();
    for (final (answer, short) in [
      ((status: 503, body: ''), 'Not reached'),
      ((status: 403, body: ''), 'Unavailable at the moment'),
      (FakeStrava.wrong(400, 'RefreshToken'), 'Sign-in expired'),
      (FakeStrava.wrong(401, 'Application'), 'Client ID or secret refused'),
    ]) {
      strava.answers['oauth/token'] = [answer];
      await open(tester);
      expect(await testStore.activities(), hasLength(2), reason: short);
      expect(find.byType(WorkoutTile), findsNWidgets(2));
      await tap(tester, 'Connections');
      expect(find.text(short), findsOneWidget);
      final needsLogin = short.contains('expired') || short.contains('refused');
      expect(find.text('Sign in'), needsLogin ? findsOneWidget : findsNothing);
      // Apple Health and Garmin.
      expect(find.byType(SyncedMark), findsNWidgets(2));
      expect(uploads(), isEmpty);
    }
    // The next time it works.
    await open(tester);
    expect(uploads(), hasLength(2));
  });

  testWidgets('one activity Strava cannot use does not stop the others', (
    tester,
  ) async {
    await connect();
    addRun();
    addRun('b', DateTime(2030, 5, 19, 8));
    strava.answers['uploads/5'] = [
      (status: 200, body: jsonEncode({'id': 5, 'error': 'Bad file'})),
    ];
    await open(tester);
    expect(uploads(), hasLength(2));
    expect(
      {for (final (_, _, how) in await copies()) how},
      {'refused', 'uploaded'},
    );
    await tap(tester, 'Connections');
    expect(find.text('Not everything was transferred'), findsOneWidget);
  });

  testWidgets('a secret changed at Strava is entered anew', (tester) async {
    await connect();
    strava.answers['oauth/token'] = [FakeStrava.wrong(401, 'Application')];
    await openStrava(tester);
    await tap(tester, 'Sign in at Strava');
    // The login needs it as long as there is one.
    expect(find.text('Remove'), findsNothing);
    await enter(tester, secret: 'neu');
    expect(jsonDecode(keychain.stored['strava']!), {
      'id': '123',
      'secret': 'neu',
      'refresh': 'refresh 0',
    });
    expect(find.text('Sync now'), findsOneWidget);
  });

  testWidgets('a new key alone does not renew an expired login', (
    tester,
  ) async {
    await connect();
    strava.answers['oauth/token'] = [FakeStrava.wrong(401, 'Application')];
    await openStrava(tester);
    strava.allows = null;
    await tap(tester, '123');
    await enter(tester, secret: 'neu');
    expect(find.text('Sign in at Strava'), findsOneWidget);
    expect(find.textContaining('no longer counts'), findsOneWidget);
  });

  testWidgets('the token that replaces another one is kept', (tester) async {
    await connect();
    strava.refresh = 'refresh 1';
    await open(tester);
    expect(
      jsonDecode(keychain.stored['strava']!),
      containsPair('refresh', 'refresh 1'),
    );
    // Also after the app was started anew.
    strava.sent.clear();
    strava = FakeStrava(() => now)..refresh = 'refresh 1';
    await open(tester);
    expect(
      strava.to('oauth/token').single.body,
      contains('refresh_token=refresh+1'),
    );
  });

  testWidgets('signing out leaves nothing of a token that comes later', (
    tester,
  ) async {
    await connect();
    strava
      ..refresh = 'refresh 1'
      // It is replaced only when the login is given back.
      ..answers['oauth/token'] = [(status: 503, body: '')];
    await openStrava(tester);
    await tap(tester, 'Sign out');
    await tap(tester, 'Sign out');
    expect(strava.to('deauthorize'), hasLength(1));
    expect(keychain.stored, {'strava_key': storedKey});
  });

  testWidgets('a key that cannot be read is entered anew', (tester) async {
    keychain.stored['strava_key'] = 'broken';
    await openStrava(tester);
    await tap(tester, 'Sign in at Strava');
    expect(find.byType(KeySheet), findsOneWidget);
  });

  testWidgets('Garmin asks for no key', (tester) async {
    await open(tester);
    await tap(tester, 'Connections');
    await tap(tester, 'Garmin Connect');
    await tap(tester, 'Sign in at Garmin Connect');
    expect(garmin.keys, [null]);
    expect(keychain.stored, {'garmin': 'secret'});
    await tap(tester, 'Sign out');
    expect(find.textContaining('client ID'), findsNothing);
  });

  testWidgets('the sheet fits a small iPhone with large text', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    keychain.stored['strava_key'] = storedKey;
    await openStrava(tester, language: 'de');
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('123'));
    await tester.pumpAndSettle();
    await tap(tester, '123');
    await tester.ensureVisible(find.text('Fertig'));
    await tester.pumpAndSettle();
    await tap(tester, 'Fertig');
    expect(find.byType(KeySheet), findsOneWidget);
  });
}
