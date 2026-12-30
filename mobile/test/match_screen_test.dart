import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/profile/matching.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/profile_store.dart';
import 'package:runningmate_companion/profile/zones.dart';
import 'package:runningmate_companion/screens/activity_screen.dart';
import 'package:runningmate_companion/screens/match_screen.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';
import 'package:runningmate_companion/screens/pairing_screen.dart';
import 'package:runningmate_companion/screens/settings_screen.dart';
import 'package:runningmate_companion/widgets/app_back_button.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';
import 'package:runningmate_companion/widgets/app_tab_bar.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'sync_flyout.dart';

/// Matching the details with the Mac as the user sees it, through the whole app.
void main() {
  const own = [110, 128, 146, 164, 182];
  late DateTime now;
  late FakeHealth health;
  late FakeMac mac;

  setUp(() {
    now = DateTime(2030, 5, 20, 9, 20);
    health = FakeHealth();
    mac = FakeMac(now: () => now)..pair();
    testStore = memoryStore(now: () => now);
  });

  Future<Profile> stored() => ProfileStore(testStore).read(now);

  Future<void> store(
    WidgetTester tester,
    Map<Detail, Object?> entered, {
    bool isOn = false,
    ZoneMethod? method,
    bool fills = false,
  }) => tester.runAsync(
    () => ProfileStore(testStore).save(
      Profile(
        today: now,
        entered: entered,
        chosenMethod: method,
        fillsFromHealth: fills,
        matching: Matching(isOn: isOn),
      ),
    ),
  );

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester tester, {
    String language = 'en',
    bool toSettings = true,
    Size size = const Size(390, 1300),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
    await tester.pumpAndSettle();
    final english = language == 'en';
    final tab = toSettings
        ? (english ? 'More' : 'Mehr')
        : (english ? 'Connections' : 'Verbindungen');
    await tester.tap(find.text(tab));
    await tester.pumpAndSettle();
    if (!toSettings) return;
    await tapText(tester, english ? 'Settings' : 'Einstellungen');
  }

  /// The search of a Mac that is not there takes a while.
  Future<void> waitForMac(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 7));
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

  // After the one for Apple Health, before the one for the map.
  final matchSwitch = find.byType(AppSwitch).at(1);
  final screen = find.byType(MatchScreen);
  final apply = find.descendant(
    of: screen,
    matching: find.byType(FilledButton),
  );
  bool canApply(WidgetTester tester) =>
      tester.widget<FilledButton>(apply).onPressed != null;

  Finder card(String device, String value) => find.ancestor(
    of: find.text(value),
    matching: find.ancestor(
      of: find.text(device),
      matching: find.byType(InkWell),
    ),
  );

  /// The weights are 70 on the iPhone and 74 on the Mac.
  Future<void> differ(WidgetTester tester, {bool isOn = false}) async {
    await store(tester, {Detail.weight: 70.0}, isOn: isOn);
    mac.setDetail(Matched.weight, 74.0);
  }

  group('the switch in the settings', () {
    testWidgets('matches at once, and says when', (tester) async {
      await store(tester, {Detail.weight: 70.0});
      mac.setDetail(Matched.sex, Sex.female);
      await open(tester);
      expect(find.text('Off. Details stay on this iPhone.'), findsOneWidget);
      expect(find.textContaining('applies to both'), findsNothing);
      expect(mac.details, {Matched.sex: Sex.female});

      await tester.tap(matchSwitch);
      await tester.pumpAndSettle();
      expect(tester.widget<AppSwitch>(matchSwitch).value, isTrue);
      expect(find.text('Last matched just now'), findsOneWidget);
      expect(
        find.text('If you change something on one device, it applies to both.'),
        findsOneWidget,
      );
      expect(find.text('Female'), findsOneWidget);
      expect(mac.details[Matched.weight], 70.0);
      now = now.add(const Duration(minutes: 4));
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('Last matched 4 min ago'), findsOneWidget);

      await tester.tap(matchSwitch);
      await tester.pumpAndSettle();
      expect(find.text('Off. Details stay on this iPhone.'), findsOneWidget);
      expect(find.textContaining('applies to both'), findsNothing);
      expect(find.text('Female'), findsOneWidget);
      expect(mac.details[Matched.weight], 70.0);
      expect((await stored()).matching.isOn, isFalse);
    });

    testWidgets('says it to VoiceOver', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      const label = 'Match with your Mac\nOff. Details stay on this iPhone.';
      expect(
        tester.getSemantics(find.bySemanticsLabel(label)),
        isSemantics(isToggled: false, isEnabled: true, hasTapAction: true),
      );
      semantics.dispose();
    });

    testWidgets('knows what Apple Health has when it could not be read '
        'before', (tester) async {
      health
        ..accessError = Exception('made up')
        ..allSamples[HealthKind.weight] = [
          sample(DateTime(2030, 5, 18, 7), 72.1),
        ];
      mac.setDetail(Matched.weight, 74.0);
      await store(tester, const {}, fills: true);
      await open(tester);
      health.accessError = null;
      await tester.tap(matchSwitch);
      await tester.pumpAndSettle();
      expect(screen, findsOneWidget);
      expect(find.text('72.1 kg'), findsOneWidget);
    });

    for (final (language, notYet, reason) in [
      ('en', 'Not matched yet', 'The Mac does not answer'),
      ('de', 'Noch nicht abgeglichen', 'Der Mac antwortet nicht'),
    ]) {
      testWidgets('says why nothing was matched ($language)', (tester) async {
        await open(tester, language: language);
        mac.isReachable = false;
        await tester.tap(matchSwitch);
        await waitForMac(tester);
        expect(find.text(notYet), findsOneWidget);
        expect(find.text(reason), findsOneWidget);
        expect(tester.widget<AppSwitch>(matchSwitch).value, isTrue);
      });
    }

    testWidgets('says if the Mac does not know about it', (tester) async {
      mac.knowsDetails = false;
      await open(tester);
      await tester.tap(matchSwitch);
      await tester.pumpAndSettle();
      expect(
        find.text('Not matched yet. Is RunningMate up to date on the Mac?'),
        findsOneWidget,
      );
    });

    testWidgets('does not open what differs over other screens', (
      tester,
    ) async {
      await differ(tester);
      final gate = Completer<void>();
      await open(tester);
      mac.onRequest = (_) => gate.future;
      await tester.tap(matchSwitch);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byType(AppBackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      gate.complete();
      await tester.pumpAndSettle();
      expect(screen, findsNothing);
      expect(find.byType(SettingsScreen), findsNothing);
    });

    testWidgets('could not be stored', (tester) async {
      await open(tester);
      final database = (await tester.runAsync(() => testStore.database))!;
      await tester.runAsync(
        () => database.execute('ALTER TABLE profile RENAME TO gone'),
      );
      await tester.tap(matchSwitch);
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(tester.widget<AppSwitch>(matchSwitch).value, isFalse);
    });

    testWidgets('leads to what differs, and back without changing '
        'anything', (tester) async {
      await differ(tester);
      await open(tester);
      await tester.tap(matchSwitch);
      await tester.pumpAndSettle();
      expect(screen, findsOneWidget);
      expect(
        find.descendant(of: screen, matching: find.text('Settings')),
        findsOneWidget,
      );
      await tester.tap(find.byType(AppBackButton).last);
      await tester.pumpAndSettle();
      expect(screen, findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('1 detail differs'), findsOneWidget);
      expect(
        find.text('Until you choose, each device keeps its details.'),
        findsOneWidget,
      );
      expect(find.textContaining('applies to both'), findsNothing);
      expect(mac.details, {Matched.weight: 74.0});
      expect((await stored())[Detail.weight], 70.0);
      await tapText(tester, 'Choose what applies');
      expect(screen, findsOneWidget);
    });
  });

  group('the screen', () {
    for (final (language, title, count, only, applied, both) in [
      (
        'en',
        'What should apply?',
        'Three details differ between iPhone and Mac.',
        'Birthday and sex are only on the Mac. They will be taken over.',
        'Last matched just now',
        'Apply on both devices',
      ),
      (
        'de',
        'Was soll gelten?',
        'Drei Angaben unterscheiden sich zwischen iPhone und Mac.',
        'Geburtstag und Geschlecht hast du nur auf dem Mac angegeben. Sie werden übernommen.',
        'Zuletzt gerade eben',
        'Auf beiden Geräten übernehmen',
      ),
    ]) {
      testWidgets('applies what was chosen to both ($language)', (
        tester,
      ) async {
        health.allSamples[HealthKind.weight] = [
          sample(DateTime(2030, 5, 18, 7), 72.1),
        ];
        await store(
          tester,
          {Detail.maximumHeartRate: 185},
          method: ZoneMethod.percentMax,
          fills: true,
          isOn: true,
        );
        mac.hadDetails({
          Matched.birthday: DateTime(1980, 6, 2),
          Matched.sex: Sex.male,
          Matched.weight: 74.0,
          Matched.maximumHeartRate: 182,
          Matched.zones: const ZoneChoice(ZoneMethod.custom, own),
        });
        final german = language == 'de';
        await open(tester, language: language);
        await tapText(
          tester,
          german ? 'Auswählen, was gilt' : 'Choose what applies',
        );
        for (final text in [
          title,
          count,
          only,
          german ? '72,1 kg' : '72.1 kg',
          german ? 'Apple Health, 18. Mai' : 'Apple Health, May 18',
          german ? 'Vom Maximalpuls' : 'Of maximum heart rate',
          own.join(', '),
        ]) {
          expect(
            find.descendant(of: screen, matching: find.text(text)),
            findsOneWidget,
            reason: text,
          );
        }
        await tester.tap(card('Mac', german ? '74,0 kg' : '74.0 kg'));
        await tester.tap(card('Mac', german ? 'Eigene Grenzen' : 'Own limits'));
        await tester.pumpAndSettle();
        await tapText(tester, both);
        expect(screen, findsNothing);
        expect(find.text(applied), findsOneWidget);
        final here = await stored();
        expect(here[Detail.weight], 74.0);
        expect(here[Detail.sex], Sex.male);
        expect(here.zoneChoice, const ZoneChoice(ZoneMethod.custom, own));
        expect(mac.details, {
          Matched.birthday: DateTime(1980, 6, 2),
          Matched.sex: Sex.male,
          Matched.weight: 74.0,
          Matched.maximumHeartRate: 185,
          Matched.zones: const ZoneChoice(ZoneMethod.custom, own),
        });
      });
    }

    testWidgets('chooses the iPhone at first, and says so', (tester) async {
      final semantics = tester.ensureSemantics();
      await differ(tester, isOn: true);
      await open(tester);
      await tapText(tester, 'Choose what applies');
      SemanticsNode node(String label) =>
          tester.getSemantics(find.bySemanticsLabel(label));
      const here = 'iPhone\n70.0 kg\nEntered';
      const there = 'Mac\n74.0 kg\nEntered';
      expect(node(here), isSemantics(isChecked: true, hasTapAction: true));
      expect(node(there), isSemantics(isChecked: false, hasTapAction: true));
      expect(node(here), isSemantics(isInMutuallyExclusiveGroup: true));
      await tapText(tester, '74.0 kg');
      expect(node(here), isSemantics(isChecked: false));
      expect(node(there), isSemantics(isChecked: true));
      await tapText(tester, '70.0 kg');
      await tapText(tester, 'Apply on both devices');
      expect(mac.details, {Matched.weight: 70.0});
      semantics.dispose();
    });

    for (final (language, hint) in [
      (
        'en',
        'The maximum heart rate has to be above the minimum. Choose another one.',
      ),
      ('de', 'Der Maximalpuls muss über dem Minimalpuls liegen. Wähle anders.'),
    ]) {
      testWidgets('does not take heart rates that do not go together '
          '($language)', (tester) async {
        await store(tester, {
          Detail.maximumHeartRate: 125,
          Detail.minimumHeartRate: 60,
        }, isOn: true);
        mac.hadDetails({
          Matched.maximumHeartRate: 180,
          Matched.minimumHeartRate: 130,
        });
        await open(tester, language: language);
        await tapText(
          tester,
          language == 'en' ? 'Choose what applies' : 'Auswählen, was gilt',
        );
        expect(find.text(hint), findsNothing);
        expect(canApply(tester), isTrue);
        await tapText(tester, language == 'en' ? '130 bpm' : '130 S/min');
        expect(find.text(hint), findsOneWidget);
        expect(canApply(tester), isFalse);
        await tapText(tester, language == 'en' ? '180 bpm' : '180 S/min');
        expect(find.text(hint), findsNothing);
        expect(canApply(tester), isTrue);
      });
    }

    testWidgets('stays when the Mac is not reached, and works after '
        'that', (tester) async {
      await differ(tester, isOn: true);
      await open(tester);
      await tapText(tester, 'Choose what applies');
      await tapText(tester, '74.0 kg');
      mac.found = [];
      await tester.tap(apply);
      await tester.pump();
      expect(canApply(tester), isFalse);
      // The choice stays as it is meanwhile.
      await tester.tap(find.text('70.0 kg'));
      await waitForMac(tester);
      expect(screen, findsOneWidget);
      expect(find.text('The Mac was not reached'), findsOneWidget);
      expect((await stored())[Detail.weight], 70.0);
      await tester.tap(apply);
      await tester.pump();
      expect(find.text('The Mac was not reached'), findsNothing);
      await waitForMac(tester);
      expect(find.text('The Mac was not reached'), findsOneWidget);
      await tapText(tester, '70.0 kg');
      expect(find.text('The Mac was not reached'), findsNothing);
      await tapText(tester, '74.0 kg');
      mac.found = [mac.address];
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(screen, findsNothing);
      expect((await stored())[Detail.weight], 74.0);
    });

    testWidgets('stays when the Mac refuses', (tester) async {
      await differ(tester, isOn: true);
      mac.refusesDetails = 500;
      await open(tester);
      await tapText(tester, 'Choose what applies');
      await tapText(tester, 'Apply on both devices');
      expect(screen, findsOneWidget);
      expect(
        find.text('Your details could not be matched. Try again.'),
        findsOneWidget,
      );
      expect((await stored()).matching.at, isNull);
    });

    testWidgets('asks again if the Mac has something else by now', (
      tester,
    ) async {
      await differ(tester, isOn: true);
      await open(tester);
      await tapText(tester, 'Choose what applies');
      mac.setDetail(Matched.weight, 75.0);
      await tapText(tester, 'Apply on both devices');
      expect(
        find.text('Something changed meanwhile. Please check again.'),
        findsOneWidget,
      );
      expect(find.text('75.0 kg'), findsOneWidget);
      expect(mac.details, {Matched.weight: 75.0});
      await tapText(tester, 'Apply on both devices');
      expect(screen, findsNothing);
      expect(mac.details, {Matched.weight: 70.0});
    });

    testWidgets('closes when nothing is left to choose', (tester) async {
      await differ(tester, isOn: true);
      await open(tester);
      await tapText(tester, 'Choose what applies');
      mac.setDetail(Matched.weight, 70.0);
      await comeBack(tester);
      expect(screen, findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('goes on saying what was compared', (tester) async {
      health.allSamples[HealthKind.weight] = [
        sample(DateTime(2030, 5, 18, 7), 72.1),
      ];
      await store(tester, const {}, fills: true, isOn: true);
      mac.setDetail(Matched.weight, 74.0);
      await open(tester);
      await tapText(tester, 'Choose what applies');
      mac.isReachable = false;
      now = now.add(const Duration(hours: 1));
      health.allSamples[HealthKind.weight]!.add(
        sample(DateTime(2030, 5, 20, 10), 74),
      );
      await comeBack(tester);
      final mine = find.ancestor(
        of: find.text('Apple Health, May 18'),
        matching: find.byType(InkWell),
      );
      expect(
        find.descendant(of: mine, matching: find.text('72.1 kg')),
        findsOneWidget,
      );
      expect(find.text('Entered'), findsOneWidget);

      mac.isReachable = true;
      now = now.add(const Duration(hours: 1));
      health.allSamples[HealthKind.weight]!.add(
        sample(DateTime(2030, 5, 20, 11), 71),
      );
      await comeBack(tester);
      expect(find.text('71.0 kg'), findsOneWidget);
      expect(find.text('Apple Health, May 20'), findsOneWidget);
    });

    testWidgets('leaves the one below open if it is just closing', (
      tester,
    ) async {
      await differ(tester, isOn: true);
      await open(tester);
      await tapText(tester, 'Choose what applies');
      final controller = tester.widget<MatchScreen>(screen).mac;
      await tester.tap(find.byType(AppBackButton).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await controller.setMatches(false);
      await tester.pumpAndSettle();
      expect(screen, findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('closes when the Mac disconnected this iPhone', (tester) async {
      await differ(tester, isOn: true);
      await open(tester);
      await tapText(tester, 'Choose what applies');
      final apply = find.text('Apply on both devices');
      await tester.ensureVisible(apply);
      await tester.pumpAndSettle();
      // Nothing passes in between, so that the tap is what finds it out, not a question for a sync.
      mac.token = null;
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(screen, findsNothing);
      expect(find.text('No Mac paired'), findsOneWidget);
    });

    testWidgets('tells apart methods with other own limits', (tester) async {
      await tester.runAsync(
        () => ProfileStore(testStore).save(
          Profile(
            today: now,
            chosenMethod: ZoneMethod.karvonen,
            customBounds: const [100, 120, 140, 160, 180],
            matching: const Matching(isOn: true),
          ),
        ),
      );
      mac.hadDetails({
        Matched.zones: const ZoneChoice(ZoneMethod.karvonen, own),
      });
      await open(tester);
      await tapText(tester, 'Choose what applies');
      expect(find.text('Own limits: 100, 120, 140, 160, 180'), findsOneWidget);
      expect(find.text('Own limits: ${own.join(', ')}'), findsOneWidget);
    });

    testWidgets('names what is only on the iPhone', (tester) async {
      await store(tester, {
        Detail.weight: 70.0,
        Detail.maximumHeartRate: 180,
      }, isOn: true);
      mac.setDetail(Matched.weight, 74.0);
      await open(tester, language: 'de');
      await tapText(tester, 'Auswählen, was gilt');
      expect(
        find.text('Eine Angabe unterscheidet sich zwischen iPhone und Mac.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Maximalpuls gibt es nur auf dem iPhone. Diese Angabe wird übernommen.',
        ),
        findsOneWidget,
      );
    });

    for (final (language, textScale) in [('en', 1.4), ('de', 2.0)]) {
      testWidgets('fits a small iPhone with large text ($language)', (
        tester,
      ) async {
        await store(
          tester,
          {
            Detail.birthday: DateTime(1980),
            Detail.sex: Sex.female,
            Detail.weight: 70.0,
            Detail.maximumHeartRate: 180,
            Detail.minimumHeartRate: 50,
          },
          method: ZoneMethod.percentMax,
          isOn: true,
        );
        mac.hadDetails({
          Matched.birthday: DateTime(1981),
          Matched.sex: Sex.male,
          Matched.weight: 74.0,
          Matched.maximumHeartRate: 182,
          Matched.minimumHeartRate: 51,
          Matched.zones: const ZoneChoice(ZoneMethod.custom, own),
        });
        await open(
          tester,
          language: language,
          size: const Size(320, 568),
          textScale: textScale,
        );
        await tapText(
          tester,
          language == 'en' ? 'Choose what applies' : 'Auswählen, was gilt',
        );
        await tester.ensureVisible(apply);
        await tester.pumpAndSettle();
        await tester.tap(apply);
        await tester.pumpAndSettle();
        expect(screen, findsNothing);
        expect(mac.details[Matched.minimumHeartRate], 50);
      });
    }
  });

  group('the connections', () {
    for (final (language, title, count, choose, message) in [
      (
        'en',
        'What should apply?',
        'One detail differs between iPhone and Mac.',
        'Choose what applies',
        'Your details differ on iPhone and Mac',
      ),
      (
        'de',
        'Was soll gelten?',
        'Eine Angabe unterscheidet sich zwischen iPhone und Mac.',
        'Auswählen, was gilt',
        'Deine Angaben unterscheiden sich auf iPhone und Mac',
      ),
    ]) {
      testWidgets('lead to what differs ($language)', (tester) async {
        await differ(tester, isOn: true);
        await open(tester, language: language, toSettings: false);
        final all = language == 'en'
            ? 'Everything is synced'
            : 'Alles abgeglichen';
        expect(find.text(title), findsOneWidget);
        expect(find.text(count), findsOneWidget);
        expect(find.text(all), findsNothing);
        await tapText(tester, choose);
        expect(screen, findsOneWidget);
        await tester.tap(find.byType(AppBackButton).last);
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        // The button beside the title says it, too.
        await tester.tap(
          find.descendant(
            of: find.byType(AppTabBar),
            matching: find.text(
              language == 'en' ? 'Activities' : 'Aktivitäten',
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tapSync(tester);
        await tester.pumpAndSettle();
        expect(find.text(message), findsOneWidget);
        now = now.add(const Duration(hours: 1));
        health.allWorkouts = [workout('a', DateTime(2030, 5, 20, 8))];
        await tapSync(tester);
        await tester.pumpAndSettle();
        expect(
          find.text(
            language == 'en'
                ? '1 sent to the Mac, 0 received, your details differ on iPhone and Mac'
                : '1 an den Mac gesendet, 0 empfangen, deine Angaben unterscheiden sich auf iPhone '
                      'und Mac',
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('say that not everything was synced if the Mac does not know '
        'the details', (tester) async {
      await store(tester, const {}, isOn: true);
      mac.knowsDetails = false;
      await open(tester, toSettings: false);
      expect(find.text('Not everything was synced'), findsOneWidget);
      expect(find.text('Everything is synced'), findsNothing);
    });
  });

  group('pairing', () {
    Future<void> pair(
      WidgetTester tester, {
      bool settle = true,
      bool toSettings = false,
      Future<void> Function()? from,
    }) async {
      mac
        ..token = null
        ..stored = null;
      await open(tester, toSettings: toSettings);
      await from?.call();
      final button = find.text(from == null ? 'Pair' : 'Connect');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      final digits = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(PairingScreen),
              matching: find.byType(Text),
            ),
          )
          .where((text) => text.style?.fontSize == 30);
      mac.enter([for (final digit in digits) digit.data].join());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      // Before that nothing else is asked, even if it is known.
      expect(screen, findsNothing);
      await tester.tap(find.text('Do not send'));
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
    }

    testWidgets('goes on with what differs', (tester) async {
      await differ(tester);
      await pair(tester);
      expect(screen, findsOneWidget);
      expect(find.byType(PairingScreen), findsNothing);
      expect(
        find.descendant(of: screen, matching: find.text('Connections')),
        findsOneWidget,
      );
      await tapText(tester, 'Apply on both devices');
      expect(screen, findsNothing);
      expect(find.text('Everything is synced'), findsOneWidget);
      expect(mac.details, {Matched.weight: 70.0});
      await tester.pump(const Duration(seconds: 2));
    });

    for (final (screenBefore, title) in [
      ('the settings', 'Settings'),
      ('an activity', 'Activities'),
    ]) {
      testWidgets('from $screenBefore names it beside the way back there', (
        tester,
      ) async {
        await differ(tester);
        health.allWorkouts = [workout('a', DateTime(2030, 5, 20, 8))];
        await pair(
          tester,
          toSettings: title == 'Settings',
          from: title == 'Settings'
              ? null
              : () async {
                  await tapText(tester, 'Activities');
                  await tester.tap(find.byType(WorkoutTile));
                  await tester.pumpAndSettle();
                },
        );
        expect(
          find.descendant(of: screen, matching: find.text(title)),
          findsOneWidget,
        );
        await tester.tap(find.byType(AppBackButton).last);
        await tester.pumpAndSettle();
        expect(
          find.byType(title == 'Settings' ? SettingsScreen : ActivityScreen),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      });
    }

    testWidgets('does not open what differs over other screens', (
      tester,
    ) async {
      await differ(tester);
      final gate = Completer<void>();
      mac.onRequest = (request) async {
        if (request == 'GET details') await gate.future;
      };
      await pair(tester, settle: false);
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // The exchange finds it while the screen is closing.
      gate.complete();
      await tester.pumpAndSettle();
      expect(screen, findsNothing);
      // Nor does it once it is closed.
      await tapText(tester, 'Sync now');
      expect(screen, findsNothing);
      await tapText(tester, 'Choose what applies');
      expect(screen, findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('matches without a question if nothing differs', (
      tester,
    ) async {
      await store(tester, {Detail.weight: 70.0});
      await pair(tester);
      expect(screen, findsNothing);
      expect(find.text('Paired with your Mac'), findsOneWidget);
      expect(mac.details, {Matched.weight: 70.0});
      expect((await stored()).matching.isOn, isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });
}
