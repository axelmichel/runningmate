import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/daily.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/value_explanations.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/explanation_screen.dart';
import 'package:runningmate_companion/screens/month_values.dart';
import 'package:runningmate_companion/texts.dart';
import 'package:runningmate_companion/widgets/day_fill.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';

/// "What the value means", opened from the month, in the whole app.
void main() {
  late FakeHealth health;
  late DateTime now;
  setUp(() {
    testStore = memoryStore();
    health = FakeHealth();
    now = DateTime(2030, 5, 23, 15);
  });

  DateTime may(int day, [int hour = 0]) => DateTime(2030, 5, day, hour);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openMonth(
    WidgetTester tester, {
    String language = 'en',
    Size size = const Size(390, 2400),
    double textScale = 1,
  }) async {
    await tester.runAsync(loadGeist);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(const SizedBox());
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
    final texts = Texts(Locale(language));
    await tap(tester, find.text(texts.dailyValues));
    await tap(tester, find.text(texts.monthPeriod));
  }

  /// Chooses a value in the row of chips, which scrolls sideways.
  Future<void> choose(
    WidgetTester tester,
    HealthKind kind, {
    String language = 'en',
  }) => tap(
    tester,
    find.widgetWithText(InkWell, Texts(Locale(language)).kindName(kind)),
  );

  Future<void> explain(WidgetTester tester, {String language = 'en'}) async {
    await tap(tester, find.text(Texts(Locale(language)).whatItMeans));
  }

  final screen = find.byType(ExplanationScreen);

  /// All texts of the screen, from the top.
  List<String> shown(WidgetTester tester) => [
    for (final text in tester.widgetList<RichText>(
      find.descendant(of: screen, matching: find.byType(RichText)),
    ))
      text.text.toPlainText(),
  ];

  final file = jsonDecode(
    File('assets/value_explanations.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  Map<String, dynamic> in_(String language) =>
      file[language] as Map<String, dynamic>;
  Map<String, dynamic> about(String language, HealthKind kind) =>
      (in_(language)['values'] as Map<String, dynamic>)[kind.name]
          as Map<String, dynamic>;

  /// How high the filled part of the box with [key] is; null if it is empty.
  double? filled(WidgetTester tester, Key key) {
    final parts = find.descendant(
      of: find.byKey(key),
      matching: find.byType(Container),
    );
    // The box itself comes first.
    return parts.evaluate().length < 2
        ? null
        : tester.getSize(parts.last).height;
  }

  for (final language in ['en', 'fr', 'de']) {
    for (final kind in monthKinds) {
      testWidgets('opens with ${kind.name} from the month, in $language', (
        tester,
      ) async {
        await openMonth(tester, language: language);
        await choose(tester, kind, language: language);
        await explain(tester, language: language);

        final texts = Texts(Locale(language));
        final common = in_(language);
        final own = about(language, kind);
        expect(shown(tester), containsAll([texts.valuesExplained]));
        expect(
          shown(tester),
          containsAllInOrder([
            texts.kindName(kind),
            own['summary'],
            common['meaningTitle'],
            own['meaning'],
            common['calendarTitle'],
            own['calendar'],
            common['low'],
            common['medium'],
            common['monthHigh'],
            common['noValue'],
            common['numbersTitle'],
            texts.highest,
            common['highest'],
            texts.lowest,
            common['lowest'],
            texts.changeLabel,
            common['change'],
            common['sourceTitle'],
            own['source'],
            own['note'],
            common['disclaimer'],
          ]),
        );
      });
    }
  }

  testWidgets('switches to another value, and back leads to the month', (
    tester,
  ) async {
    await openMonth(tester);
    await explain(tester);
    for (final kind in monthKinds.reversed) {
      await tap(
        tester,
        find.descendant(
          of: screen,
          matching: find.widgetWithText(
            InkWell,
            Texts(const Locale('en')).kindName(kind),
          ),
        ),
      );
      expect(find.text(about('en', kind)['summary'] as String), findsOneWidget);
    }
    await tap(tester, find.byTooltip('Back'));
    expect(screen, findsNothing);
    expect(find.byType(MonthValues), findsOneWidget);
  });

  testWidgets('follows the language of the iPhone while open', (tester) async {
    await openMonth(tester);
    await explain(tester);
    tester.platformDispatcher.localesTestValue = [const Locale('de')];
    await tester.pumpAndSettle();
    expect(
      find.text(about('de', HealthKind.steps)['summary'] as String),
      findsOneWidget,
    );
  });

  testWidgets('says nothing of the values of the user', (tester) async {
    await openMonth(tester);
    await explain(tester);
    final without = shown(tester);
    health = FakeHealth()..stepsFrom = {may(1, 9): 12345, may(2, 9): 678};
    testStore = memoryStore();
    await openMonth(tester);
    await explain(tester);
    expect(shown(tester), without);
  });

  group('the calendar is filled as it is explained', () {
    testWidgets('steps from zero', (tester) async {
      health.stepsFrom = {may(1, 9): 10000, may(2, 9): 5000, may(3, 9): 100};
      await openMonth(tester);
      Key cell(int day) => ValueKey(('value', may(day)));
      expect(filled(tester, cell(1)), DayFill.size.height);
      expect(filled(tester, cell(2)), DayFill.size.height / 2);
      // Very few are still seen.
      expect(filled(tester, cell(3)), 1);
      expect(filled(tester, cell(4)), isNull);
    });

    testWidgets('others from below the lowest', (tester) async {
      health.allSamples[HealthKind.restingHeartRate] = [
        sample(may(1, 7), 50),
        sample(may(2, 7), 60),
      ];
      await openMonth(tester);
      await choose(tester, HealthKind.restingHeartRate);
      expect(
        filled(tester, ValueKey(('value', may(1)))),
        closeTo(DayFill.size.height * 0.35 / 1.35, 1e-6),
      );
      expect(filled(tester, ValueKey(('value', may(2)))), DayFill.size.height);
    });

    for (final kind in monthKinds) {
      testWidgets('in the examples of ${kind.name}', (tester) async {
        await openMonth(tester);
        await choose(tester, kind);
        await explain(tester);
        double? of(String key) =>
            filled(tester, ValueKey(('example', in_('en')[key] as String)));
        expect(
          of('low'),
          closeTo(DayFill.size.height * fillOf(kind, 0.2, 0.2, 1), 1e-6),
        );
        expect(
          of('medium'),
          closeTo(DayFill.size.height * fillOf(kind, 0.55, 0.2, 1), 1e-6),
        );
        expect(of('monthHigh'), DayFill.size.height);
        expect(of('noValue'), isNull);
      });
    }

    test('and the text says where the column begins', () {
      for (final (language, zero, below) in [
        ('en', 'begins at zero', 'just below your'),
        ('fr', 'commence à zéro', 'juste en dessous'),
        ('de', 'beginnt bei null', 'knapp unter deinem'),
      ]) {
        for (final kind in monthKinds) {
          expect(
            about(language, kind)['calendar'],
            contains(kind == HealthKind.steps ? zero : below),
            reason: '$language ${kind.name}',
          );
        }
      }
    });
  });

  group('the texts', () {
    test('are there in all three languages', () {
      Set<String> keys(Map<String, dynamic> map, [String at = '']) => {
        for (final MapEntry(:key, :value) in map.entries)
          if (value is Map<String, dynamic>)
            ...keys(value, '$at$key.')
          else if ((value as String).trim().isNotEmpty)
            '$at$key',
      };
      expect(keys(in_('fr')), keys(in_('en')));
      expect(keys(in_('de')), keys(in_('en')));
      expect((in_('en')['values'] as Map).keys, [
        for (final kind in monthKinds) kind.name,
      ]);
    });

    test('have the protected spaces of French', () {
      expect(jsonEncode(in_('fr')), isNot(matches(RegExp(' [:;?!%»]|« '))));
    });

    test('give usual ranges only for sleep and resting heart rate', () {
      for (final language in ['en', 'fr', 'de']) {
        for (final kind in monthKinds) {
          expect(
            RegExp(r'\d').hasMatch(
              (about(language, kind).values.join(' ')).replaceAll('VO2max', ''),
            ),
            kind == HealthKind.sleep || kind == HealthKind.restingHeartRate,
            reason: '$language ${kind.name}',
          );
        }
        // And whom they are for.
        expect(about(language, HealthKind.sleep)['meaning'], contains('18'));
        expect(about(language, HealthKind.sleep)['meaning'], contains('60'));
      }
    });

    test('say that the VO2max on the desktop can differ', () {
      expect(about('en', HealthKind.vo2max)['note'], contains('“Fitness”'));
      expect(about('fr', HealthKind.vo2max)['note'], contains('Condition'));
      expect(about('de', HealthKind.vo2max)['note'], contains('„Fitness“'));
    });

    test('are bundled with the app', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final texts = await ValueExplanations.load('de');
      expect(texts.of(HealthKind.hrv).source, contains('Schnitt des Tages'));
    });
  });

  for (final language in ['en', 'fr', 'de']) {
    testWidgets('fits the narrowest iPhone with large text, in $language', (
      tester,
    ) async {
      await openMonth(
        tester,
        language: language,
        size: const Size(320, 568),
        textScale: 3,
      );
      await tester.scrollUntilVisible(
        find.text(Texts(Locale(language)).whatItMeans),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await explain(tester, language: language);
      for (final kind in monthKinds) {
        final chip = find.descendant(
          of: screen,
          matching: find.widgetWithText(
            InkWell,
            Texts(Locale(language)).kindName(kind),
          ),
        );
        await tap(tester, chip);
        // Below the name of the number, not squeezed beside it.
        final explained = find.text(in_(language)['change'] as String);
        await tester.scrollUntilVisible(
          explained,
          200,
          scrollable: find
              .descendant(of: screen, matching: find.byType(Scrollable))
              .last,
        );
        final label = find.text(Texts(Locale(language)).changeLabel);
        expect(
          tester.getTopLeft(explained).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(label).dy),
        );
        final list = tester
            .stateList<ScrollableState>(
              find.descendant(of: screen, matching: find.byType(Scrollable)),
            )
            .first
            .position;
        while (list.pixels < list.maxScrollExtent) {
          list.jumpTo(list.pixels + 300);
          await tester.pump();
          expect(tester.takeException(), isNull, reason: kind.name);
        }
        list.jumpTo(0);
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('the change waits for the whole month before', (tester) async {
    now = may(5, 15);
    // Of April only the days from the 22nd on are read at first.
    health
      ..stepsFrom = {
        may(1, 9): 8000,
        DateTime(2030, 4, 2, 9): 2000,
        DateTime(2030, 4, 30, 9): 6000,
      }
      ..daysGate = Completer();
    await openMonth(tester);
    expect(find.text('8,000'), findsWidgets);
    expect(find.text('+2,000'), findsNothing);
    expect(find.text('+4,000'), findsNothing);
    health.daysGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('+4,000'), findsOneWidget);
  });
}
