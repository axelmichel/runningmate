import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/goal_cards.dart';
import 'package:runningmate_companion/screens/goals_screen.dart';
import 'package:runningmate_companion/screens/month_values.dart';
import 'package:runningmate_companion/screens/week_values.dart';
import 'package:runningmate_companion/theme/colors.dart';
import 'package:runningmate_companion/widgets/line_icon.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

/// The goals of the Mac below the daily values and on their own screen, in the whole app.
void main() {
  late FakeHealth health;
  late FakeMac mac;
  late DateTime now;

  setUp(() {
    // A Thursday; its week is May 20 to 26.
    now = DateTime(2030, 5, 23, 15);
    health = FakeHealth()
      ..stepsFrom = {
        for (var back = 0; back < 40; back++)
          DateTime(2030, 5, 23 - back): 4000,
      };
    mac = FakeMac(now: () => now)..pair();
  });

  DateTime may(int day) => DateTime(2030, 5, day, 8);

  /// Runs on these days of May, in their order.
  void ran(List<int> days) =>
      mac.counted = [for (final day in days) countedOnMac(may(day))];

  Future<void> open(
    WidgetTester tester, {
    String view = 'Week',
    String language = 'en',
    Size size = const Size(390, 1600),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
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
    // Also until the Mac is given up on.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text(language == 'de' ? 'Tageswerte' : 'Daily values'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(view));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// All texts in [of], from the top.
  List<String> texts(WidgetTester tester, Finder of) => [
    for (final text in tester.widgetList<RichText>(
      find.descendant(of: of, matching: find.byType(RichText)),
    ))
      text.text.toPlainText(),
  ];

  final section = find.byType(PeriodGoals);
  final star = find.byWidgetPredicate(
    (widget) => widget is LineIcon && widget.icon == LineIcons.star,
  );

  /// Texts of the section below its heading.
  List<String> inSection(WidgetTester tester) =>
      texts(tester, section).skip(2).toList();

  /// The goals on their screen, one after the other.
  Future<List<List<String>>> all(
    WidgetTester tester, {
    String language = 'en',
  }) async {
    final german = language == 'de';
    await open(
      tester,
      language: language,
      view: german ? 'Woche' : 'Week',
      size: const Size(390, 5000),
    );
    await tap(tester, find.text(german ? 'Alle zeigen' : 'Show all'));
    return [
      for (final card in find.byType(GoalCard).evaluate())
        texts(tester, find.byWidget(card.widget)),
    ];
  }

  group('the section', () {
    testWidgets('is left out without a Mac', (tester) async {
      mac
        ..goals = [goalOnMac(), goalOnMac(period: 'month')]
        ..stored = null;
      await open(tester);
      expect(find.byType(WeekSteps), findsOneWidget);
      expect(find.text('Goals'), findsNothing);
      await tap(tester, find.text('Month'));
      expect(find.byType(MonthValues), findsOneWidget);
      expect(find.text('Goals'), findsNothing);
    });

    testWidgets('is left out if the Mac has none', (tester) async {
      await open(tester);
      expect(find.byType(WeekSteps), findsOneWidget);
      expect(find.text('Goals'), findsNothing);
      await tap(tester, find.text('Month'));
      expect(find.text('Goals'), findsNothing);
    });

    testWidgets('has the weekly goals below the week and the monthly ones '
        'below the month', (tester) async {
      mac.goals = [
        goalOnMac(name: 'Three runs'),
        goalOnMac(name: 'Far', period: 'month', metric: 'distance', target: 50),
        goalOnMac(name: 'Seven days', period: 'days', days: 7),
        goalOnMac(name: 'All year', period: 'year'),
        goalOnMac(name: 'Once', period: 'open', repeats: false),
        goalOnMac(name: 'Five', sport: 'All', target: 5),
      ];
      ran([1, 20, 21]);
      await open(tester);
      expect(inSection(tester), [
        'Three runs',
        '2 / 3 runs',
        '4 days left',
        'Five',
        '2 / 5 activities',
        '4 days left',
      ]);
      expect(
        tester.getTopLeft(section).dy,
        greaterThan(tester.getBottomLeft(find.byType(WeekSteps)).dy),
      );
      await tap(tester, find.text('Month'));
      expect(inSection(tester), ['Far', '15 km / 50 km', '9 days left']);
      // The day has none, as designed.
      await tap(tester, find.text('Day'));
      expect(section, findsNothing);
    });

    testWidgets('says if none belongs to the period, and leads to the others', (
      tester,
    ) async {
      mac.goals = [goalOnMac(name: 'All year', period: 'year')];
      await open(tester);
      expect(inSection(tester), ['No weekly goal in this week']);
      await tap(tester, find.text('Month'));
      expect(inSection(tester), ['No monthly goal in this month']);
      await tap(tester, find.text('Show all'));
      expect(find.text('All year'), findsOneWidget);
    });

    testWidgets('shows an earlier week as it ended', (tester) async {
      mac.goals = [
        goalOnMac(name: 'Three runs', start: '2030-05-06'),
        goalOnMac(name: 'Since then', target: 1, start: '2030-05-20'),
        goalOnMac(name: 'Once', repeats: false, start: '2030-05-13'),
      ];
      ran([6, 7, 8, 14, 20]);
      await open(tester);
      expect(inSection(tester), [
        'Three runs',
        '1 / 3 runs',
        '4 days left',
        'Since then',
        '1 / 1 run',
        'reached',
      ]);
      expect(star, findsOneWidget);
      await tap(tester, find.byTooltip('Previous week'));
      expect(star, findsNothing);
      expect(inSection(tester), [
        'Three runs',
        '1 / 3 runs',
        'missed',
        'Once',
        '1 / 3 runs',
        'missed',
      ]);
      await tap(tester, find.byTooltip('Previous week'));
      expect(inSection(tester), ['Three runs', '3 / 3 runs', 'reached']);
      await tap(tester, find.byTooltip('Previous week'));
      expect(inSection(tester), ['No weekly goal in this week']);
    });

    testWidgets('begins anew with the next week, also without the Mac', (
      tester,
    ) async {
      mac.goals = [goalOnMac(name: 'Three runs')];
      ran([20, 21]);
      await open(tester);
      now = DateTime(2030, 5, 27, 9);
      mac.isReachable = false;
      await open(tester);
      expect(inSection(tester), ['Three runs', '0 / 3 runs', '7 days left']);
    });

    testWidgets('fits with large text', (tester) async {
      mac.goals = [
        goalOnMac(
          name: 'A goal with a rather long name that takes several lines',
          metric: 'distance',
          target: 1234.56,
        ),
      ];
      await open(tester);
      tester.view.physicalSize = const Size(320, 3000);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await tester.pumpAndSettle();
      expect(section, findsOneWidget);
      await tap(tester, find.text('Show all'));
      expect(find.byType(GoalCard), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('all goals', () {
    testWidgets('show what repeats with its earlier periods', (tester) async {
      mac.goals = [goalOnMac(name: 'Three runs', start: '2030-04-29')];
      // The weeks of April 29, May 6 and 13 have 1, 3 and 4 runs.
      ran([1, 6, 7, 8, 13, 14, 15, 16, 20, 21]);
      expect(await all(tester), [
        [
          'Three runs',
          '2 / 3 runs',
          '4 days left',
          'Reached',
          '2 of 3',
          'In a row',
          '2 weeks',
        ],
      ]);
      expect(find.text('Taken from your Mac'), findsOneWidget);
      Finder bar(DateTime monday) => find.byKey(ValueKey(monday));
      final low = bar(DateTime(2030, 4, 29));
      final full = bar(DateTime(2030, 5, 6));
      expect(tester.getSize(low).height, closeTo(44 / 3, 0.01));
      expect(tester.getSize(full).height, 44);
      expect(tester.getSize(bar(DateTime(2030, 5, 13))).height, 44);
      expect(bar(DateTime(2030, 5, 20)), findsNothing);
      expect(tester.getTopLeft(low).dx, lessThan(tester.getTopLeft(full).dx));
      Color? colorOf(Finder bar) =>
          (tester.widget<Container>(bar).decoration! as BoxDecoration).color;
      expect(colorOf(full), AppColors.light.running);
      expect(colorOf(low)!.a, closeTo(0.35, 0.01));
      expect(
        find.bySemanticsLabel(
          'Earlier periods, the oldest first: 1, 3 reached, 4 reached',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FractionallySizedBox>(find.byKey(const ValueKey('share')))
            .widthFactor,
        closeTo(2 / 3, 0.001),
      );
      expect(find.bySemanticsLabel(RegExp('reached\$')), findsOneWidget);
    });

    testWidgets('have at most twelve bars, and a low one without anything', (
      tester,
    ) async {
      mac.goals = [goalOnMac(name: 'Three runs', start: '2029-01-01')];
      await all(tester);
      Finder bar(int weeksAgo) =>
          find.byKey(ValueKey(DateTime(2030, 5, 20 - weeksAgo * 7)));
      expect(tester.getSize(bar(12)).height, 4);
      expect(bar(13), findsNothing);
      // All 72 weeks count.
      expect(find.text('0 of 72'), findsOneWidget);
    });

    Map<String, Object?> longRun({num target = 15, bool repeats = false}) =>
        goalOnMac(
          metric: 'distance',
          target: target,
          perActivity: true,
          period: repeats ? 'week' : 'open',
          repeats: repeats,
        );

    /// A goal, the days of the runs, and its card below the name.
    final cases = <(Map<String, Object?>, List<int>, List<String>)>[
      // In one activity.
      (
        longRun(),
        [20],
        ['5 km / 15 km', 'best so far', 'Status', 'Not reached yet'] +
            ['Period', 'No end'],
      ),
      (
        longRun(),
        [],
        ['0 km / 15 km', '', 'Status', 'Not reached yet', 'Period', 'No end'],
      ),
      (
        longRun(repeats: true),
        [20],
        ['5 km / 15 km', 'best so far · 4 days left', 'Reached', '0 of 20'] +
            ['In a row', '0 weeks'],
      ),
      (
        longRun(target: 5),
        [20],
        ['5 km / 5 km', 'reached', 'Status', 'Reached', 'Period', 'No end'],
      ),
      // Not started, also if its week has begun, and over.
      (
        goalOnMac(start: '2030-05-25'),
        [20],
        ['1 / 3 runs', 'starts May 25', 'Reached', '0 of 0', 'In a row'] +
            ['0 weeks'],
      ),
      (
        goalOnMac(period: 'month', repeats: false, start: '2031-02-01'),
        [],
        ['0 / 3 runs', 'starts Feb 1, 2031', 'Status', 'Not started yet'] +
            ['Period', 'Feb 1, 2031 – Feb 28, 2031'],
      ),
      (
        goalOnMac(repeats: false, start: '2030-05-13'),
        [14],
        ['1 / 3 runs', 'missed', 'Status', 'Missed', 'Period'] +
            ['May 13 – May 19'],
      ),
      (
        goalOnMac(target: 1, start: '2030-05-13', end: '2030-05-19'),
        [14],
        ['1 / 1 run', 'ended', 'Reached', '1 of 1', 'In a row', '1 week'],
      ),
      // The periods.
      (
        goalOnMac(target: 1, period: 'month', start: '2030-05-01'),
        [14],
        ['1 / 1 run', 'reached', 'Reached', '1 of 1', 'In a row', '1 month'],
      ),
      (
        goalOnMac(target: 1, period: 'days', days: 2, start: '2030-05-20'),
        [20, 23],
        ['1 / 1 run', 'reached', 'Reached', '2 of 2', 'In a row', '2 periods'],
      ),
      (
        goalOnMac(target: 9, period: 'year', repeats: false),
        [20],
        ['1 / 9 runs', '223 days left', 'Status', 'Not reached yet'] +
            ['Period', '2030'],
      ),
      (
        goalOnMac(
          period: 'open',
          repeats: false,
          start: '2030-05-23',
          end: '2030-05-23',
        ),
        [23],
        ['1 / 3 runs', '1 day left', 'Status', 'Not reached yet'] +
            ['Period', 'May 23'],
      ),
      // The units.
      (
        goalOnMac(
          metric: 'duration',
          target: 5400,
          repeats: false,
          start: '2030-05-20',
        ),
        [20],
        ['1 h / 1 h 30 min', '4 days left', 'Status', 'Not reached yet'] +
            ['Period', 'May 20 – May 26'],
      ),
      (
        goalOnMac(metric: 'elevation', target: 1000, start: '2030-05-20'),
        [20, 21],
        ['100 m / 1,000 m', '4 days left', 'Reached', '0 of 0', 'In a row'] +
            ['0 weeks'],
      ),
    ];
    testWidgets('say how they stand', (tester) async {
      for (final (index, (goal, runs, expected)) in cases.indexed) {
        testStore = memoryStore();
        mac.goals = [goal];
        ran(runs);
        final card = (await all(tester)).single;
        expect(card.skip(1), expected, reason: 'case $index');
      }
    });

    testWidgets('write distances as the desktop app does', (tester) async {
      mac
        ..goals = [
          for (final target in [100, 21.1, 42.195])
            goalOnMac(metric: 'distance', target: target, start: '2030-05-20'),
        ]
        ..counted = [
          countedOnMac(may(20), kilometers: 8.4),
          countedOnMac(may(21), kilometers: 4.05),
        ];
      expect(
        [for (final card in await all(tester)) card[1]],
        ['12.45 km / 100 km', '12.45 km / 21.1 km', '12.45 km / 42.20 km'],
      );
    });

    testWidgets('are in German, too', (tester) async {
      mac
        ..goals = [
          goalOnMac(name: 'Drei Läufe', start: '2030-05-06'),
          goalOnMac(target: 1, period: 'month', start: '2030-05-01'),
          goalOnMac(
            sport: 'Cycling',
            perActivity: true,
            metric: 'distance',
            target: 42.5,
            period: 'open',
            repeats: false,
          ),
          goalOnMac(sport: 'Walking', target: 1, start: '2030-05-25'),
          goalOnMac(sport: 'All', repeats: false, start: '2030-05-13'),
        ]
        ..counted = [
          countedOnMac(may(6), sport: 'Cycling', kilometers: 40.25),
          countedOnMac(may(20)),
          countedOnMac(may(21)),
        ];
      expect(await all(tester, language: 'de'), [
        ['Drei Läufe', '2 / 3 Läufe', 'noch 4 Tage', 'Erreicht', '0 von 2'] +
            ['In Folge', '0 Wochen'],
        ['Goal', '2 / 1 Lauf', 'erreicht', 'Erreicht', '1 von 1'] +
            ['In Folge', '1 Monat'],
        ['Goal', '40,25 km / 42,5 km', 'bisher bester', 'Status'] +
            ['Noch nicht erreicht', 'Zeitraum', 'Ohne Ende'],
        ['Goal', '0 / 1 Spaziergang', 'beginnt am 25. Mai', 'Erreicht'] +
            ['0 von 0', 'In Folge', '0 Wochen'],
        ['Goal', '0 / 3 Aktivitäten', 'verpasst', 'Status', 'Verpasst'] +
            ['Zeitraum', '13. Mai – 19. Mai'],
      ]);
      expect(find.text('Von deinem Mac übernommen'), findsOneWidget);
    });

    testWidgets('go once the Mac is disconnected', (tester) async {
      mac.goals = [goalOnMac(name: 'Three runs')];
      await all(tester);
      expect(find.byType(GoalCard), findsOneWidget);
      mac.token = null;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.byType(GoalCard), findsNothing);
      expect(find.text('Taken from your Mac'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(GoalsScreen),
          matching: find.text('There are no goals from your Mac.'),
        ),
        findsOneWidget,
      );
      await tap(tester, find.byTooltip('Back'));
      expect(find.byType(WeekSteps), findsOneWidget);
      expect(section, findsNothing);
    });
  });

  testWidgets('a sync says if the goals could not be updated', (tester) async {
    mac.goals = [goalOnMac(name: 'Three runs')];
    await open(tester);
    mac.refusesGoals = 500;
    await tap(tester, find.byTooltip('Sync now'));
    expect(find.text('Your goals were not updated'), findsOneWidget);
    expect(find.text('Three runs'), findsOneWidget);
    mac.add(const Origin('garmin', '7'), may(20));
    await tap(tester, find.byTooltip('Sync now'));
    expect(
      find.text('0 sent to the Mac, 1 received, your goals were not updated'),
      findsOneWidget,
    );
    await tap(tester, find.text('Connections'));
    expect(find.text('Not everything was synced'), findsOneWidget);
    mac.refusesGoals = null;
    await tap(tester, find.text('Sync now'));
    expect(find.text('Not everything was synced'), findsNothing);
    expect(find.text('Everything is synced'), findsWidgets);
  });
}
