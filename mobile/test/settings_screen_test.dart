import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/profile/matching.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/profile_store.dart';
import 'package:runningmate_companion/profile/zones.dart';
import 'package:runningmate_companion/screens/detail_sheet.dart';
import 'package:runningmate_companion/screens/pairing_screen.dart';
import 'package:runningmate_companion/screens/settings_screen.dart';
import 'package:runningmate_companion/screens/zones_screen.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

/// The settings and the heart rate zones as the user sees them, through the whole app.
void main() {
  final now = DateTime(2030, 5, 20, 9, 20);
  late FakeHealth health;
  late FakeMac mac;

  setUp(() {
    health = FakeHealth();
    mac = FakeMac(now: () => now);
    testStore = memoryStore(now: () => now);
  });

  /// What is stored, as the app reads it at its next start.
  Future<Profile> stored() => ProfileStore(testStore).read(now);
  Future<void> store(
    Map<Detail, Object?> entered, {
    bool fills = false,
    ZoneMethod? method,
    List<int>? bounds,
    Matching matching = const Matching(),
  }) => ProfileStore(testStore).save(
    Profile(
      matching: matching,
      today: now,
      entered: entered,
      fillsFromHealth: fills,
      chosenMethod: method,
      customBounds: bounds,
    ),
  );

  Future<void> open(
    WidgetTester tester, {
    String language = 'en',
    bool toSettings = true,
    double textScale = 1,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(390, 1100);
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
    if (settle) await tester.pumpAndSettle();
    if (!toSettings) return;
    final english = language == 'en';
    await tester.tap(find.text(english ? 'More' : 'Mehr'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(english ? 'Settings' : 'Einstellungen'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) =>
      tap(tester, find.text(text));

  /// The row or card with this name says all of [texts].
  void expectRow(String name, List<String> texts) {
    final row = find.ancestor(
      of: find.text(name),
      matching: find.byType(MergeSemantics),
    );
    for (final text in texts) {
      expect(
        find.descendant(of: row.first, matching: find.text(text)),
        findsOneWidget,
        reason: '$name: $text',
      );
    }
  }

  final fillSwitch = find.byType(AppSwitch).first;
  final field = find.descendant(
    of: find.byType(DetailSheet),
    matching: find.byType(TextField),
  );
  String typed(WidgetTester tester) =>
      tester.widget<TextField>(field).controller!.text;

  group('without any detail', () {
    testWidgets('says what each would be good for', (tester) async {
      await open(tester);
      expectRow('Birthday', ['For zones and VO2max', 'Enter']);
      expectRow('Sex', ['For comparing your VO2max', 'Enter']);
      expectRow('Weight', ['For calories and power', 'Enter']);
      for (final name in ['Maximum heart rate', 'Resting heart rate']) {
        expectRow(name, ['For zones and training effect', 'Enter']);
      }
      expectRow('Heart rate zones', ['Not set yet']);
      // There is nothing to delete.
      expect(find.text('Delete all details'), findsNothing);
      expect(tester.widget<AppSwitch>(fillSwitch).value, isFalse);
    });

    testWidgets('in German', (tester) async {
      await open(tester, language: 'de');
      expectRow('Geburtstag', ['Für Zonen und VO2max', 'Angeben']);
      expectRow('Geschlecht', ['Für den Vergleich der VO2max', 'Angeben']);
      expectRow('Gewicht', ['Für Kalorien und Leistung', 'Angeben']);
      expectRow('Maximalpuls', ['Für Zonen und Trainingseffekt', 'Angeben']);
      expectRow('Ruhepuls', ['Für Zonen und Trainingseffekt', 'Angeben']);
      expectRow('Herzfrequenzzonen', ['Noch nicht festgelegt']);
    });

    testWidgets('the app asks for nothing and shows everything', (
      tester,
    ) async {
      health.user = (birthday: DateTime(1984, 6, 12), sex: Sex.male);
      final start = DateTime(2030, 5, 20, 7);
      health.allWorkouts.add(workout('a', start, distanceMeters: 5000));
      await open(tester, toSettings: false);
      expect(find.byType(DetailSheet), findsNothing);
      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.text('Running'), findsOneWidget);
      expect(health.characteristicsRequests, 0);
      expect(health.characteristicsReads, 0);
      expect(tester.takeException(), isNull);
    });
  });

  group('entering', () {
    testWidgets('steps a weight, stores it with Done and shows it again', (
      tester,
    ) async {
      await open(tester);
      await tapText(tester, 'Weight');
      expect(typed(tester), '70.0');
      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.byTooltip('Less'));
      expect(typed(tester), '70.1');
      expect((await stored()).isEmpty, isTrue);
      await tapText(tester, 'Done');
      expect(find.byType(DetailSheet), findsNothing);
      expectRow('Weight', ['70.1 kg', 'For calories and power']);

      await open(tester);
      expectRow('Weight', ['70.1 kg']);
    });

    testWidgets('types a number, also with a comma', (tester) async {
      await open(tester, language: 'de');
      await tapText(tester, 'Gewicht');
      await tester.enterText(field, '82,5');
      await tapText(tester, 'Fertig');
      expectRow('Gewicht', ['82,5 kg']);
      expect((await stored())[Detail.weight], 82.5);

      await tapText(tester, 'Maximalpuls');
      await tester.enterText(field, '185');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expectRow('Maximalpuls', ['185 S/min']);
      expect((await stored()).maximumHeartRate, 185);
    });

    testWidgets('lets nothing else be typed', (tester) async {
      await open(tester);
      await tapText(tester, 'Weight');
      for (final wrong in ['70.55', '7000', '7a', '-7', '7.5.']) {
        await tester.enterText(field, wrong);
        expect(typed(tester), '70.0', reason: wrong);
      }
      await tap(tester, find.byTooltip('Close without changing'));
      await tapText(tester, 'Resting heart rate');
      await tester.enterText(field, '55.5');
      expect(typed(tester), '60');
    });

    testWidgets('closing discards', (tester) async {
      await open(tester);
      await tapText(tester, 'Weight');
      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.byTooltip('Close without changing'));
      expectRow('Weight', ['Enter']);
      await tapText(tester, 'Weight');
      await tap(tester, find.byTooltip('More'));
      // Beside the sheet.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(DetailSheet), findsNothing);
      expectRow('Weight', ['Enter']);
      expect((await stored()).isEmpty, isTrue);
    });

    testWidgets('names the limits and stores nothing beyond them', (
      tester,
    ) async {
      await open(tester);
      for (final (name, wrong, limits) in [
        ('Weight', '19.9', 'Between 20 and 300 kg'),
        ('Weight', '', 'Between 20 and 300 kg'),
        ('Maximum heart rate', '231', 'Between 100 and 230 bpm'),
        ('Resting heart rate', '29', 'Between 30 and 120 bpm'),
      ]) {
        await tapText(tester, name);
        await tester.enterText(field, wrong);
        expect(find.text(limits), findsNothing);
        await tapText(tester, 'Done');
        expect(find.text(limits), findsOneWidget);
        await tester.enterText(field, '110');
        await tester.pump();
        expect(find.text(limits), findsNothing);
        await tap(tester, find.byTooltip('Close without changing'));
      }
      expect((await stored()).isEmpty, isTrue);
    });

    testWidgets('stops stepping at the limits', (tester) async {
      await open(tester);
      await tapText(tester, 'Resting heart rate');
      await tester.enterText(field, '119');
      await tester.pump();
      await tap(tester, find.byTooltip('More'));
      expect(typed(tester), '120');
      await tap(tester, find.byTooltip('More'));
      expect(typed(tester), '120');
      // One that is far off comes back to them.
      await tester.enterText(field, '5');
      await tester.pump();
      await tap(tester, find.byTooltip('More'));
      expect(typed(tester), '30');
      await tap(tester, find.byTooltip('Less'));
      expect(typed(tester), '30');
    });

    testWidgets('keeps the maximum above the resting heart rate', (
      tester,
    ) async {
      await tester.runAsync(
        () =>
            store({Detail.maximumHeartRate: 115, Detail.restingHeartRate: 105}),
      );
      await open(tester);
      await tapText(tester, 'Resting heart rate');
      await tester.enterText(field, '115');
      await tapText(tester, 'Done');
      expect(
        find.text('Between 30 and 114 bpm, below your maximum heart rate'),
        findsOneWidget,
      );
      await tap(tester, find.byTooltip('Close without changing'));
      await tapText(tester, 'Maximum heart rate');
      await tester.enterText(field, '105');
      await tapText(tester, 'Done');
      expect(
        find.text('Between 106 and 230 bpm, above your resting heart rate'),
        findsOneWidget,
      );
    });

    testWidgets('picks the birthday with the date picker of iOS', (
      tester,
    ) async {
      await open(tester);
      await tapText(tester, 'Birthday');
      final picker = tester.widget<CupertinoDatePicker>(
        find.byType(CupertinoDatePicker),
      );
      expect(picker.mode, CupertinoDatePickerMode.date);
      expect(picker.minimumDate, DateTime(1901));
      expect(picker.maximumDate, DateTime(2030, 5, 20));
      picker.onDateTimeChanged(DateTime(2000, 2, 29));
      await tapText(tester, 'Done');
      expectRow('Birthday', ['Feb 29, 2000', '30 years']);
      expect((await stored()).birthday, DateTime(2000, 2, 29));
    });

    testWidgets('picks a sex, or none', (tester) async {
      await open(tester);
      await tapText(tester, 'Sex');
      await tapText(tester, 'Female');
      await tapText(tester, 'Done');
      expectRow('Sex', ['Female', 'For comparing your VO2max']);
      await tapText(tester, 'Sex');
      await tapText(tester, 'Not specified');
      await tapText(tester, 'Done');
      expectRow('Sex', ['Enter']);
      expect((await stored())[Detail.sex], isNull);
    });

    testWidgets('removes each detail by itself', (tester) async {
      await tester.runAsync(
        () => store({
          Detail.birthday: DateTime(1984, 6, 12),
          Detail.sex: Sex.male,
          Detail.weight: 72.1,
          Detail.maximumHeartRate: 185,
          Detail.restingHeartRate: 51,
        }),
      );
      await open(tester);
      final names = {
        Detail.birthday: 'Birthday',
        Detail.sex: 'Sex',
        Detail.weight: 'Weight',
        Detail.maximumHeartRate: 'Maximum heart rate',
        Detail.restingHeartRate: 'Resting heart rate',
      };
      for (final MapEntry(key: detail, value: name) in names.entries) {
        await tapText(tester, name);
        await tapText(tester, 'Remove');
        expectRow(name, ['Enter']);
        final left = await stored();
        expect(left[detail], isNull);
        for (final other in Detail.values) {
          expect(left[other] == null, other.index <= detail.index);
        }
      }
      expectRow('Heart rate zones', ['Not set yet']);
      expect(find.text('Delete all details'), findsNothing);
    });

    testWidgets('says so if it could not be stored', (tester) async {
      await open(tester);
      await tapText(tester, 'Resting heart rate');
      await tapText(tester, 'Done');
      final database = await testStore.database;
      await database.execute('ALTER TABLE profile RENAME TO gone');
      await tapText(tester, 'Weight');
      await tapText(tester, 'Done');
      expect(
        find.text('The change could not be saved. Try again.'),
        findsOneWidget,
      );
      // It is not shown as if it were.
      expectRow('Weight', ['Enter']);
      expectRow('Resting heart rate', ['60 bpm']);
      await database.execute('ALTER TABLE gone RENAME TO profile');
      await tapText(tester, 'Maximum heart rate');
      await tapText(tester, 'Done');
      expect((await stored()).maximumHeartRate, 180);
    });
  });

  testWidgets('a change keeps what could not be read at the start', (
    tester,
  ) async {
    await tester.runAsync(() => store({Detail.maximumHeartRate: 185}));
    final database = await testStore.database;
    await database.execute('ALTER TABLE profile RENAME TO gone');
    await open(tester);
    expectRow('Maximum heart rate', ['Enter']);
    await database.execute('ALTER TABLE gone RENAME TO profile');
    await tapText(tester, 'Weight');
    await tapText(tester, 'Done');
    expectRow('Maximum heart rate', ['185 bpm']);
    expect((await stored()).entered, {
      Detail.maximumHeartRate: 185,
      Detail.weight: 70.0,
    });
  });

  testWidgets('shows what is stored while Apple Health is still read', (
    tester,
  ) async {
    await tester.runAsync(
      () => store({Detail.maximumHeartRate: 185}, fills: true),
    );
    health.allSamples[HealthKind.weight] = [
      sample(DateTime(2030, 5, 18, 7), 72.1),
    ];
    health.gate = Completer();
    await open(tester, toSettings: false, settle: false);
    Future<void> pump() async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await pump();
    await tester.tap(find.text('More'));
    await pump();
    await tester.tap(find.text('Settings'));
    await pump();
    expectRow('Maximum heart rate', ['185 bpm']);
    expectRow('Weight', ['Enter']);
    // It appears on the open screen.
    health.gate!.complete();
    await tester.pumpAndSettle();
    expectRow('Weight', ['72.1 kg', 'Apple Health, May 18']);
  });

  group('Apple Health', () {
    setUp(() {
      health.user = (birthday: DateTime(1984, 6, 12), sex: Sex.female);
      health.allSamples = {
        HealthKind.weight: [
          sample(DateTime(2030, 5, 15, 7), 73),
          sample(DateTime(2030, 5, 18, 7), 72.14),
        ],
        HealthKind.restingHeartRate: [
          // Eight days ago.
          sample(DateTime(2030, 5, 13, 7), 90),
          sample(DateTime(2030, 5, 14, 7), 50),
          sample(DateTime(2030, 5, 20, 7), 53),
        ],
      };
    });

    testWidgets('fills what was not entered once that is turned on', (
      tester,
    ) async {
      await tester.runAsync(() => store({Detail.sex: Sex.male}));
      await open(tester);
      expectRow('Weight', ['Enter']);
      expect(health.characteristicsRequests, 0);

      await tap(tester, fillSwitch);
      expect(health.characteristicsRequests, 1);
      expectRow('Weight', ['72.1 kg', 'Apple Health, May 18']);
      expectRow('Birthday', ['Jun 12, 1984', '45 years · Apple Health']);
      expectRow('Sex', ['Male', 'For comparing your VO2max']);
      // It is only offered.
      expectRow('Resting heart rate', ['Enter']);

      // At the next start it is there at once, and nothing is asked.
      health.characteristicsGate = Completer();
      await open(tester);
      expectRow('Birthday', ['Jun 12, 1984']);
      expectRow('Weight', ['72.1 kg']);
      expect(health.characteristicsRequests, 1);
      health.characteristicsGate!.complete();
      await tester.pumpAndSettle();

      await tap(tester, fillSwitch);
      expectRow('Weight', ['Enter']);
      expectRow('Birthday', ['Enter']);
      expectRow('Sex', ['Male']);
      expect((await stored()).health, isEmpty);
    });

    testWidgets('reads the birthday again when the app opens', (tester) async {
      await open(tester);
      await tap(tester, fillSwitch);
      health.user = (birthday: DateTime(1985, 6, 12), sex: null);
      await open(tester);
      expectRow('Birthday', ['Jun 12, 1985']);
      // No answer can mean no access: what was read before stays.
      expectRow('Sex', ['Female', 'Apple Health']);
    });

    testWidgets('follows the last weight, but not an entered one', (
      tester,
    ) async {
      await open(tester);
      await tap(tester, fillSwitch);
      health.allSamples[HealthKind.weight]!.add(
        sample(DateTime(2030, 5, 19, 7), 71.5),
      );
      await open(tester);
      expectRow('Weight', ['71.5 kg', 'Apple Health, May 19']);

      // Done without a change is none.
      await tapText(tester, 'Weight');
      await tapText(tester, 'Done');
      expect((await stored()).entered, isEmpty);

      await tapText(tester, 'Weight');
      await tap(tester, find.byTooltip('More'));
      await tapText(tester, 'Done');
      expectRow('Weight', ['71.6 kg', 'For calories and power']);

      // Taking the offered one follows it again.
      await tapText(tester, 'Weight');
      await tapText(tester, 'Use 71.5 kg from Apple Health');
      expectRow('Weight', ['71.5 kg', 'Apple Health, May 19']);
      expect((await stored()).entered, isEmpty);
    });

    testWidgets('does not fill again what was removed', (tester) async {
      await open(tester);
      await tap(tester, fillSwitch);
      await tapText(tester, 'Weight');
      await tapText(tester, 'Remove');
      expectRow('Weight', ['Enter']);
      await open(tester);
      expectRow('Weight', ['Enter']);
      // Until it is turned on anew.
      await tap(tester, fillSwitch);
      await tap(tester, fillSwitch);
      expectRow('Weight', ['72.1 kg']);
    });

    testWidgets('removing where there is nothing keeps it open for later', (
      tester,
    ) async {
      health.allSamples = {};
      await open(tester);
      await tap(tester, fillSwitch);
      await tapText(tester, 'Weight');
      await tapText(tester, 'Remove');
      expect((await stored()).entered, isEmpty);
    });

    testWidgets('offers the average resting heart rate of 7 days', (
      tester,
    ) async {
      await open(tester);
      await tapText(tester, 'Resting heart rate');
      // 51.5, without the one from eight days ago.
      await tapText(tester, 'Use 52 bpm from Apple Health');
      expectRow('Resting heart rate', [
        '52 bpm',
        'For zones and training effect',
      ]);
      expect((await stored()).entered, {Detail.restingHeartRate: 52});
      // What it has already is not offered.
      await tapText(tester, 'Resting heart rate');
      expect(find.textContaining('Use '), findsNothing);
    });

    testWidgets('stores an offered weight while it does not fill', (
      tester,
    ) async {
      await open(tester);
      await tapText(tester, 'Weight');
      await tapText(tester, 'Use 72.1 kg from Apple Health');
      expectRow('Weight', ['72.1 kg', 'For calories and power']);
      expect((await stored()).entered, {Detail.weight: 72.1});
    });

    testWidgets('says so if it could not be read', (tester) async {
      await open(tester);
      health.characteristicsError = const HealthAccessDenied();
      await tap(tester, fillSwitch);
      expect(find.text('Apple Health could not be read'), findsOneWidget);
      // The weight was read before.
      expectRow('Weight', ['72.1 kg']);
      // The start works all the same.
      await open(tester);
      expect(tester.takeException(), isNull);
      expectRow('Weight', ['72.1 kg']);
    });

    testWidgets('stores nothing that arrives after it was turned off', (
      tester,
    ) async {
      await open(tester);
      health.characteristicsGate = Completer();
      await tap(tester, fillSwitch);
      await tap(tester, fillSwitch);
      health.characteristicsGate!.complete();
      await tester.pumpAndSettle();
      expectRow('Birthday', ['Enter']);
      expect((await stored()).isEmpty, isTrue);
      expect((await stored()).health, isEmpty);
    });
  });

  group('the heart rate zones', () {
    testWidgets('say what is missing and lead back to enter it', (
      tester,
    ) async {
      await open(tester);
      await tapText(tester, 'Heart rate zones');
      expect(find.text('Maximum heart rate missing'), findsOneWidget);
      expect(
        find.textContaining('Without it this method cannot'),
        findsOneWidget,
      );
      expect(
        find.text('You can set your own limits without any details.'),
        findsOneWidget,
      );
      await tapText(tester, 'Karvonen');
      expect(
        find.text('Maximum and resting heart rate missing'),
        findsOneWidget,
      );
      expect(find.textContaining('Without them this'), findsOneWidget);

      await tapText(tester, 'Enter in the settings');
      expect(find.byType(ZonesScreen), findsNothing);
      await tapText(tester, 'Maximum heart rate');
      await tester.enterText(field, '185');
      await tapText(tester, 'Done');
      expectRow('Heart rate zones', ['Not set yet']);
      await tapText(tester, 'Heart rate zones');
      expect(find.text('Resting heart rate missing'), findsOneWidget);
    });

    testWidgets('follow the method and the heart rates', (tester) async {
      await tester.runAsync(
        () =>
            store({Detail.maximumHeartRate: 185, Detail.restingHeartRate: 50}),
      );
      await open(tester);
      expectRow('Heart rate zones', ['Percent of maximum heart rate']);
      await tapText(tester, 'Heart rate zones');
      Finder range(String range) => find.textContaining('$range bpm');
      for (final shown in ['92–111', '112–129', '130–148', '167–185']) {
        expect(range(shown), findsOneWidget, reason: shown);
      }
      expect(
        find.textContaining('Calculated from maximum heart rate 185.'),
        findsOneWidget,
      );
      await tapText(tester, 'Karvonen');
      for (final shown in ['117–131', '132–144', '145–158', '172–185']) {
        expect(range(shown), findsOneWidget, reason: shown);
      }
      expect(
        find.textContaining('heart rate 185 and resting heart rate 50.'),
        findsOneWidget,
      );
      expect((await stored()).method, ZoneMethod.karvonen);
    });

    testWidgets('begin own limits with a suggestion, which stays', (
      tester,
    ) async {
      await tester.runAsync(
        () => store({Detail.birthday: DateTime(1974, 1, 1)}),
      );
      await open(tester);
      await tapText(tester, 'Heart rate zones');
      await tapText(tester, 'Own limits');
      // 220 minus 56.
      expect((await stored()).customBounds, [98, 114, 131, 147, 164]);
      expect(find.textContaining('82–98 bpm'), findsOneWidget);
      await tap(tester, find.byTooltip('Zone 1: raise the upper limit'));
      await tap(tester, find.byTooltip('Zone 5: lower the upper limit'));
      expect((await stored()).customBounds, [99, 114, 131, 147, 163]);
      expect(find.textContaining('81–99 bpm'), findsOneWidget);
      expect(find.textContaining('100–114 bpm'), findsOneWidget);

      await tapText(tester, 'Karvonen');
      expect(find.byTooltip('Zone 1: raise the upper limit'), findsNothing);
      await tapText(tester, 'Own limits');
      expect((await stored()).customBounds, [99, 114, 131, 147, 163]);

      // Neither do they follow the details, and all of them can go.
      await tap(tester, find.byTooltip('Back'));
      await tapText(tester, 'Birthday');
      await tapText(tester, 'Remove');
      expectRow('Heart rate zones', ['Own limits']);
      await open(tester);
      expectRow('Heart rate zones', ['Own limits']);
    });

    testWidgets('do not let a limit pass its neighbours', (tester) async {
      await tester.runAsync(
        () => store(
          const {},
          method: ZoneMethod.custom,
          bounds: [40, 41, 120, 239, 240],
        ),
      );
      await open(tester);
      await tapText(tester, 'Heart rate zones');
      // Zone 1 begins at half of zone 5, which is above its end here.
      expect(find.textContaining('up to 40 bpm'), findsOneWidget);
      bool can(String tooltip) =>
          tester
              .widget<IconButton>(
                find.ancestor(
                  of: find.byTooltip(tooltip),
                  matching: find.byType(IconButton),
                ),
              )
              .onPressed !=
          null;
      expect(can('Zone 1: lower the upper limit'), isFalse);
      expect(can('Zone 1: raise the upper limit'), isFalse);
      expect(can('Zone 5: raise the upper limit'), isFalse);
      expect(can('Zone 3: raise the upper limit'), isTrue);
    });
  });

  group('deleting all details', () {
    Future<void> storeAll(
      WidgetTester tester, {
      Matching matching = const Matching(),
    }) => tester.runAsync(
      () => store(
        matching: matching,
        {Detail.maximumHeartRate: 185, Detail.weight: null},
        fills: true,
        method: ZoneMethod.custom,
        bounds: [50, 60, 70, 80, 90],
      ),
    );

    testWidgets('asks first', (tester) async {
      await storeAll(tester);
      await open(tester);
      await tapText(tester, 'Delete all details');
      expect(find.text('Delete all details?'), findsOneWidget);
      expect(find.textContaining('the Mac'), findsNothing);
      await tapText(tester, 'Cancel');
      expectRow('Maximum heart rate', ['185 bpm']);
      expect((await stored()).isEmpty, isFalse);

      await tapText(tester, 'Delete all details');
      await tapText(tester, 'Delete');
      expectRow('Maximum heart rate', ['Enter']);
      expectRow('Heart rate zones', ['Not set yet']);
      expect(tester.widget<AppSwitch>(fillSwitch).value, isFalse);
      final left = await stored();
      expect(left.isEmpty, isTrue);
      expect(left.entered, isEmpty);
      expect(left.method, ZoneMethod.percentMax);
    });

    for (final (name, matching, english, german) in [
      (
        'left alone',
        const Matching(),
        'Nothing changes on the Mac.',
        'Am Mac ändert sich nichts.',
      ),
      (
        'what they come back from',
        const Matching(isOn: true),
        'Details on the Mac stay there and come to this iPhone with the next sync.',
        'Angaben am Mac bleiben dort und kommen mit dem nächsten Abgleich auf dieses iPhone.',
      ),
      (
        'where they are deleted, too',
        Matching(isOn: true, agreed: const {}, at: now),
        'With the next sync they are deleted on the Mac, too.',
        'Mit dem nächsten Abgleich verschwinden sie auch am Mac.',
      ),
    ]) {
      for (final (language, text) in [('en', english), ('de', german)]) {
        testWidgets('says that the paired Mac is $name ($language)', (
          tester,
        ) async {
          mac
            ..pair()
            ..isReachable = false;
          await storeAll(tester, matching: matching);
          await open(tester, language: language);
          await tapText(
            tester,
            language == 'en' ? 'Delete all details' : 'Alle Angaben löschen',
          );
          expect(find.textContaining(text), findsOneWidget);
        });
      }
    }

    testWidgets('deletes them on the Mac with the next sync', (tester) async {
      mac
        ..pair()
        ..setDetail(Matched.sex, Sex.female);
      await tester.runAsync(
        () =>
            store({Detail.weight: 70.0}, matching: const Matching(isOn: true)),
      );
      await open(tester);
      expect(mac.details, {Matched.sex: Sex.female, Matched.weight: 70.0});
      await tapText(tester, 'Delete all details');
      expect(find.textContaining('deleted on the Mac, too'), findsOneWidget);
      await tapText(tester, 'Delete');
      await open(tester);
      expect(mac.details, isEmpty);
      expectRow('Weight', ['Enter']);
    });
  });

  group('the Mac', () {
    testWidgets('can be paired from here', (tester) async {
      await open(tester);
      expectText('No Mac paired');
      expectText('Your details stay on this iPhone.');
      await tester.ensureVisible(find.text('Pair'));
      await tester.tap(find.text('Pair'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      final digits = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(PairingScreen),
              matching: find.byType(Text),
            ),
          )
          .where((text) => text.style?.fontSize == 30);
      // Its first exchange waits for Apple Health; the settings do not.
      health.gate = Completer();
      mac.enter([for (final digit in digits) digit.data].join());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Do not send'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('No Mac paired'), findsNothing);
      expectText('Match with your Mac');
      health.gate!.complete();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
    });
  });

  testWidgets('rows and switches say everything to VoiceOver', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.runAsync(() => store({Detail.weight: 72.1}));
    await open(tester);
    expect(
      tester.getSemantics(
        find.bySemanticsLabel('Weight\nFor calories and power\n72.1 kg'),
      ),
      isSemantics(isButton: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(
        find.bySemanticsLabel(
          'Fill in from Apple Health\nOnly fills what you do not enter yourself',
        ),
      ),
      isSemantics(isToggled: false, isEnabled: true, hasTapAction: true),
    );
    semantics.dispose();
  });

  testWidgets('fits with large text in German', (tester) async {
    await tester.runAsync(
      () => store(
        {Detail.birthday: DateTime(1984, 6, 12), Detail.maximumHeartRate: 185},
        method: ZoneMethod.custom,
        bounds: [111, 129, 148, 166, 185],
      ),
    );
    await open(tester, language: 'de', textScale: 2);
    for (final name in ['Geburtstag', 'Geschlecht', 'Maximalpuls']) {
      await tapText(tester, name);
      expect(tester.takeException(), isNull, reason: name);
      await tap(tester, find.byTooltip('Schließen, ohne zu ändern'));
    }
    await tapText(tester, 'Herzfrequenzzonen');
    expect(tester.takeException(), isNull);
    await tapText(tester, 'Karvonen');
    expect(find.text('Ruhepuls fehlt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void expectText(String text) => expect(find.text(text), findsOneWidget);
