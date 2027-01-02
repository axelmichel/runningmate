import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoDatePicker;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/goals/goals.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/first_read_card.dart';
import 'package:runningmate_companion/screens/new_plan_screen.dart';
import 'package:runningmate_companion/screens/training_screen.dart';
import 'package:runningmate_companion/training/baseline_reader.dart';
import 'package:runningmate_companion/widgets/app_back_button.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'made_up_plans.dart';
import 'provider_setup.dart';

/// The steps to a new training plan in the whole app, and what is stored of it.
void main() {
  late FakeHealth health;
  late FakeMac mac;
  // A Thursday; the next Monday is May 27.
  final now = DateTime(2030, 5, 23, 15);

  setUp(() {
    health = FakeHealth();
    mac = FakeMac(now: () => now);
  });

  EntryStore entries() => EntryStore(testStore);

  /// Three runs a week over the last 8 weeks, [kilometers] a week in all.
  void runs(double kilometers) => health.allWorkouts = [
    for (var i = 0; i < 24; i++)
      workout(
        'run $i',
        now.subtract(Duration(hours: 24 + 55 * i)),
        distanceMeters: (kilometers * 1000 / 3).round(),
      ),
  ];
  void vo2max(double value) => health.allSamples = {
    HealthKind.vo2max: [sample(now.subtract(const Duration(days: 2)), value)],
  };

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester, {double height = 1800}) async {
    tester.view.physicalSize = Size(390, height);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [const Locale('en')];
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
    await tester.pumpAndSettle();
    await tap(tester, find.text('More'));
    await tap(tester, find.text('Training'));
  }

  Future<void> open(WidgetTester tester, {double height = 1800}) async {
    await show(tester, height: height);
    await tap(tester, find.text('Create training plan'));
  }

  Future<void> next(WidgetTester tester) => tap(tester, find.text('Next'));
  Future<void> create(WidgetTester tester) =>
      tap(tester, find.text('Create plan'));

  bool isOn(WidgetTester tester, String button) => tester
      .widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text(button),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      )
      .enabled;

  Future<void> enter(WidgetTester tester, int field, String text) async {
    await tester.enterText(find.byType(TextField).at(field), text);
    await tester.pumpAndSettle();
  }

  /// The fact with this [name] in the card of the last months.
  String fact(WidgetTester tester, String name) => tester
      .widgetList<Text>(
        find.descendant(
          of: find
              .ancestor(
                of: find.text(name),
                matching: find.byType(MergeSemantics),
              )
              .first,
          matching: find.byType(Text),
        ),
      )
      .first
      .data!;

  const titles = [
    'Short plan',
    'Little running',
    'No paces yet',
    'Ambitious target time',
  ];

  /// The titles of the warnings from top to bottom.
  List<String> warnings(WidgetTester tester) => [
    for (final text in tester.widgetList<Text>(find.byType(Text)))
      if (titles.contains(text.data)) text.data!,
  ];

  Future<List<Entry>> stored(EntryKind kind) => entries().all(kind);

  group('step 1', () {
    testWidgets('begins with 10 km, without a target time', (tester) async {
      await open(tester);
      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
      expect(isOn(tester, 'Back'), isFalse);
      expect(isOn(tester, 'Next'), isTrue);
      await tap(tester, find.byTooltip('Increase: Target time'));
      expect(find.text('1:00:00'), findsOneWidget);
      await tap(tester, find.byTooltip('Decrease: Target time'));
      expect(find.text('59:30'), findsOneWidget);
    });

    testWidgets('asks for a distance and a time only for a race', (
      tester,
    ) async {
      await open(tester);
      await tap(tester, find.text('Get in shape'));
      expect(find.text('Distance'), findsNothing);
      expect(find.text('Target time'), findsNothing);
      expect(isOn(tester, 'Next'), isTrue);
      await tap(tester, find.text('Race'));
      expect(find.text('Target time'), findsOneWidget);
    });

    testWidgets('needs another distance from 1 to 100 km', (tester) async {
      await open(tester);
      await tap(tester, find.text('Other distance'));
      expect(find.text('1 to 100 km'), findsOneWidget);
      for (final (text, isOne) in [
        ('', false),
        ('0.5', false),
        ('1', true),
        ('15.5', true),
        ('100', true),
        ('100.5', false),
      ]) {
        await enter(tester, 0, text);
        expect(isOn(tester, 'Next'), isOne, reason: text);
      }
      await enter(tester, 0, '15.5');
      await next(tester);
      await next(tester);
      await create(tester);
      expect((await stored(EntryKind.plans)).single.value['distance'], 15.5);
    });
  });

  group('step 2', () {
    testWidgets('has 8 weeks from the next Monday on', (tester) async {
      await open(tester);
      await next(tester);
      expect(find.text('Step 2 of 3'), findsOneWidget);
      expect(find.text('Mon, May 27'), findsOneWidget);
      for (final (text, isOne) in [
        ('', false),
        ('1', true),
        ('52', true),
        ('53', false),
      ]) {
        await enter(tester, 0, text);
        expect(isOn(tester, 'Next'), isOne, reason: text);
        expect(
          find.text('1 to 52'),
          isOne ? findsNothing : findsOneWidget,
          reason: text,
        );
      }
      await tap(tester, find.text('Back'));
      expect(find.text('Step 1 of 3'), findsOneWidget);
    });

    testWidgets('moves the long run if its day goes', (tester) async {
      await open(tester);
      await next(tester);
      expect(find.text('Sunday'), findsOneWidget);
      await tap(tester, find.text('Sun'));
      expect(find.text('Sunday'), findsNothing);
      await tap(tester, find.text('Mon'));
      expect(find.text('Monday'), findsOneWidget);
      await next(tester);
      await create(tester);
      final plan = (await stored(EntryKind.plans)).single.value;
      expect(plan['days'], [0, 1, 3]);
      expect(plan['longDay'], 3);
    });

    testWidgets('takes another start and another day for the long run', (
      tester,
    ) async {
      await open(tester);
      await next(tester);
      await tap(tester, find.text('Start'));
      tester
          .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
          .onDateTimeChanged(DateTime(2030, 6, 5));
      await tap(tester, find.text('Done'));
      expect(find.text('Wed, Jun 5'), findsOneWidget);
      // Closed without a change.
      await tap(tester, find.text('Start'));
      await tap(tester, find.byTooltip('Close without changing'));
      await tap(tester, find.text('Tuesday'));
      await next(tester);
      await create(tester);
      final plan = (await stored(EntryKind.plans)).single.value;
      expect(plan['start'], '2030-06-05');
      expect(plan['longDay'], 1);
    });
  });

  group('step 3', () {
    testWidgets('shows what the plan starts from, and its weeks', (
      tester,
    ) async {
      runs(24);
      vo2max(48);
      await open(tester);
      await enter(tester, 0, '45:00');
      await next(tester);
      await next(tester);
      expect(warnings(tester), isEmpty);
      expect(fact(tester, 'a week'), '24 km');
      expect(fact(tester, 'longest'), '8 km');
      expect(fact(tester, 'VO2max'), '48');
      for (final text in [
        'Your last 6 months',
        '3 runs',
        '10 km in 45:00',
        '24 sessions until Sun, July 21',
        '10 km in under 45:00 by July 21',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(
        find.bySemanticsLabel(RegExp(r'^Week 8, Taper, 3 sessions, .* km$')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('^Week 9')), findsNothing);
      // Another entry, another plan.
      await tap(tester, find.text('Back'));
      await enter(tester, 0, '6');
      await next(tester);
      expect(find.text('18 sessions until Sun, July 7'), findsOneWidget);
    });

    testWidgets('reads the runs first', (tester) async {
      runs(24);
      health
        ..allRoutes = [
          for (final run in health.allWorkouts)
            route(run.start, const Duration(hours: 1)),
        ]
        ..detailsGate = Completer();
      await open(tester);
      await next(tester);
      await next(tester);
      expect(find.byType(FirstReadCard), findsOneWidget);
      expect(find.text('Your last 6 months'), findsNothing);
      expect(isOn(tester, 'Create plan'), isFalse);
      health.detailsGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FirstReadCard), findsNothing);
      expect(find.text('Your last 6 months'), findsOneWidget);
      expect(find.textContaining('Not all of your runs'), findsNothing);
      expect(isOn(tester, 'Create plan'), isTrue);
    });

    testWidgets('waits for the first read of Apple Health', (tester) async {
      runs(24);
      health.historyGate = Completer();
      await open(tester);
      await next(tester);
      await next(tester);
      expect(find.byType(FirstReadCard), findsOneWidget);
      expect(isOn(tester, 'Create plan'), isFalse);
      health.historyGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FirstReadCard), findsNothing);
      expect(fact(tester, 'a week'), '24 km');
      expect(isOn(tester, 'Create plan'), isTrue);
    });

    testWidgets('says so if not all could be read', (tester) async {
      runs(24);
      health.historyError = Exception('no');
      await open(tester);
      await next(tester);
      await next(tester);
      expect(find.textContaining('Not all of your runs'), findsOneWidget);
      await create(tester);
      expect(await stored(EntryKind.plans), hasLength(1));
    });

    testWidgets('also if a route could not', (tester) async {
      runs(24);
      health.routesError = Exception('no');
      await open(tester);
      await next(tester);
      await next(tester);
      expect(find.textContaining('Not all of your runs'), findsOneWidget);
      // With what the activity says itself.
      expect(fact(tester, 'a week'), '24 km');
      expect(isOn(tester, 'Create plan'), isTrue);
    });
  });

  group('the warnings', () {
    testWidgets('are in one card, short plan before ambitious time', (
      tester,
    ) async {
      runs(24);
      vo2max(48);
      await open(tester, height: 700);
      await enter(tester, 0, '38:00');
      await next(tester);
      await enter(tester, 0, '4');
      await next(tester);
      expect(warnings(tester), ['Short plan', 'Ambitious target time']);
      expect(
        find.text('Plans for 10 km usually take 6 weeks or more. Yours has 4.'),
        findsOneWidget,
      );
      expect(
        find.text(
          '38:00 needs a VO2max of about 55, yours is 48. The training starts where you are.',
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('Ambitious target time')).dy,
        lessThan(tester.getTopLeft(find.text('Your last 6 months')).dy),
      );
      await tap(tester, find.text('Change weeks'));
      expect(find.text('Step 2 of 3'), findsOneWidget);
      // One week more would not be enough.
      await tap(tester, find.byTooltip('Increase: Weeks'));
      await next(tester);
      expect(warnings(tester), ['Short plan', 'Ambitious target time']);
      await tap(tester, find.text('Change weeks'));
      await tap(tester, find.byTooltip('Increase: Weeks'));
      await next(tester);
      expect(warnings(tester), ['Ambitious target time']);
      await tap(tester, find.text('Change target time'));
      expect(find.text('Step 1 of 3'), findsOneWidget);
      await enter(tester, 0, '45:00');
      await next(tester);
      await next(tester);
      expect(warnings(tester), isEmpty);
    });

    testWidgets('of little running have no button, those of no paces do', (
      tester,
    ) async {
      runs(4);
      await open(tester);
      await next(tester);
      await next(tester);
      expect(warnings(tester), ['Little running', 'No paces yet']);
      expect(
        find.text(
          '10 km usually build on about 15 km a week, you run 4 at the moment. The plan starts '
          'gently.',
        ),
        findsOneWidget,
      );
      expect(find.byType(TextButton), findsOneWidget);
      await tap(tester, find.text('Set target time'));
      expect(find.text('Step 1 of 3'), findsOneWidget);
      await tap(tester, find.byTooltip('Increase: Target time'));
      await next(tester);
      await next(tester);
      expect(warnings(tester), ['Little running']);
      expect(find.byType(TextButton), findsNothing);
      await create(tester);
      for (final session in await stored(EntryKind.sessions)) {
        expect(session.value['pace'], isNotNull);
      }
    });

    testWidgets('lead to the field, however far down it is', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await open(tester, height: 600);
      await next(tester);
      await enter(tester, 0, '1');
      await next(tester);
      await tap(tester, find.text('Set target time'));
      expect(find.text('Target time').hitTestable(), findsOneWidget);
      await next(tester);
      await next(tester);
      await tap(tester, find.text('Change weeks'));
      expect(find.text('Weeks').hitTestable(), findsOneWidget);
    });

    testWidgets('leave each step to begin at its top', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await open(tester, height: 500);
      double scrolled() => tester
          .stateList<ScrollableState>(find.byType(Scrollable))
          .map((scrollable) => scrollable.position)
          .firstWhere((position) => position.axis == Axis.vertical)
          .pixels;
      await tester.ensureVisible(find.text('Next'));
      await tester.pumpAndSettle();
      expect(scrolled(), greaterThan(0));
      await next(tester);
      expect(find.text('Step 2 of 3'), findsOneWidget);
      expect(scrolled(), 0);
    });

    testWidgets('say nothing untrue of someone who paused', (tester) async {
      runs(4);
      // Much more until 9 weeks ago.
      health.allWorkouts.addAll([
        for (var i = 0; i < 40; i++)
          workout(
            'before $i',
            now.subtract(Duration(days: 60 + 2 * i)),
            distanceMeters: 20000,
          ),
      ]);
      await open(tester);
      await next(tester);
      await next(tester);
      expect(find.textContaining('starts gently'), findsNothing);
      expect(
        find.textContaining(
          'you run 4 at the moment. Before that you ran more, and the plan builds on it.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('nor of a plan that is only the week of the race', (
      tester,
    ) async {
      runs(4);
      await open(tester);
      await next(tester);
      await enter(tester, 0, '1');
      await next(tester);
      expect(
        find.text(
          '10 km usually build on about 15 km a week, you run 4 at the moment.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('promise paces only where a time gives some', (tester) async {
      await open(tester);
      // Nobody is that fast.
      await enter(tester, 0, '15:00');
      await next(tester);
      await next(tester);
      expect(find.textContaining('With a target time they get'), findsNothing);
      expect(
        find.textContaining('this target time gives none, either'),
        findsOneWidget,
      );
      await tap(tester, find.text('Change target time'));
      await tap(tester, find.text('More fitness'));
      await next(tester);
      await next(tester);
      expect(warnings(tester), ['No paces yet']);
      expect(find.textContaining('Only for a race'), findsOneWidget);
      await tap(tester, find.text('Change target'));
      expect(find.text('Step 1 of 3'), findsOneWidget);
    });
  });

  test('nobody reads the runs once the screen is closed', () async {
    var reads = 0;
    final app = ProviderSetup();
    final health = _Listened(app.health, app.store, now: () => app.now);
    final reader = BaselineReader(health)..addListener(() => reads++);
    await pumpEventQueue();
    expect(health.listeners, 1);
    expect(reads, greaterThan(0));
    reader.dispose();
    expect(health.listeners, 0);
  });

  group('creating', () {
    testWidgets('leads to the plan, with every session', (tester) async {
      runs(24);
      vo2max(48);
      await open(tester);
      await enter(tester, 0, '45:00');
      await next(tester);
      await next(tester);
      await create(tester);
      expect(find.byType(NewPlanScreen), findsNothing);
      expect(find.byType(TrainingScreen), findsOneWidget);
      // As its card says, and the row to rename it.
      expect(find.text('10 km in 45:00'), findsNWidgets(2));
      final plan = (await stored(EntryKind.plans)).single;
      expect(plan.value, {
        // As the desktop app writes it.
        'name': '10 km in 0:45:00',
        'target': 'race',
        'distance': 10,
        'targetTime': 2700,
        'start': '2030-05-27',
        'weeks': 8,
        'days': [1, 3, 6],
        'longDay': 6,
        'baseline': isA<Map<String, dynamic>>()
            .having((it) => it['weeklyKm'], 'km', 24)
            .having((it) => it['vdot'], 'VO2max', 48)
            .having((it) => it['vdotFromProfile'], 'measured', true),
        'goal': null,
        'archived': false,
        'created': HealthStore.seconds(now),
      });
      final sessions = await stored(EntryKind.sessions);
      expect(sessions, hasLength(24));
      expect(sessions.map((one) => one.value['plan']).toSet(), {plan.id});
      expect(await stored(EntryKind.goals), isEmpty);
    });

    testWidgets('shows the new one of several', (tester) async {
      await storePlan(
        entries(),
        planOnMac(name: 'Now', start: '2030-05-13'),
        (plan) => [sessionOnMac(plan, '2030-05-23')],
      );
      await show(tester);
      expect(find.text('Now'), findsNWidgets(2));
      await tap(tester, find.byTooltip('New training plan'));
      await tap(tester, find.text('Get in shape'));
      await next(tester);
      await next(tester);
      await create(tester);
      // In the row, in its card and to rename it.
      expect(find.text('Get in shape'), findsNWidgets(3));
      expect(find.text('Now'), findsOneWidget);
    });

    testWidgets('with a goal, which shows at once', (tester) async {
      await open(tester);
      await enter(tester, 0, '45:00');
      await next(tester);
      await next(tester);
      expect(tester.widget<AppSwitch>(find.byType(AppSwitch)).value, isFalse);
      await tap(tester, find.byType(AppSwitch));
      await create(tester);
      final goal = (await stored(EntryKind.goals)).single;
      expect((await stored(EntryKind.plans)).single.value['goal'], goal.id);
      expect(goal.value['name'], '10 km in 0:45:00');
      expect(goal.value['end'], '2030-07-21');
      final spec = goal.value['spec'] as Map;
      expect(spec['metric'], GoalMetric.distance.name);
      expect(spec['target'], 10);
      expect(spec['perActivity'], true);
      expect(spec['maxDuration'], 2700);
      await tap(tester, find.byType(AppBackButton));
      await tap(tester, find.text('Goals'));
      expect(find.text('10 km in 45:00'), findsOneWidget);
    });

    testWidgets('a goal of km a week without a race', (tester) async {
      await open(tester);
      await tap(tester, find.text('Get in shape'));
      await next(tester);
      await next(tester);
      expect(
        find.textContaining(RegExp(r'^\d+ km every week until July 21$')),
        findsOneWidget,
      );
      await tap(tester, find.byType(AppSwitch));
      await create(tester);
      final spec = (await stored(EntryKind.goals)).single.value['spec'] as Map;
      expect(spec['perActivity'], false);
      expect(spec['period'], 'week');
      final km = [
        for (final session in await stored(EntryKind.sessions))
          session.value['distance'] as num,
      ].reduce((sum, km) => sum + km);
      expect(spec['target'], (km / 8).round());
    });

    testWidgets('two taps make one', (tester) async {
      await open(tester);
      await next(tester);
      await next(tester);
      await tester.tap(find.text('Create plan'));
      await tester.tap(find.text('Create plan'));
      await tester.pumpAndSettle();
      expect(await stored(EntryKind.plans), hasLength(1));
      expect(find.byType(TrainingScreen), findsOneWidget);
    });

    testWidgets('that fails says so, and keeps what was entered', (
      tester,
    ) async {
      await open(tester);
      await enter(tester, 0, '45:00');
      await next(tester);
      await next(tester);
      await tap(tester, find.byType(AppSwitch));
      final database = await testStore.database;
      await database.execute(
        'CREATE TRIGGER full BEFORE INSERT ON entries '
        "WHEN NEW.kind = 'sessions' BEGIN SELECT RAISE(ABORT, 'full'); END",
      );
      await create(tester);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Step 3 of 3'), findsOneWidget);
      // All or nothing.
      for (final kind in EntryKind.values) {
        expect(await stored(kind), isEmpty, reason: kind.name);
      }
      await database.execute('DROP TRIGGER full');
      // The message goes, which is in front of the button.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await create(tester);
      expect(await stored(EntryKind.plans), hasLength(1));
      expect(await stored(EntryKind.goals), hasLength(1));
    });

    testWidgets('leaving makes none', (tester) async {
      await open(tester);
      await next(tester);
      await tap(tester, find.byType(AppBackButton));
      expect(find.text('No training plan yet'), findsOneWidget);
      expect(await stored(EntryKind.plans), isEmpty);
    });
  });
}

class _Listened extends HealthController {
  _Listened(super.source, super.store, {super.now});

  int listeners = 0;

  @override
  void addListener(VoidCallback listener) {
    listeners++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners--;
    super.removeListener(listener);
  }
}
