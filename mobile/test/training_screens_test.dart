import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/mac/mac_link.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/first_read_card.dart';
import 'package:runningmate_companion/screens/messages.dart';
import 'package:runningmate_companion/screens/no_activity.dart';
import 'package:runningmate_companion/screens/training_card.dart';
import 'package:runningmate_companion/screens/training_parts.dart';
import 'package:runningmate_companion/screens/training_screen.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';
import 'package:runningmate_companion/theme/colors.dart';
import 'package:runningmate_companion/training/matching.dart';
import 'package:runningmate_companion/training/plan.dart';
import 'package:runningmate_companion/training/training.dart';
import 'package:runningmate_companion/widgets/app_back_button.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';
import 'package:runningmate_companion/widgets/training_mark.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'sync_flyout.dart';
import 'made_up_plans.dart';

/// Training plans on their own screen, and their sessions with the activities, in the whole app.
void main() {
  late FakeHealth health;
  late FakeMac mac;
  late DateTime now;

  setUp(() {
    // A Thursday; its week is May 20 to 26.
    now = DateTime(2030, 5, 23, 15);
    health = FakeHealth();
    mac = FakeMac(now: () => now);
  });

  EntryStore entries() => EntryStore(testStore);

  /// Eight weeks for 10 km if nothing else is said; ends with its last week.
  Future<String> plan(
    String name,
    String start, {
    int weeks = 8,
    bool archived = false,
    List<Map<String, Object?>> Function(String plan)? sessions,
  }) => storePlan(
    entries(),
    planOnMac(name: name, start: start, weeks: weeks, archived: archived),
    sessions ?? (plan) => const [],
  );

  void run(int day, {int meters = 5000, int hour = 7}) =>
      health.allWorkouts.add(
        workout(
          'run $day $hour',
          DateTime(2030, 5, day, hour),
          distanceMeters: meters,
          // 12:20 /km.
          length: Duration(seconds: 740 * meters ~/ 1000),
        ),
      );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, {String? view}) async {
    tester.view.physicalSize = const Size(390, 1600);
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
    if (view != null) await tap(tester, find.text(view));
  }

  Future<void> openTraining(WidgetTester tester) async {
    await open(tester);
    await tap(tester, find.text('More'));
    await tap(tester, find.text('Training'));
  }

  /// The signs below [within], from top to bottom.
  List<Verdict?> signs(WidgetTester tester, Type within) => [
    for (final mark in tester.widgetList<TrainingMark>(
      find.descendant(
        of: find.byType(within),
        matching: find.byType(TrainingMark),
      ),
    ))
      mark.verdict,
  ];

  /// The names of the plans in their row.
  List<String> row(WidgetTester tester, List<String> names) {
    final scroll = find.byWidgetPredicate(
      (widget) =>
          widget is SingleChildScrollView &&
          widget.scrollDirection == Axis.horizontal,
    );
    if (scroll.evaluate().isEmpty) return const [];
    return [
      for (final text in tester.widgetList<Text>(
        find.descendant(of: scroll, matching: find.byType(Text)),
      ))
        if (names.contains(text.data)) text.data!,
    ];
  }

  /// The plan on the screen, by the name in its card.
  String shown(WidgetTester tester) => tester
      .widget<Text>(
        find.descendant(
          of: find.byWidgetPredicate(
            (widget) => widget is Semantics && widget.properties.header == true,
          ),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Text &&
                const {'A', 'B', 'C', 'D'}.contains(widget.data),
          ),
        ),
      )
      .data!;

  group('the plans', () {
    testWidgets('are none at first', (tester) async {
      await openTraining(tester);
      expect(find.text('No training plan yet'), findsOneWidget);
      expect(find.text('Show archived'), findsNothing);
      expect(find.text('Delete plan'), findsNothing);
    });

    testWidgets('have no row with one, which says how it stands', (
      tester,
    ) async {
      run(21);
      run(23, meters: 3000);
      await plan(
        'A',
        '2030-05-13',
        sessions: (plan) => [
          sessionOnMac(plan, '2030-05-14'),
          sessionOnMac(plan, '2030-05-21', week: 1),
          sessionOnMac(plan, '2030-05-23', week: 1),
          sessionOnMac(plan, '2030-05-28', week: 2, distance: 7.5),
        ],
      );
      await open(tester);
      await tap(tester, find.text('More'));
      expect(find.text('A · Week 2 of 8'), findsOneWidget);
      await tap(tester, find.text('Training'));
      expect(row(tester, ['A']), isEmpty);
      expect(find.text('Active'), findsOneWidget);
      for (final (value, name) in [
        ('1', 'as planned'),
        ('1', 'differently'),
        ('1', 'missed'),
        ('8 km', 'of 22.5'),
      ]) {
        final fact = find.ancestor(
          of: find.text(name),
          matching: find.byType(MergeSemantics),
        );
        expect(
          find.descendant(of: fact, matching: find.text(value)),
          findsOneWidget,
          reason: name,
        );
      }
      // Without a Mac nothing is said of one.
      expect(find.text('Synced with your Mac'), findsNothing);
    });

    testWidgets('page through their weeks, no further than there are', (
      tester,
    ) async {
      await plan(
        'A',
        '2030-05-13',
        weeks: 3,
        sessions: (plan) => [
          sessionOnMac(plan, '2030-05-14', distance: 1),
          sessionOnMac(plan, '2030-05-24', week: 1, distance: 2),
          sessionOnMac(plan, '2030-05-28', week: 2, distance: 3),
        ],
      );
      await openTraining(tester);
      Finder button(String label) => find.ancestor(
        of: find.byTooltip(label),
        matching: find.byType(IconButton),
      );
      Future<void> expectWeek(int week, Verdict sign) async {
        expect(find.text('Week $week of 3'), findsOneWidget);
        expect(find.text('$week km'), findsOneWidget);
        expect(signs(tester, SessionRow), [sign]);
        expect(
          tester.widget<IconButton>(button('Previous week')).onPressed != null,
          week > 1,
        );
        expect(
          tester.widget<IconButton>(button('Next week')).onPressed != null,
          week < 3,
        );
      }

      await expectWeek(2, Verdict.planned);
      await tap(tester, find.byTooltip('Next week'));
      await expectWeek(3, Verdict.planned);
      await tap(tester, find.byTooltip('Previous week'));
      await tap(tester, find.byTooltip('Previous week'));
      await expectWeek(1, Verdict.missed);
    });

    testWidgets('stand in a row, the active one is chosen', (tester) async {
      await plan('C', '2030-01-07');
      await plan('B', '2030-08-05');
      await plan('A', '2030-05-13');
      await openTraining(tester);
      const names = ['A', 'B', 'C'];
      expect(row(tester, names), ['A', 'B', 'C']);
      expect(shown(tester), 'A');
      expect(find.text('Active · Week 2 of 8'), findsOneWidget);
      expect(find.text('Planned · from Mon, Aug 5'), findsOneWidget);
      expect(find.text('Ended · Mar 3'), findsOneWidget);
      await tap(tester, find.text('B'));
      expect(shown(tester), 'B');
      expect(find.byTooltip('Next week'), findsNothing);
      expect(find.text('Adapt plan'), findsOneWidget);
      await tap(tester, find.text('C'));
      expect(shown(tester), 'C');
      expect(find.textContaining('Week 1 of'), findsNothing);
      expect(find.text('Adapt plan'), findsNothing);
      expect(find.text('Show archived'), findsNothing);
    });

    testWidgets('begin with the next one, or else the newest', (tester) async {
      await plan('C', '2030-01-07');
      await plan('D', '2029-01-01');
      final next = await plan('B', '2030-08-05');
      await openTraining(tester);
      expect(shown(tester), 'B');
      await entries().delete(EntryKind.plans, next);
      await tester.pumpWidget(const SizedBox());
      await openTraining(tester);
      expect(shown(tester), 'C');
      expect(row(tester, ['C', 'D']), ['C', 'D']);
    });

    testWidgets('that are archived stand at the end, to be taken back', (
      tester,
    ) async {
      await plan('A', '2030-05-13');
      await plan('B', '2030-05-20', archived: true);
      await openTraining(tester);
      const names = ['A', 'B'];
      expect(row(tester, names), isEmpty);
      expect(find.text('1 plan'), findsOneWidget);
      await tap(tester, find.byType(AppSwitch));
      expect(row(tester, names), ['A', 'B']);
      expect(shown(tester), 'A');
      expect(find.text('Restore'), findsNothing);
      await tap(tester, find.text('B'));
      expect(find.text('Archive'), findsNothing);
      await tap(tester, find.text('Restore'));
      expect(row(tester, names), ['B', 'A']);
      expect(shown(tester), 'B');
      expect(find.text('Archive'), findsOneWidget);
      expect(find.text('Show archived'), findsNothing);
    });

    testWidgets('are only archived ones: nothing but the switch says so', (
      tester,
    ) async {
      await plan('B', '2030-05-20', archived: true);
      await openTraining(tester);
      expect(find.text('No training plan yet'), findsOneWidget);
      await tap(tester, find.byType(AppSwitch));
      expect(find.text('No training plan yet'), findsNothing);
      expect(shown(tester), 'B');
    });

    testWidgets('are deleted once confirmed, and only here without a Mac', (
      tester,
    ) async {
      await plan(
        'A',
        '2030-05-13',
        sessions: (plan) => [
          sessionOnMac(plan, '2030-05-14'),
          sessionOnMac(plan, '2030-05-16'),
        ],
      );
      await openTraining(tester);
      await tap(tester, find.text('Delete plan'));
      expect(
        find.text(
          'The plan and its 2 sessions are deleted. Your runs and your goals stay.',
        ),
        findsOneWidget,
      );
      await tap(tester, find.text('Cancel'));
      expect(shown(tester), 'A');
      await tap(tester, find.text('Delete plan'));
      await tap(tester, find.text('Delete'));
      expect(find.text('No training plan yet'), findsOneWidget);
      expect(await entries().all(EntryKind.sessions), isEmpty);
    });

    testWidgets('say that they are on the Mac only if they are', (
      tester,
    ) async {
      mac
        ..pair()
        ..setEntry(EntryKind.plans, planOnMac(name: 'A', start: '2030-05-13'));
      await openTraining(tester);
      expect(find.text('Synced with your Mac'), findsOneWidget);
      mac.isReachable = false;
      await tap(tester, find.text('Delete plan'));
      expect(
        find.text(
          'The plan is deleted, on the Mac, too. Your runs and your goals stay.',
        ),
        findsOneWidget,
      );
      await tap(tester, find.text('Delete'));
      expect(find.text('Synced with your Mac'), findsNothing);
      expect(mac.entriesOf(EntryKind.plans), hasLength(1));
    });

    testWidgets('say so if they could not be exchanged', (tester) async {
      mac
        ..pair()
        ..onRequest = (request) {
          if (request == 'GET entries/plans') throw const MacRefusal(500);
        };
      await open(tester);
      await tapSync(tester);
      await tester.pumpAndSettle();
      expect(find.text('Your training plans were not updated'), findsOneWidget);
      await tap(tester, find.text('Connections'));
      expect(find.text('Not everything was synced'), findsOneWidget);
      mac.onRequest = null;
      await tap(tester, find.text('Sync now'));
      expect(find.text('Not everything was synced'), findsNothing);
      expect(find.text('Everything is synced'), findsWidgets);
    });

    testWidgets('do not count as synced while a session waits for its run', (
      tester,
    ) async {
      mac.pair();
      await plan(
        'A',
        '2030-05-20',
        sessions: (plan) => [
          sessionOnMac(
            plan,
            '2030-05-21',
            activity: {'source': 'garmin', 'id': '7'},
          ),
        ],
      );
      await open(tester);
      await tapSync(tester);
      await tester.pumpAndSettle();
      expect(mac.entriesOf(EntryKind.plans), hasLength(1));
      expect(mac.entriesOf(EntryKind.sessions), isEmpty);
      // As the message, and in the card.
      expect(find.text('Not everything was synced'), findsOneWidget);
      await tap(tester, find.text('Connections'));
      expect(find.text('Not everything was synced'), findsNWidgets(2));
      expect(find.text('Everything is synced'), findsNothing);
    });
  });

  group('with the activities', () {
    late String id;

    /// One on time, one a day late, one missed, one ahead.
    setUp(() async {
      run(20);
      run(22);
      health.allWorkouts.add(
        workout('ride', DateTime(2030, 5, 14, 9), sport: 'biking'),
      );
    });

    Future<void> planned() async {
      id = await plan(
        'A',
        '2030-05-13',
        sessions: (plan) => [
          sessionOnMac(plan, '2030-05-14'),
          sessionOnMac(plan, '2030-05-20', week: 1),
          sessionOnMac(plan, '2030-05-21', week: 1),
          sessionOnMac(plan, '2030-05-25', week: 1, distance: 7.5),
          sessionOnMac(plan, '2030-06-04', week: 3),
        ],
      );
      expect(id, isNotEmpty);
    }

    String? label(WidgetTester tester, String start) => [
      for (final semantics in tester.widgetList<Semantics>(
        find.byType(Semantics),
      ))
        if (semantics.properties.label case final label?
            when label.startsWith(start))
          label,
    ].firstOrNull;

    testWidgets('the week has its sessions, on the day of the run', (
      tester,
    ) async {
      await planned();
      await open(tester, view: 'Week');
      expect(signs(tester, TrainingSection), [
        Verdict.done,
        Verdict.done,
        Verdict.planned,
      ]);
      expect(find.byType(TrainingLegend), findsOneWidget);
      expect(label(tester, 'Tuesday, May 21'), 'Tuesday, May 21, no activity');
      expect(
        label(tester, 'Wednesday, May 22'),
        endsWith('Easy run: as planned'),
      );
      expect(signs(tester, WorkoutTile), [Verdict.done, Verdict.done]);
      // A day ahead can be picked for its session.
      await tap(tester, find.text('25'));
      expect(signs(tester, TrainingSection), [Verdict.planned]);
      expect(find.text('No activity yet'), findsOneWidget);
      expect(find.byType(WorkoutTile), findsNothing);
      await tap(tester, find.text('Show plan'));
      expect(find.byType(TrainingScreen), findsOneWidget);
      await tap(tester, find.byType(AppBackButton));
      // The day stays with it.
      await tap(tester, find.text('Day'));
      expect(signs(tester, TrainingSection), [Verdict.planned]);
      expect(find.byType(NoActivity), findsNothing);
      // As long as only the view changes, that day stays, too.
      await tap(tester, find.text('Month'));
      await tap(tester, find.text('Day'));
      expect(signs(tester, TrainingSection), [Verdict.planned]);
      await tap(tester, find.text('23'));
      expect(find.byType(TrainingSection), findsNothing);
    });

    testWidgets('a day picked for its session is left with its week', (
      tester,
    ) async {
      await planned();
      run(15);
      await open(tester);
      for (final (view, day) in [('Week', '25'), ('Month', '25')]) {
        await tap(tester, find.text(view));
        await tap(tester, find.text(day));
        expect(find.text('Show all'), findsOneWidget, reason: view);
        await tap(tester, find.byTooltip('Previous ${view.toLowerCase()}'));
        expect(find.text('Show all'), findsNothing, reason: view);
        if (view == 'Week') {
          expect(find.byType(WorkoutTile), findsNWidgets(2));
          await tap(tester, find.byTooltip('Next week'));
          expect(find.text('Show all'), findsNothing);
        }
      }
    });

    testWidgets('a planned day that came is today, and moves on with it', (
      tester,
    ) async {
      await planned();
      await open(tester, view: 'Day');
      await tap(tester, find.text('25'));
      expect(signs(tester, TrainingSection), [Verdict.planned]);
      for (final (day, isThere) in [(25, true), (26, false)]) {
        now = DateTime(2030, 5, day, 9);
        await tapSync(tester);
        await tester.pumpAndSettle();
        expect(
          find.byType(TrainingSection),
          isThere ? findsOneWidget : findsNothing,
          reason: '$day',
        );
      }
    });

    testWidgets('one picked before in the week, too', (tester) async {
      await planned();
      await open(tester, view: 'Day');
      await tap(tester, find.text('25'));
      await tap(tester, find.text('Week'));
      for (final day in [25, 26]) {
        now = DateTime(2030, 5, day, 9);
        await tapSync(tester);
        await tester.pumpAndSettle();
      }
      await tap(tester, find.text('Day'));
      expect(find.byType(TrainingSection), findsNothing);
    });

    testWidgets('a session leads to its own plan', (tester) async {
      await planned();
      await plan('B', '2030-05-20');
      await open(tester, view: 'Week');
      await tap(tester, find.text('Show plan'));
      expect(shown(tester), 'A');
      await tester.pumpWidget(const SizedBox());
      await openTraining(tester);
      expect(shown(tester), 'B');
    });

    testWidgets('until the runs were read the plan says so, and rates none', (
      tester,
    ) async {
      final first = Completer<void>();
      final gate = Completer<void>();
      // One run is read once all activities are known, the other is not.
      health.onRoutes = () => (health.routeReads > 1 ? gate : first).future;
      await planned();
      tester.view.physicalSize = const Size(390, 1600);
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
      Future<void> wait() async {
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      await wait();
      await tester.tap(find.text('More'));
      await wait();
      await tester.tap(find.text('Training'));
      await wait();
      expect(find.byType(FirstReadCard), findsNothing);
      first.complete();
      await wait();
      expect(find.byType(FirstReadCard), findsOneWidget);
      expect(find.text('–'), findsNWidgets(3));
      expect(find.text('– km'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FirstReadCard), findsNothing);
      expect(find.text('–'), findsNothing);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('the month leads to days ahead and to missed ones', (
      tester,
    ) async {
      await planned();
      await open(tester, view: 'Month');
      expect(find.byType(TrainingSection), findsNothing);
      expect(label(tester, 'Tuesday, May 14'), endsWith('Easy run: missed'));
      await tap(tester, find.text('14'));
      expect(signs(tester, TrainingSection), [Verdict.missed]);
      expect(find.byType(WorkoutTile), findsOneWidget);
      // The sign of its run says enough.
      await tap(tester, find.text('22'));
      expect(find.byType(TrainingSection), findsNothing);
      expect(signs(tester, WorkoutTile), [Verdict.done]);
      // Days without anything ahead cannot be picked.
      await tap(tester, find.text('24'));
      expect(find.text('Wed, May 22'), findsOneWidget);
    });

    testWidgets('a planned day of the next month is shown with its week', (
      tester,
    ) async {
      await planned();
      now = DateTime(2030, 5, 30, 15);
      await storePlan(
        entries(),
        planOnMac(name: 'B', start: '2030-05-27'),
        (plan) => [sessionOnMac(plan, '2030-06-01', week: 0)],
      );
      await open(tester, view: 'Week');
      // Nothing was run in this week yet, but the day has something.
      await tap(tester, find.text('1'));
      expect(find.byType(NothingFound), findsNothing);
      expect(find.text('No activity yet'), findsOneWidget);
      await tap(tester, find.text('Day'));
      expect(find.byType(NothingFound), findsNothing);
      expect(signs(tester, TrainingSection), [Verdict.planned]);
      await tap(tester, find.text('Month'));
      expect(find.text('June 2030'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('Next month'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        null,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tap(tester, find.byTooltip('Previous month'));
      expect(find.text('May 2030'), findsOneWidget);
    });

    testWidgets('an activity has its training, one without has none', (
      tester,
    ) async {
      await planned();
      await open(tester, view: 'Day');
      await tap(tester, find.text('22'));
      await tap(tester, find.textContaining('Running'));
      expect(signs(tester, TrainingCard), [Verdict.done]);
      expect(find.text('Distance'), findsOneWidget);
      // A day ahead has its session instead of an activity.
      await tap(tester, find.text('25'));
      expect(signs(tester, TrainingCard), [Verdict.planned]);
      expect(find.byType(NoActivity), findsNothing);
      await tap(tester, find.text('23'));
      expect(find.byType(TrainingCard), findsNothing);
      expect(find.byType(NoActivity), findsOneWidget);
    });

    testWidgets('one that differs says how and why', (tester) async {
      run(23, meters: 5000);
      health.allWorkouts.last = workout(
        'fast',
        DateTime(2030, 5, 23, 7),
        distanceMeters: 7000,
        length: const Duration(hours: 1),
      );
      health.allSamples[HealthKind.heartRate] = const [];
      await storePlan(
        entries(),
        planOnMac(name: 'B', start: '2030-05-20'),
        (plan) => [sessionOnMac(plan, '2030-05-23')],
      );
      await open(tester, view: 'Day');
      await tap(tester, find.textContaining('Running'));
      expect(find.text('Harder than planned'), findsOneWidget);
      expect(signs(tester, TrainingCard), [
        Verdict.tooHard,
        Verdict.tooHard,
        Verdict.tooHard,
      ]);
      for (final text in ['5 km', '7.00 km', '12:00–13:00 /km', '8:34 /km']) {
        expect(
          find.descendant(
            of: find.byType(TrainingCard),
            matching: find.text(text),
          ),
          findsOneWidget,
          reason: text,
        );
      }
      expect(
        find.text(
          'You ran faster than planned. You ran much farther than planned. Run easy sessions so '
          'calmly that you can still hold a conversation.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('daily values show no training', (tester) async {
      await planned();
      await open(tester);
      await tap(tester, find.text('Daily values'));
      await tap(tester, find.text('Day').last);
      expect(
        tester
            .widgetList<TrainingMark>(find.byType(TrainingMark))
            .where((mark) => mark.verdict != null),
        isEmpty,
      );
    });
  });

  testWidgets('each rating has the colour of the design', (tester) async {
    for (final (colors, expected) in [
      (
        AppColors.light,
        [
          0xFF05966A,
          0xFFB4530A,
          0xFFC2410D,
          0xFF0284C8,
          0xFF737373,
          0xFF737373,
        ],
      ),
      (
        AppColors.dark,
        [
          0xFF34D39A,
          0xFFFBBF25,
          0xFFFB923D,
          0xFF38BDF9,
          0xFFA1A1A1,
          0xFFA1A1A1,
        ],
      ),
    ]) {
      for (final (index, verdict) in [
        Verdict.done,
        Verdict.partial,
        Verdict.tooHard,
        Verdict.tooEasy,
        Verdict.missed,
        Verdict.skipped,
      ].indexed) {
        await tester.pumpWidget(
          Theme(
            data: ThemeData(extensions: [colors]),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: TrainingMark(verdict, label: ''),
            ),
          ),
        );
        final box = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byType(TrainingMark),
            matching: find.byType(DecoratedBox),
          ),
        );
        expect(
          (box.decoration as BoxDecoration).color,
          Color(expected[index]),
          reason: '$verdict',
        );
      }
    }
  });

  test('several sessions of a day have one sign, the first that differs', () {
    final plan = TrainingPlan.tryParse((
      id: 'p',
      changed: 0,
      value: planOnMac(start: '2030-05-20'),
    ))!;
    final session = TrainingSession.tryParse((
      id: 's',
      changed: 0,
      value: sessionOnMac('p', '2030-05-20'),
    ))!;
    DayMark mark(List<Verdict?> verdicts) => DayMark.of([
      for (final verdict in verdicts)
        SessionStatus(
          plan,
          session,
          null,
          verdict == null
              ? null
              : (
                  verdict: verdict,
                  ratio: null,
                  workPace: null,
                  isAboveZoneTwo: false,
                  isTooFast: false,
                  isTooLong: false,
                  isTooSlow: false,
                ),
        ),
    ]);
    for (final (verdicts, ringed, plain) in const [
      (<Verdict?>[], null, null),
      ([Verdict.planned], null, Verdict.planned),
      // Not rated yet: no sign at all.
      ([null], null, null),
      ([Verdict.done, Verdict.done], Verdict.done, Verdict.done),
      (
        [Verdict.done, Verdict.missed, Verdict.partial],
        Verdict.missed,
        Verdict.missed,
      ),
      // The ring says the planned one, the sign the other.
      ([Verdict.planned, Verdict.done], Verdict.done, Verdict.done),
    ]) {
      final reason = '$verdicts';
      final day = mark(verdicts);
      expect(day.badge(isRinged: true), ringed, reason: reason);
      expect(day.badge(isRinged: false), plain, reason: reason);
      expect(day.hasPlanned, verdicts.contains(Verdict.planned));
    }
  });
}
