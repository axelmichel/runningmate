import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/connections_cards.dart';
import 'package:runningmate_companion/screens/daily_values_view.dart';
import 'package:runningmate_companion/screens/goals_screen.dart';
import 'package:runningmate_companion/screens/more_view.dart';
import 'package:runningmate_companion/screens/settings_screen.dart';
import 'package:runningmate_companion/texts.dart';
import 'package:runningmate_companion/widgets/app_tab_bar.dart';
import 'package:runningmate_companion/widgets/line_icon.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

/// The bar with its four tabs and what "More" leads to, in the whole app.
void main() {
  late FakeHealth health;
  late FakeMac mac;
  // A Thursday; its week is May 20 to 26.
  final now = DateTime(2030, 5, 23, 15);

  setUp(() {
    health = FakeHealth()
      ..allWorkouts = [
        for (var day = 1; day <= 22; day++)
          workout('$day', DateTime(2030, 5, day, 8)),
      ]
      ..stepsFrom = {
        for (var back = 0; back < 40; back++)
          DateTime(2030, 5, 23 - back): 4000,
      };
    mac = FakeMac(now: () => now)..pair();
    testStore = memoryStore(now: () => now);
  });

  Future<void> open(
    WidgetTester tester, {
    String language = 'en',
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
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
    // Also until the Mac is given up on.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder tab(String name) =>
      find.descendant(of: find.byType(AppTabBar), matching: find.text(name));

  int selected(WidgetTester tester) =>
      tester.widget<AppTabBar>(find.byType(AppTabBar)).selected;

  Finder inMore(String text) =>
      find.descendant(of: find.byType(MoreView), matching: find.text(text));

  /// Of the list of the tab that is shown.
  ScrollPosition position(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  const names = ['Activities', 'Daily values', 'Connections', 'More'];

  testWidgets('the bar has four entries in their order', (tester) async {
    await open(tester);
    final bar = tester.widget<AppTabBar>(find.byType(AppTabBar));
    expect(
      [for (final (icon, name) in bar.tabs) (icon, name)],
      [
        (LineIcons.activity, names[0]),
        (LineIcons.heartPulse, names[1]),
        (LineIcons.link, names[2]),
        (LineIcons.more, names[3]),
      ],
    );
  });

  testWidgets('a tab is only built once it is opened, and then stays', (
    tester,
  ) async {
    await open(tester);
    for (final type in [DailyValuesView, ConnectionsCards, MoreView]) {
      expect(find.byType(type, skipOffstage: false), findsNothing);
    }
    await tap(tester, tab('Connections'));
    final cards = tester.state(find.byType(ConnectionsCards));
    await tap(tester, tab('More'));
    expect(find.byType(ConnectionsCards), findsNothing);
    expect(
      tester.state(find.byType(ConnectionsCards, skipOffstage: false)),
      same(cards),
    );
    // Nothing moves where nobody sees it.
    expect(
      TickerMode.valuesOf(
        tester.element(find.byType(ConnectionsCards, skipOffstage: false)),
      ).enabled,
      isFalse,
    );
    await tap(tester, tab('Connections'));
    expect(
      TickerMode.valuesOf(tester.element(find.byType(ConnectionsCards)))
          .enabled,
      isTrue,
    );
  });

  testWidgets('each tab keeps its position', (tester) async {
    // Small enough for each of them to scroll.
    await open(tester, size: const Size(390, 280));
    final left = <String, double>{};
    for (final (index, name) in names.indexed) {
      await tap(tester, tab(name));
      expect(position(tester).pixels, 0, reason: name);
      position(tester).jumpTo(
        position(tester).maxScrollExtent * (index + 1) / (names.length + 1),
      );
      await tester.pumpAndSettle();
      left[name] = position(tester).pixels;
      expect(left[name], greaterThan(0), reason: name);
    }
    for (final name in [...names, ...names.reversed]) {
      await tap(tester, tab(name));
      expect(position(tester).pixels, left[name], reason: name);
    }
  });

  testWidgets('a tap on the status bar reaches the shown tab only', (
    tester,
  ) async {
    await open(tester);
    for (final name in [...names, names.first]) {
      await tap(tester, tab(name));
      final scrolling = PrimaryScrollController.of(
        tester.element(find.byType(AppTabBar)),
      );
      expect(scrolling.positions, [position(tester)], reason: name);
    }
  });

  testWidgets('pulling down under "More" exchanges with the Mac', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, tab('More'));
    final requests = <String>[];
    mac.onRequest = (request) async => requests.add(request);
    await tester.fling(find.byType(MoreView), const Offset(0, 500), 1000);
    await tester.pumpAndSettle();
    expect(requests, contains('GET goals'));
  });

  group('"More"', () {
    testWidgets('shows only what has a screen, each with how it stands', (
      tester,
    ) async {
      await open(tester);
      await tap(tester, tab('More'));
      final shown = [
        for (final text in tester.widgetList<Text>(
          find.descendant(
            of: find.byType(MoreView),
            matching: find.byType(Text),
          ),
        ))
          text.data,
      ];
      expect(shown, [
        'More',
        'Goals',
        'No goals yet',
        'Training',
        'No training plan yet',
        'Routes',
        'No segments yet',
        'Settings',
        'Details and zones',
      ]);
    });

    testWidgets('says so without a Mac, whatever is stored', (tester) async {
      mac
        ..goals = [goalOnMac()]
        ..stored = null;
      await open(tester);
      await tap(tester, tab('More'));
      expect(inMore('No goals yet'), findsOneWidget);
    });

    testWidgets('counts the goals and those reached right now', (tester) async {
      mac
        ..goals = [
          goalOnMac(target: 1),
          goalOnMac(target: 2, period: 'month'),
          goalOnMac(target: 99),
        ]
        ..counted = [
          countedOnMac(DateTime(2030, 5, 20, 8)),
          countedOnMac(DateTime(2030, 5, 21, 8)),
        ];
      await open(tester);
      await tap(tester, tab('More'));
      expect(inMore('3 goals, 2 of them reached right now'), findsOneWidget);
      // With what the next exchange brings.
      mac.goals = [goalOnMac(target: 99)];
      await tester.fling(find.byType(MoreView), const Offset(0, 500), 1000);
      await tester.pumpAndSettle();
      expect(inMore('1 goal, not reached right now'), findsOneWidget);
    });

    testWidgets('leads to the goals and back', (tester) async {
      await open(tester);
      await tap(tester, tab('More'));
      await tap(tester, inMore('Goals'));
      expect(find.byType(GoalsScreen), findsOneWidget);
      await tap(tester, find.byTooltip('Back'));
      expect(find.byType(GoalsScreen), findsNothing);
      expect(selected(tester), 3);
      expect(find.byType(MoreView), findsOneWidget);
    });

    testWidgets('leads to the settings and back', (tester) async {
      await open(tester);
      await tap(tester, tab('More'));
      await tap(tester, inMore('Settings'));
      expect(find.byType(SettingsScreen), findsOneWidget);
      await tap(tester, find.byTooltip('Back'));
      expect(find.byType(SettingsScreen), findsNothing);
      expect(selected(tester), 3);
    });

    testWidgets('is the only way to the settings from a tab', (tester) async {
      await open(tester);
      await tap(tester, tab('Connections'));
      expect(
        find.byWidgetPredicate(
          (widget) => widget is LineIcon && widget.icon == LineIcons.settings,
        ),
        findsNothing,
      );
    });
  });

  test('the question of the map names the way to the settings', () {
    for (final (language, way) in [
      ('en', 'More > Settings.'),
      ('fr', 'Plus > Réglages.'),
      ('de', 'Mehr > Einstellungen ändern.'),
    ]) {
      expect(Texts(Locale(language)).loadMapQuestion, endsWith(way));
    }
  });

  test('how the goals stand, in one line', () {
    const cases = [(0, 0), (1, 0), (1, 1), (5, 0), (5, 1), (5, 3), (5, 5)];
    for (final (language, lines) in [
      (
        'en',
        [
          'No goals yet',
          '1 goal, not reached right now',
          '1 goal, reached right now',
          '5 goals, none reached right now',
          '5 goals, 1 of them reached right now',
          '5 goals, 3 of them reached right now',
          '5 goals, 5 of them reached right now',
        ],
      ),
      (
        'fr',
        [
          'Pas encore d’objectifs',
          '1 objectif, pas atteint en ce moment',
          '1 objectif, atteint en ce moment',
          '5 objectifs, aucun atteint en ce moment',
          '5 objectifs, 1 atteint en ce moment',
          '5 objectifs, 3 atteints en ce moment',
          '5 objectifs, 5 atteints en ce moment',
        ],
      ),
      (
        'de',
        [
          'Noch keine Ziele',
          '1 Ziel, gerade nicht erreicht',
          '1 Ziel, gerade erreicht',
          '5 Ziele, keines gerade erreicht',
          '5 Ziele, 1 davon gerade erreicht',
          '5 Ziele, 3 davon gerade erreicht',
          '5 Ziele, 5 davon gerade erreicht',
        ],
      ),
    ]) {
      final texts = Texts(Locale(language));
      expect([
        for (final (count, reached) in cases)
          texts.goalsState(count, reached: reached),
      ], lines);
    }
  });
}
