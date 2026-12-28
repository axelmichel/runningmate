import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/mac/mac_link.dart';
import 'package:runningmate_companion/mac/pairing_keys.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/providers.dart';
import 'package:runningmate_companion/providers/provider_controller.dart';
import 'package:runningmate_companion/screens/tab_header.dart';
import 'package:runningmate_companion/screens/activity_screen.dart';
import 'package:runningmate_companion/screens/connections_cards.dart';
import 'package:runningmate_companion/screens/pairing_screen.dart';
import 'package:runningmate_companion/screens/settings_parts.dart';
import 'package:runningmate_companion/screens/synced_with.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';
import 'package:runningmate_companion/texts.dart';
import 'package:runningmate_companion/theme/theme.dart';
import 'package:runningmate_companion/widgets/app_back_button.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';
import 'package:runningmate_companion/widgets/line_icon.dart';
import 'package:runningmate_companion/widgets/progress_line.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

/// The connection with the Mac as the user sees it.
void main() {
  final morning = DateTime(2030, 5, 20, 8);
  const second = Duration(seconds: 1);
  late DateTime now;
  late FakeHealth health;
  late FakeMac mac;

  setUp(() {
    now = DateTime(2030, 5, 20, 9, 20);
    health = FakeHealth();
    mac = FakeMac(now: () => now);
    testStore = memoryStore(now: () => now);
  });

  void addRun({String id = 'a', DateTime? start, int meters = 5000}) {
    health.allWorkouts.add(
      workout(id, start ?? morning, distanceMeters: meters),
    );
    health.allRoutes.add(route(start ?? morning, const Duration(hours: 1)));
  }

  Future<void> open(
    WidgetTester tester, {
    String language = 'en',
    bool settle = true,
    Size size = const Size(390, 1100),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    // Not the one that is open already.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      CompanionApp(
        providerKeychain: FakeProviderKeychain(),
        source: health,
        store: testStore,
        mac: mac.access,
        tiles: noTiles,
        background: inTest,
        now: () => now,
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  Future<void> openConnections(
    WidgetTester tester, {
    String language = 'en',
  }) async {
    await open(tester, language: language);
    await tester.tap(
      find.text(language == 'en' ? 'Connections' : 'Verbindungen'),
    );
    await tester.pumpAndSettle();
  }

  Future<void> wait(WidgetTester tester, [Duration time = second]) async {
    now = now.add(time);
    await tester.pump(time);
    await tester.pump();
  }

  /// The search of a Mac that is not there takes a while.
  Future<void> waitForMac(WidgetTester tester) async {
    await wait(tester, const Duration(seconds: 7));
    await tester.pumpAndSettle();
  }

  final button = find.descendant(
    of: find.byType(TabHeader),
    matching: find.byType(IconButton),
  );

  String shownCode(WidgetTester tester) => [
    for (final text in tester.widgetList<Text>(
      find.descendant(
        of: find.byType(PairingScreen),
        matching: find.byType(Text),
      ),
    ))
      if (RegExp(r'^\d$').hasMatch(text.data!) && text.style!.fontSize == 30)
        text.data,
  ].join();

  Future<void> leavePairing(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  for (final (
        language,
        notPaired,
        pair,
        title,
        waiting,
        paired,
        no,
        done,
        synced,
      )
      in [
        (
          'en',
          'Not paired yet',
          'Pair',
          'Pair with the Mac',
          'Waiting for your Mac…',
          'Paired with your Mac',
          'Do not send',
          'Done',
          'Everything is synced',
        ),
        (
          'de',
          'Noch nicht gekoppelt',
          'Koppeln',
          'Mit dem Mac koppeln',
          'Warte auf deinen Mac…',
          'Mit deinem Mac gekoppelt',
          'Nicht senden',
          'Fertig',
          'Alles abgeglichen',
        ),
      ]) {
    testWidgets('pairs from the tab, and exchanges at once ($language)', (
      tester,
    ) async {
      addRun();
      await openConnections(tester, language: language);
      expect(find.text(notPaired), findsOneWidget);
      await tester.tap(find.text(pair));
      await tester.pumpAndSettle();
      await wait(tester);
      expect(find.text(title), findsOneWidget);
      expect(find.text(waiting), findsOneWidget);
      final code = shownCode(tester);
      expect(code, hasLength(6));
      mac.enter(code);
      await wait(tester);
      await tester.pumpAndSettle();
      expect(find.text(paired), findsOneWidget);
      expect(find.text(waiting), findsNothing);
      expect(shownCode(tester), isEmpty);
      await tester.tap(find.text(no));
      await tester.pumpAndSettle();
      await tester.tap(find.text(done));
      await tester.pumpAndSettle();
      expect(find.byType(PairingScreen), findsNothing);
      expect(find.text(synced), findsOneWidget);
      expect(mac.activities, hasLength(1));
      await tester.pump(const Duration(seconds: 2));
    });
  }

  group('the daily values', () {
    final sends = find.widgetWithText(
      SwitchCard,
      'Send daily values to the Mac',
    );
    bool isOn(WidgetTester tester) => tester.widget<SwitchCard>(sends).value;

    /// Beside the sign of a warning.
    final tooOld = find.descendant(
      of: find.ancestor(
        of: find.byWidgetPredicate(
          (widget) => widget is LineIcon && widget.icon == LineIcons.warning,
        ),
        matching: find.byType(Row),
      ),
      matching: find.text(
        'Not sent: RunningMate on the Mac is too old. Update it.',
      ),
    );

    Future<void> tap(WidgetTester tester, String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    Future<void> turn(WidgetTester tester) async {
      await tester.tap(
        find.descendant(of: sends, matching: find.byType(AppSwitch)),
      );
      await tester.pumpAndSettle();
    }

    setUp(() => health.stepsFrom = {morning: 1200});

    for (final (language, pair, title, answer, isYes, done, card) in [
      (
        'en',
        'Pair',
        'Send daily values to the Mac?',
        'Send',
        true,
        'Done',
        'Send daily values to the Mac',
      ),
      (
        'de',
        'Koppeln',
        'Tageswerte an den Mac senden?',
        'Nicht senden',
        false,
        'Fertig',
        'Tageswerte an den Mac senden',
      ),
    ]) {
      testWidgets('are asked about once after pairing ($language)', (
        tester,
      ) async {
        await openConnections(tester, language: language);
        // Without a Mac there is nothing to turn on.
        expect(find.text(card), findsNothing);
        await tap(tester, pair);
        await wait(tester);
        expect(find.text(title), findsNothing);
        mac.enter(shownCode(tester));
        await wait(tester);
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(mac.dailyValues, isEmpty);
        await tap(tester, answer);
        expect(find.text(title), findsNothing);
        await tap(tester, done);
        expect(
          tester
              .widget<SwitchCard>(find.widgetWithText(SwitchCard, card))
              .value,
          isYes,
        );
        expect(mac.dailyValues.length, isYes ? 366 : 0);
        await tester.pump(const Duration(seconds: 2));
      });
    }

    testWidgets('are sent once they are turned on', (tester) async {
      mac.pair();
      await openConnections(tester);
      expect(isOn(tester), isFalse);
      expect(mac.dailyValues, isEmpty);
      await turn(tester);
      expect(isOn(tester), isTrue);
      expect(mac.dailyValues[DateTime(2030, 5, 20)]!.$2.values.steps, 1200);
      expect(find.text('Everything is synced'), findsOneWidget);
      expect(find.text('Sent: 366 days, last at 9:20\u202fAM'), findsOneWidget);
      // The button beside the title says the same.
      await tap(tester, 'Activities');
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        find.text('Everything is synced · daily values: 366 days'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      now = now.add(const Duration(days: 1));
      mac.isReachable = false;
      await tap(tester, 'Connections');
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('Sent: 366 days, last on May 20'), findsOneWidget);
    });

    testWidgets('can stay on the Mac or be deleted there', (tester) async {
      mac.pair();
      await openConnections(tester);
      await turn(tester);
      await turn(tester);
      expect(isOn(tester), isFalse);
      expect(find.text('Delete the daily values on the Mac?'), findsOneWidget);
      await tap(tester, 'Keep');
      expect(mac.dailyValues, isNotEmpty);

      await turn(tester);
      await turn(tester);
      mac.found = [];
      await tap(tester, 'Delete');
      const waiting = 'Those on the Mac are deleted as soon as it is reached.';
      expect(find.text(waiting), findsOneWidget);
      await waitForMac(tester);
      expect(mac.dailyValues, isNotEmpty);
      mac.found = [mac.address];
      await tap(tester, 'Sync now');
      expect(mac.dailyValues, isEmpty);
      expect(find.text(waiting), findsNothing);

      // There is nothing more to ask about.
      mac.refusesDailyValues = 404;
      await turn(tester);
      expect(find.text('Not everything was synced'), findsOneWidget);
      expect(tooOld, findsOneWidget);
      // Also after the app was started again, before the Mac is reached.
      mac.found = [];
      await open(tester, settle: false);
      await tester.pump(second);
      await tester.tap(find.text('Connections'));
      await tester.pump(second);
      expect(tooOld, findsOneWidget);
      mac.found = [mac.address];
      await waitForMac(tester);
      await tap(tester, 'Activities');
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Your daily values were not sent, as RunningMate on the Mac is too old',
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      await tap(tester, 'Connections');
      expect(tooOld, findsOneWidget);
      await turn(tester);
      expect(find.text('Delete the daily values on the Mac?'), findsNothing);
      expect(tooOld, findsNothing);
      expect(find.text('Off'), findsOneWidget);
    });

    testWidgets('it says when they were not sent', (tester) async {
      mac.pair();
      await openConnections(tester);
      mac.refusesDailyValues = 500;
      await turn(tester);
      expect(find.text('Not everything was synced'), findsOneWidget);
      expect(
        find.text('Not all sent. It is tried again with the next sync.'),
        findsOneWidget,
      );
      await tap(tester, 'Activities');
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('our daily values were not updated'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('disconnecting says that they stay there', (tester) async {
      mac.pair();
      await openConnections(tester);
      final stay = find.textContaining('Your daily values stay on the Mac');
      await tap(tester, 'Disconnect');
      expect(stay, findsNothing);
      await tap(tester, 'Cancel');
      await turn(tester);
      await tap(tester, 'Disconnect');
      expect(stay, findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Disconnect'));
      await tester.pumpAndSettle();
      expect(sends, findsNothing);
      expect(mac.dailyValues, isNotEmpty);
    });
  });

  testWidgets('shows how far the exchange is', (tester) async {
    for (var i = 1; i <= 3; i++) {
      addRun(
        id: '$i',
        start: morning.subtract(Duration(days: i)),
      );
    }
    health.stepsFrom = {morning: 1200};
    mac.pair();
    final gates = {
      for (final request in ['PUT healthkit/3', 'GET segments'])
        request: Completer<void>(),
    };
    mac.onRequest = (request) => gates[request]?.future;
    await open(tester, settle: false);
    await tester.pump(second);
    await tester.tap(find.text('Connections'));
    await tester.pump(second);
    double? share() =>
        tester.widget<ProgressLine>(find.byType(ProgressLine)).share;
    expect(find.text('Activities 2 of 3'), findsOneWidget);
    expect(share(), 2 / 3);
    gates['PUT healthkit/3']!.complete();
    await tester.pump(second);
    await tester.pump(second);
    expect(find.text('Segments…'), findsOneWidget);
    expect(share(), isNull);
    gates['GET segments']!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ProgressLine), findsNothing);
    expect(find.text('Everything is synced'), findsOneWidget);
  });

  test('says how far it is in every language', () {
    const days = (phase: SyncPhase.dailyValues, done: 62, total: 365);
    for (final (language, text) in [
      ('en', 'Daily values 62 of 365 days'),
      ('fr', 'Valeurs du jour 62 sur 365 jours'),
      ('de', 'Tageswerte 62 von 365 Tagen'),
    ]) {
      expect(Texts(Locale(language)).syncProgress(days), text);
    }
  });

  group('while pairing', () {
    Future<void> openPairing(
      WidgetTester tester, {
      String language = 'en',
    }) async {
      await openConnections(tester, language: language);
      await tester.tap(find.text(language == 'en' ? 'Pair' : 'Koppeln'));
      await tester.pump();
      await tester.pump(second);
      await wait(tester);
    }

    testWidgets('it says that no Mac was found', (tester) async {
      for (final (language, status, hint) in [
        ('en', 'Mac not found', 'Local Network'),
        ('de', 'Mac nicht gefunden', 'Lokales Netzwerk'),
      ]) {
        mac.found = [];
        await openPairing(tester, language: language);
        expect(find.textContaining(hint), findsNothing);
        await wait(tester, const Duration(seconds: 10));
        expect(find.text(status), findsOneWidget);
        expect(find.textContaining(hint), findsOneWidget);
        await leavePairing(tester);
      }
    });

    testWidgets('it says that the code was wrong, and how often it still '
        'counts', (tester) async {
      for (final (language, statuses, over) in [
        (
          'en',
          ['Wrong code, 2 tries left', 'Wrong code, 1 try left'],
          'Wrong code too often',
        ),
        (
          'de',
          ['Falscher Code, noch 2 Versuche', 'Falscher Code, noch 1 Versuch'],
          'Code zu oft falsch',
        ),
      ]) {
        await openPairing(tester, language: language);
        final code = shownCode(tester);
        final wrong = code == '111111' ? '222222' : '111111';
        for (final status in [...statuses, over]) {
          mac.enter(wrong);
          await wait(tester);
          expect(find.text(status), findsOneWidget);
        }
        // A new code can be tried again.
        await tester.tap(
          find.text(language == 'en' ? 'New code' : 'Neuer Code'),
        );
        await wait(tester);
        expect(find.text(over), findsNothing);
        mac.enter(shownCode(tester));
        await wait(tester);
        await tester.pumpAndSettle();
        expect(mac.stored, isNotNull);
        await leavePairing(tester);
        mac
          ..stored = null
          ..token = null;
      }
    });

    testWidgets('it says that the code has expired', (tester) async {
      for (final (language, status) in [
        ('en', 'The code has expired'),
        ('de', 'Der Code ist abgelaufen'),
      ]) {
        await openPairing(tester, language: language);
        await wait(tester, codeValidFor);
        expect(find.text(status), findsOneWidget);
        await leavePairing(tester);
      }
    });

    testWidgets('it says that the Mac has another iPhone', (tester) async {
      for (final (language, status) in [
        ('en', 'Mac is already paired'),
        ('de', 'Mac ist schon gekoppelt'),
      ]) {
        mac.token = [1];
        await openPairing(tester, language: language);
        expect(find.text(status), findsOneWidget);
        await leavePairing(tester);
      }
    });

    testWidgets('it says that the iPhone could not keep the Mac', (
      tester,
    ) async {
      for (final (language, status) in [
        ('en', 'Pairing did not work'),
        ('de', 'Koppeln hat nicht geklappt'),
      ]) {
        await openPairing(tester, language: language);
        mac
          ..keychainError = Exception('full')
          ..enter(shownCode(tester));
        await wait(tester);
        expect(find.text(status), findsOneWidget);
        await leavePairing(tester);
        mac
          ..keychainError = null
          ..token = null;
      }
    });

    testWidgets('the search ends when the screen is left', (tester) async {
      await openPairing(tester);
      expect(mac.searching, 1);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect((mac.searching, mac.openLinks), (0, 0));
    });

    testWidgets('a new code ends the search with the old one', (tester) async {
      await openPairing(tester);
      final old = shownCode(tester);
      await tester.tap(find.text('New code'));
      await tester.pump();
      await wait(tester, const Duration(seconds: 2));
      expect(shownCode(tester), isNot(old));
      expect((mac.searching, mac.openLinks), (1, 1));
      await leavePairing(tester);
    });

    testWidgets('VoiceOver reads the code digit by digit', (tester) async {
      final semantics = tester.ensureSemantics();
      await openPairing(tester);
      final code = shownCode(tester);
      expect(
        find.bySemanticsLabel('Code ${code.split('').join(' ')}'),
        findsOneWidget,
      );
      semantics.dispose();
      await leavePairing(tester);
    });
  });

  group('the tab of the connections', () {
    testWidgets('says how the last exchange went', (tester) async {
      for (final (language, texts) in [
        (
          'en',
          (
            now: 'Sync now',
            all: 'Everything is synced',
            ago: '4 min ago · in the same Wi-Fi',
            gone: 'The Mac was not reached',
            last: 'Last synced 4 min ago',
            some: 'Not everything was synced',
            failed: 'The sync did not work',
            health: 'Apple Health could not be read',
            cut: 'This iPhone was disconnected on the Mac',
          ),
        ),
        (
          'de',
          (
            now: 'Jetzt synchronisieren',
            all: 'Alles abgeglichen',
            ago: 'Vor 4 Min. · im selben WLAN',
            gone: 'Der Mac wurde nicht erreicht',
            last: 'Zuletzt abgeglichen vor 4 Min.',
            some: 'Nicht alles abgeglichen',
            failed: 'Die Synchronisierung hat nicht geklappt',
            health: 'Apple Health konnte nicht gelesen werden',
            cut: 'Dieses iPhone wurde am Mac getrennt',
          ),
        ),
      ]) {
        testStore = memoryStore(now: () => now);
        health = FakeHealth();
        mac = FakeMac(now: () => now)..pair();
        addRun();
        await openConnections(tester, language: language);
        // Opening the app exchanged already.
        expect(mac.activities, hasLength(1));
        expect(find.text(texts.all), findsOneWidget);
        await wait(tester, const Duration(minutes: 4));
        expect(find.text(texts.ago), findsOneWidget);

        mac.isReachable = false;
        await tester.tap(find.text(texts.now));
        await tester.pumpAndSettle();
        expect(find.text(texts.gone), findsOneWidget);
        expect(find.text(texts.last), findsOneWidget);

        health.accessError = Exception('no');
        await tester.tap(find.text(texts.now));
        await tester.pumpAndSettle();
        expect(find.text(texts.health), findsOneWidget);

        health.accessError = null;
        mac
          ..isReachable = true
          ..onRequest = (_) => throw const MacRefusal(500);
        await tester.tap(find.text(texts.now));
        await tester.pumpAndSettle();
        expect(find.text(texts.failed), findsOneWidget);

        addRun(id: 'b', start: DateTime(2030, 5, 19, 8), meters: 9000);
        mac
          ..onRequest = null
          ..refuses['b'] = 500;
        await tester.tap(find.text(texts.now));
        await tester.pumpAndSettle();
        expect(find.text(texts.some), findsOneWidget);

        mac.token = null;
        await tester.tap(find.text(texts.now));
        await tester.pumpAndSettle();
        expect(find.text(texts.cut), findsOneWidget);
        expect(find.text(texts.now), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('knows the Mac while Apple Health is still read', (
      tester,
    ) async {
      mac.pair();
      health.gate = Completer<void>();
      await open(tester, settle: false);
      await tester.pump();
      await tester.tap(find.text('Connections'));
      await tester.pump();
      expect(find.text('Disconnect'), findsOneWidget);
      health.gate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('says at once that the Mac was not reached', (tester) async {
      mac
        ..pair()
        ..found = [];
      await open(tester, settle: false);
      await tester.pump();
      await tester.tap(find.text('Connections'));
      await tester.pump();
      expect(find.text('The Mac was not reached'), findsNothing);
      await waitForMac(tester);
      expect(find.text('The Mac was not reached'), findsOneWidget);
    });

    testWidgets('cannot begin a second exchange during one', (tester) async {
      mac.pair();
      final gate = Completer<void>();
      await openConnections(tester);
      mac.onRequest = (_) => gate.future;
      await tester.tap(find.text('Sync now'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Syncing…'), findsNWidgets(2));
      final button = find.widgetWithText(FilledButton, 'Syncing…');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Sync now'), findsOneWidget);
    });

    for (final (language, disconnect, title, cancel, notPaired, failed) in [
      (
        'en',
        'Disconnect',
        'Disconnect the Mac?',
        'Cancel',
        'Not paired yet',
        'The Mac could not be disconnected. Try again.',
      ),
      (
        'de',
        'Trennen',
        'Verbindung zum Mac trennen?',
        'Abbrechen',
        'Noch nicht gekoppelt',
        'Der Mac konnte nicht getrennt werden. Versuche es noch einmal.',
      ),
    ]) {
      testWidgets('disconnects once that is confirmed ($language)', (
        tester,
      ) async {
        mac
          ..pair()
          ..add(const Origin('garmin', '7'), morning);
        await openConnections(tester, language: language);
        await tester.tap(find.text(disconnect));
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        await tester.tap(find.text(cancel));
        await tester.pumpAndSettle();
        expect(mac.stored, isNotNull);

        mac.keychainError = Exception('locked');
        await tester.tap(find.text(disconnect));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, disconnect));
        await tester.pumpAndSettle();
        expect(find.text(failed), findsOneWidget);
        expect(mac.stored, isNotNull);

        mac.keychainError = null;
        await tester.tap(find.text(disconnect));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, disconnect));
        await tester.pumpAndSettle();
        expect(find.text(notPaired), findsOneWidget);
        expect(mac.stored, isNull);
        expect(await testStore.activities(), hasLength(1));
      });
    }

    testWidgets('shows when Apple Health was read', (tester) async {
      final semantics = tester.ensureSemantics();
      addRun();
      for (final (language, text) in [
        ('en', 'Import · today, 9:20\u202fAM'),
        ('de', 'Import · heute, 09:20'),
      ]) {
        await openConnections(tester, language: language);
        expect(find.text(text), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Apple Health\n$text\n${language == 'en' ? 'Connected' : 'Verbunden'}',
          ),
          findsOneWidget,
        );
      }
      semantics.dispose();
    });

    testWidgets('says nothing of a read before the first', (tester) async {
      health.accessError = Exception('no');
      await openConnections(tester);
      expect(find.text('Import'), findsOneWidget);
    });

    testWidgets('has what comes later, dimmed for VoiceOver', (tester) async {
      final semantics = tester.ensureSemantics();
      await openConnections(tester);
      for (final label in ['TCX and GPX files\nImport from a folder\nChoose']) {
        final found = find.bySemanticsLabel(label);
        expect(
          tester.getSemantics(found),
          matchesSemantics(label: label, isButton: true, hasEnabledState: true),
          reason: label,
        );
        await tester.tap(found, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.byType(ConnectionsCards), findsOneWidget);
      }
      semantics.dispose();
    });

    testWidgets('pulling down exchanges, too', (tester) async {
      mac.pair();
      await openConnections(tester);
      addRun();
      await tester.fling(find.byType(ListView), const Offset(0, 500), 1000);
      await tester.pumpAndSettle();
      expect(mac.activities, hasLength(1));
    });
  });

  group('the button beside the title', () {
    for (final (language, tooltip, exchanged, more, nothing, gone, cut) in [
      (
        'en',
        'Sync now',
        '1 sent to the Mac, 2 received',
        '0 sent to the Mac, 0 received, 1 deleted, 1 failed',
        'Everything is synced',
        'The Mac was not reached',
        'This iPhone was disconnected on the Mac. '
            'Pair them again to go on syncing.',
      ),
      (
        'de',
        'Jetzt synchronisieren',
        '1 an den Mac gesendet, 2 empfangen',
        '0 an den Mac gesendet, 0 empfangen, 1 gelöscht, 1 fehlgeschlagen',
        'Alles abgeglichen',
        'Der Mac wurde nicht erreicht',
        'Dieses iPhone wurde am Mac getrennt. '
            'Kopple beide neu, um weiter abzugleichen.',
      ),
    ]) {
      testWidgets('exchanges and says what happened ($language)', (
        tester,
      ) async {
        mac.pair();
        await open(tester, language: language);
        expect(find.byTooltip(tooltip), findsOneWidget);
        now = now.add(const Duration(minutes: 1));
        addRun();
        mac
          ..add(const Origin('garmin', '7'), DateTime(2030, 5, 19, 8))
          ..add(const Origin('garmin', '8'), DateTime(2030, 5, 18, 8));
        Future<void> expectMessage(String text) async {
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(find.text(text), findsOneWidget);
          now = now.add(const Duration(minutes: 1));
        }

        await expectMessage(exchanged);
        expect(find.byType(WorkoutTile), findsNWidgets(3));
        await expectMessage(nothing);
        mac
          ..remove('garmin/7')
          ..find('garmin/8')!.changed = mac.seconds
          ..refuses['garmin/8'] = 422;
        await expectMessage(more);
        expect(find.byType(WorkoutTile), findsNWidgets(2));
        mac.isReachable = false;
        await expectMessage(gone);
        // All the rest works without it.
        await tester.tap(find.byType(WorkoutTile).first);
        await tester.pumpAndSettle();
        expect(find.byType(ActivityScreen), findsOneWidget);
        await tester.tap(find.byType(AppBackButton));
        await tester.pumpAndSettle();
        mac
          ..isReachable = true
          ..token = null;
        await expectMessage(cut);
      });
    }

    testWidgets('says nothing if the iPhone was locked meanwhile', (
      tester,
    ) async {
      mac.pair();
      addRun();
      await open(tester);
      health.accessError = const HealthLocked();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      // Also if only the route could not be read any more.
      health
        ..accessError = null
        ..routesError = const HealthLocked();
      addRun(id: 'b', start: DateTime(2030, 5, 19, 8));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(mac.requests, isNotEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });
  });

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

  testWidgets('exchanges whenever the app is shown again', (tester) async {
    mac.pair();
    await open(tester);
    addRun();
    await comeBack(tester);
    expect(mac.activities, hasLength(1));
  });

  testWidgets('an open activity shows what the Mac changed', (tester) async {
    mac.pair();
    final onMac = mac.add(
      const Origin('garmin', '7'),
      morning,
      tcx: trackOf(morning, const Duration(hours: 1), withHeartRate: false),
    );
    await open(tester);
    await tester.tap(find.byType(WorkoutTile));
    await tester.pumpAndSettle();
    expect(find.text('No heart rate'), findsOneWidget);
    now = now.add(const Duration(minutes: 5));
    onMac
      ..tcx = trackOf(morning, const Duration(hours: 1))
      ..changed = mac.seconds;
    await comeBack(tester);
    expect(find.text('No heart rate'), findsNothing);
  });

  testWidgets('works without the Mac, which is only not reached', (
    tester,
  ) async {
    mac
      ..pair()
      ..found = [];
    addRun();
    await open(tester, settle: false);
    await tester.pump();
    await tester.pump();
    // Shown long before the search ends.
    expect(find.byType(WorkoutTile), findsOneWidget);
    await waitForMac(tester);
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.text('Connections'));
    await tester.pumpAndSettle();
    expect(find.text('The Mac was not reached'), findsOneWidget);
    expect(find.text('Not synced yet'), findsOneWidget);
  });

  group('"Synced with"', () {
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

    for (final (language, sent, already, route, no, similar, refused, later) in [
      (
        'en',
        'Transferred today, 9:20\u202fAM',
        'Already on the Mac',
        'Waits on the Mac for its route to be drawn',
        'Not transferred, as it has no route',
        'Not transferred: the Mac has a similar activity that day',
        'Not transferred: the Mac could not use it',
        'Not transferred yet',
      ),
      (
        'de',
        'Übertragen heute, 09:20',
        'War schon am Mac',
        'Wartet am Mac darauf, dass du die Strecke zeichnest',
        'Nicht übertragen, weil es keine Strecke gibt',
        'Nicht übertragen: Am Mac gibt es an dem Tag eine ähnliche Aktivität',
        'Nicht übertragen: Der Mac konnte damit nichts anfangen',
        'Noch nicht übertragen',
      ),
    ]) {
      for (final (name, prepare, text) in <(String, void Function(), String)>[
        ('transferred', addRun, sent),
        (
          'there from another source',
          () {
            addRun();
            mac.add(const Origin('garmin', '7'), morning);
          },
          already,
        ),
        (
          'waiting for a route',
          () => health.allWorkouts = [workout('a', morning)],
          route,
        ),
        (
          'without a route',
          () => health.allWorkouts = [workout('a', morning, sport: 'yoga')],
          no,
        ),
        (
          'similar to another',
          () {
            addRun();
            mac.add(const Origin('garmin', '7'), DateTime(2030, 5, 20, 6));
          },
          similar,
        ),
        (
          'refused',
          () {
            addRun();
            mac.refuses['a'] = 422;
          },
          refused,
        ),
        (
          'still to come',
          () {
            addRun();
            mac.isReachable = false;
          },
          later,
        ),
      ]) {
        testWidgets('says of the Mac: $name ($language)', (tester) async {
          mac.pair();
          prepare();
          await open(tester, language: language);
          await openActivity(tester);
          expect(rows(tester), contains(text));
        });
      }
    }

    testWidgets('names the source of an activity of the Mac', (tester) async {
      for (final (origin, name, icon) in [
        (const Origin('garmin', '7'), 'Garmin Connect', LineIcons.watch),
        (const Origin('strava', '7'), 'Strava', LineIcons.mountain),
        (const Origin('file', 'a.tcx'), 'File', LineIcons.folder),
      ]) {
        testStore = memoryStore(now: () => now);
        mac = FakeMac(now: () => now)
          ..pair()
          ..add(origin, morning);
        await open(tester);
        await openActivity(tester);
        expect(rows(tester), [
          'Synced with',
          name,
          'Source',
          'RunningMate on the Mac',
          'Transferred today, 9:20\u202fAM',
        ]);
        final icons = find.descendant(
          of: find.byType(SyncedWith),
          matching: find.byType(LineIcon),
        );
        expect(tester.widget<LineIcon>(icons.first).icon, icon);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('follows the Mac and the providers on its own', (tester) async {
      mac.pair();
      final shown = HealthController(health, testStore, now: () => now);
      final controller = MacController(
        health: shown,
        profile: profileOf(shown, health, testStore),
        source: health,
        healthStore: testStore,
        access: mac.access,
        background: inTest,
      );
      final providers = ProviderController(
        providers: activityProviders,
        health: shown,
        source: health,
        healthStore: testStore,
        keychain: FakeProviderKeychain()..stored['garmin'] = 'secret',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          localizationsDelegates: const [Texts.delegate],
          home: Scaffold(
            body: SyncedWith(
              workout('a', morning),
              mac: controller,
              providers: providers,
              now: () => now,
            ),
          ),
        ),
      );
      expect(find.text('Connect'), findsOneWidget);
      await controller.open();
      await tester.pump();
      expect(find.text('Connect'), findsNothing);
      expect(find.text('Not transferred yet'), findsOneWidget);
      expect(find.text('Garmin Connect'), findsNothing);
      await providers.open();
      await tester.pump();
      expect(find.text('Garmin Connect'), findsOneWidget);
    });

    testWidgets('pairs from there, and then says what the Mac has', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      addRun();
      await open(tester);
      await openActivity(tester);
      final row = find.text('RunningMate on the Mac');
      expect(
        tester.getSemantics(row),
        isSemantics(
          label: 'RunningMate on the Mac\nConnect',
          isButton: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
      await wait(tester);
      mac.enter(shownCode(tester));
      await wait(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Do not send'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(rows(tester), contains(startsWith('Transferred today')));
      semantics.dispose();
      await tester.pump(const Duration(seconds: 2));
    });
  });

  testWidgets('an activity of the Mac without heart rate has no zones', (
    tester,
  ) async {
    for (final (language, analysis, text) in [
      (
        'en',
        'Analysis',
        'Zones and training effect are only there for activities with heart rate.',
      ),
      (
        'de',
        'Auswertung',
        'Zonen und Trainingseffekt gibt es nur für Aktivitäten mit Herzfrequenz.',
      ),
    ]) {
      testStore = memoryStore(now: () => now);
      mac = FakeMac(now: () => now)
        ..pair()
        ..add(
          const Origin('garmin', '7'),
          morning,
          tcx: trackOf(morning, const Duration(hours: 1), withHeartRate: false),
        );
      await open(tester, language: language);
      await tester.tap(find.byType(WorkoutTile).first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(analysis),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(analysis));
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('fits a small iPhone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final paired in [true, false]) {
      if (paired) mac.pair();
      await open(tester, language: 'de', size: const Size(320, 568));
      await tester.tap(find.text('Verbindungen'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.byType(ConnectionsCards), findsOneWidget);
      if (!paired) {
        await tester.drag(find.byType(ListView), const Offset(0, 1000));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Koppeln'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Koppeln'));
        await tester.pump();
        await tester.pump(second);
        await wait(tester);
        expect(find.byType(PairingScreen), findsOneWidget);
      }
      await leavePairing(tester);
      mac
        ..stored = null
        ..token = null;
    }
  });
}
