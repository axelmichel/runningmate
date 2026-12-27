import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoDatePicker;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/first_read_card.dart';
import 'package:runningmate_companion/screens/plan_sheets.dart';
import 'package:runningmate_companion/screens/session_screen.dart';
import 'package:runningmate_companion/screens/training_card.dart';
import 'package:runningmate_companion/screens/training_screen.dart';
import 'package:runningmate_companion/widgets/radio_rows.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'made_up_plans.dart';

/// Changing sessions and plans in the whole app, and what is stored of it.
void main() {
  late FakeHealth health;
  late FakeMac mac;
  // A Thursday in the second week of the plan.
  final now = DateTime(2030, 5, 23, 15);

  setUp(() {
    health = FakeHealth();
    mac = FakeMac(now: () => now);
  });

  EntryStore entries() => EntryStore(testStore);

  Future<List<Map<String, dynamic>>> stored(EntryKind kind) async => [
    for (final entry in await entries().all(kind)) entry.value,
  ];
  Future<Map<String, dynamic>> session() async =>
      (await stored(EntryKind.sessions)).single;

  void run(int day, {int meters = 5000}) => health.allWorkouts.add(
    workout(
      'run $day',
      DateTime(2030, 5, day, 7),
      distanceMeters: meters,
      // 12:20 /km.
      length: Duration(seconds: 740 * meters ~/ 1000),
    ),
  );

  /// Eight weeks from May 13.
  Future<String> plan(List<Map<String, Object?>> Function(String) sessions) =>
      storePlan(entries(), planOnMac(name: 'A', start: '2030-05-13'), sessions);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) =>
      tap(tester, find.text(text));

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1700);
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
  }

  Future<void> openPlan(WidgetTester tester) async {
    await show(tester);
    await tapText(tester, 'More');
    await tapText(tester, 'Training');
  }

  /// The field of a value, and the buttons beside it.
  Finder field(String name) => find.descendant(
    of: find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == name,
    ),
    matching: find.byType(TextField),
  );
  Future<void> enter(WidgetTester tester, String name, String text) async {
    await tester.enterText(field(name), text);
    await tester.pumpAndSettle();
  }

  bool isOn(WidgetTester tester, String button) => tester
      .widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text(button),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      )
      .enabled;

  bool isStepOn(WidgetTester tester, String tooltip) =>
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip(tooltip),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed !=
      null;

  group('a session', () {
    testWidgets('is changed in all it asks for', (tester) async {
      final id = await plan(
        (id) => [sessionOnMac(id, '2030-05-24', week: 1, pace: (300, 360))],
      );
      await openPlan(tester);
      await tapText(tester, 'Easy run');
      expect(find.text('Fri, May 24'), findsNWidgets(2));
      expect(find.text('Week 2 of 8 · Base'), findsOneWidget);
      // Nothing was run, and an easy run has no fast parts.
      expect(find.byType(RunComparison), findsNothing);
      expect(find.text('Match automatically'), findsNothing);
      expect(find.text('Structure'), findsNothing);

      await tapText(tester, 'Tempo');
      await tap(tester, find.byTooltip('Increase: Repetitions'));
      await enter(tester, 'Time each', '7.5');
      await tap(tester, find.byTooltip('Decrease: Rest'));
      await tap(tester, find.byTooltip('Increase: Distance'));
      await tap(tester, find.byTooltip('Increase: Pace from'));
      await tap(tester, find.byTooltip('Decrease: Pace to'));
      await enter(tester, 'Note', 'Park');
      await tapText(tester, 'Date');
      final picker = tester.widget<CupertinoDatePicker>(
        find.byType(CupertinoDatePicker),
      );
      expect(
        (picker.minimumDate, picker.maximumDate),
        (DateTime(2030, 5, 13), DateTime(2030, 7, 7)),
      );
      picker.onDateTimeChanged(DateTime(2030, 6, 1));
      await tapText(tester, 'Done');
      expect(find.text('Sat, June 1'), findsOneWidget);
      expect(find.text('Week 3 of 8 · Base'), findsOneWidget);
      await tapText(tester, 'Save');

      expect(find.byType(SessionScreen), findsNothing);
      expect(await session(), {
        ...sessionOnMac(
          id,
          '2030-06-01',
          week: 2,
          kind: 'tempo',
          distance: 5.5,
          pace: (301.0, 359.0),
          structure: {'reps': 5, 'seconds': 450, 'rest': 105},
        ),
        'note': 'Park',
        'edited': true,
      });
    });

    testWidgets('of intervals has a distance for each', (tester) async {
      await plan((id) => [sessionOnMac(id, '2030-05-24', week: 1)]);
      await openPlan(tester);
      await tapText(tester, 'Easy run');
      await tapText(tester, 'Intervals');
      await tap(tester, find.byTooltip('Decrease: Distance each'));
      await enter(tester, 'Rest', '');
      expect(isOn(tester, 'Save'), isTrue);
      await tapText(tester, 'Save');
      expect((await session())['structure'], {
        'reps': 4,
        'metres': 900,
        'rest': 0,
      });
    });

    testWidgets('says what is missing, and is not stored so', (tester) async {
      await plan(
        (id) => [
          sessionOnMac(
            id,
            '2030-05-24',
            week: 1,
            kind: 'tempo',
            structure: {'reps': 2, 'seconds': 600, 'rest': 0},
          ),
        ],
      );
      await openPlan(tester);
      await tapText(tester, 'Tempo run');
      for (final (name, wrong, says, right) in [
        ('Distance', '', 'Still missing', '5'),
        ('Distance', '201', 'At most 200 km', '200'),
        ('Pace from', '', 'Still missing', '12:00'),
        ('Pace to', '', 'Still missing', '13:00'),
        ('Repetitions', '', 'Still missing', '1'),
        ('Time each', '', 'Still missing', '1'),
      ]) {
        await enter(tester, name, wrong);
        expect(find.text(says), findsOneWidget, reason: name);
        expect(isOn(tester, 'Save'), isFalse, reason: name);
        expect(isOn(tester, 'Skip'), isFalse, reason: name);
        await enter(tester, name, right);
        expect(find.text(says), findsNothing, reason: name);
        expect(isOn(tester, 'Save'), isTrue, reason: name);
      }
      await enter(tester, 'Distance', '200');
      expect(isStepOn(tester, 'Increase: Distance'), isFalse);
      // No rest is none that is missing.
      expect(isStepOn(tester, 'Decrease: Rest'), isFalse);
    });

    testWidgets('has a pace whose ends do not cross', (tester) async {
      await plan(
        (id) => [sessionOnMac(id, '2030-05-24', week: 1, pace: (300, 301))],
      );
      await openPlan(tester);
      await tapText(tester, 'Easy run');
      bool isOff(String tooltip) => !isStepOn(tester, tooltip);
      expect(
        (isOff('Increase: Pace from'), isOff('Decrease: Pace to')),
        (false, false),
      );
      await tap(tester, find.byTooltip('Increase: Pace from'));
      expect(
        (isOff('Increase: Pace from'), isOff('Decrease: Pace to')),
        (true, true),
      );
      // Without one it begins at the other end.
      await enter(tester, 'Pace to', '');
      await tap(tester, find.byTooltip('Increase: Pace to'));
      await tapText(tester, 'Save');
      expect((await session())['pace'], {'fast': 301.0, 'slow': 301.0});
    });

    testWidgets('is skipped, and not any longer', (tester) async {
      run(21);
      await plan((id) => [sessionOnMac(id, '2030-05-21', week: 1)]);
      await openPlan(tester);
      await tapText(tester, 'Easy run');
      expect(find.text('Match automatically'), findsOneWidget);
      await tapText(tester, 'Skip');
      expect((await session())['skipped'], true);
      await tapText(tester, 'Easy run');
      // It has no run then.
      expect(find.text('Match automatically'), findsNothing);
      expect(find.byType(RunComparison), findsNothing);
      await tapText(tester, 'Not skipped');
      expect((await session())['skipped'], false);
      expect((await session())['edited'], false);
    });

    testWidgets('is deleted once confirmed, its run stays', (tester) async {
      run(21);
      await plan((id) => [sessionOnMac(id, '2030-05-21', week: 1)]);
      await openPlan(tester);
      await tapText(tester, 'Easy run');
      await tapText(tester, 'Delete session');
      expect(
        find.text('It disappears from the plan. Your runs stay.'),
        findsOneWidget,
      );
      await tapText(tester, 'Cancel');
      expect(await stored(EntryKind.sessions), hasLength(1));
      await tapText(tester, 'Delete session');
      await tapText(tester, 'Delete');
      expect(await stored(EntryKind.sessions), isEmpty);
      expect(find.byType(SessionScreen), findsNothing);
      expect(await testStore.activities(), hasLength(1));
    });

    testWidgets('is deleted on the Mac, too, if it is there', (tester) async {
      mac.pair();
      final id = mac.setEntry(
        EntryKind.plans,
        planOnMac(name: 'A', start: '2030-05-13'),
      );
      mac.setEntry(EntryKind.sessions, sessionOnMac(id, '2030-05-21', week: 1));
      await openPlan(tester);
      await tapText(tester, 'Easy run');
      await tapText(tester, 'Delete session');
      expect(
        find.text(
          'It disappears from the plan, on the Mac, too. Your runs stay.',
        ),
        findsOneWidget,
      );
      await tapText(tester, 'Delete');
      expect(mac.entriesOf(EntryKind.sessions), isEmpty);
    });

    testWidgets('that cannot be stored stays open and says so', (tester) async {
      await plan((id) => [sessionOnMac(id, '2030-05-24', week: 1)]);
      await openPlan(tester);
      await tapText(tester, 'Easy run');
      await tap(tester, find.byTooltip('Increase: Distance'));
      final database = await testStore.database;
      await database.execute(
        'CREATE TRIGGER full BEFORE UPDATE ON entries '
        "BEGIN SELECT RAISE(ABORT, 'full'); END",
      );
      await tapText(tester, 'Save');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.byType(SessionScreen), findsOneWidget);
      await database.execute('DROP TRIGGER full');
      await tapText(tester, 'Save');
      expect((await session())['distance'], 5.5);
    });

    testWidgets('is added to the week on the screen', (tester) async {
      final id = await plan(
        (id) => [
          sessionOnMac(id, '2030-05-23', week: 1, phase: 'peak'),
          sessionOnMac(id, '2030-05-28', week: 2),
        ],
      );
      await openPlan(tester);
      await tapText(tester, 'Add session');
      expect(find.text('New session'), findsOneWidget);
      expect(find.text('Fri, May 24'), findsOneWidget);
      expect(find.text('Delete session'), findsNothing);
      expect(find.text('Skip'), findsNothing);
      expect(isOn(tester, 'Add session'), isFalse);
      await tap(tester, find.byTooltip('Increase: Distance'));
      // Twice in a row makes no second one.
      await tester.tap(find.text('Add session'));
      await tester.tap(find.text('Add session'));
      await tester.pumpAndSettle();
      expect(await stored(EntryKind.sessions), hasLength(3));
      expect(find.byType(SessionScreen), findsNothing);
      expect((await stored(EntryKind.sessions)).last, {
        ...sessionOnMac(
          id,
          '2030-05-24',
          week: 1,
          phase: 'peak',
          distance: 5.0,
          pace: null,
        ),
        'edited': true,
      });
      await tap(tester, find.byTooltip('Next week'));
      await tapText(tester, 'Add session');
      expect(find.text('Mon, May 27'), findsOneWidget);
    });
  });

  group('the run of a session', () {
    /// The names of the choices with what stands below, and which is chosen.
    List<(String, String?)> rows(WidgetTester tester) => [
      for (final (_, name, detail)
          in (tester.widget(find.bySubtype<RadioRows>()) as RadioRows).rows)
        (name, detail),
    ];
    int chosen(WidgetTester tester) {
      final widget = tester.widget(find.bySubtype<RadioRows>()) as RadioRows;
      return widget.rows.indexWhere((row) => row.$1 == widget.selected);
    }

    testWidgets('can be another one, or none', (tester) async {
      run(20, meters: 6000);
      run(22);
      await plan(
        (id) => [
          sessionOnMac(id, '2030-05-20', week: 1, distance: 6),
          sessionOnMac(id, '2030-05-22', week: 1, kind: 'long'),
        ],
      );
      await openPlan(tester);
      await tapText(tester, 'Long run');
      expect(find.byType(RunComparison), findsOneWidget);
      expect(find.text('As planned'), findsOneWidget);
      expect(rows(tester), [
        ('Match automatically', 'Run of May 22, 5.00 km'),
        ('Mon, May 20 · 6.00 km', 'Already belongs to Mon, May 20'),
        ('No run for this session', 'Then counts as missed'),
      ]);
      expect(chosen(tester), 0);
      await tapText(tester, 'Mon, May 20 · 6.00 km');
      expect(chosen(tester), 1);
      await tapText(tester, 'Save');
      Future<Map<String, dynamic>> long() async =>
          (await stored(EntryKind.sessions)).last;
      expect((await long())['activity'], {
        'source': Origin.health,
        'id': 'run 20',
      });
      expect((await long())['edited'], false);

      await tapText(tester, 'Long run');
      expect(chosen(tester), 1);
      await tapText(tester, 'No run for this session');
      await tapText(tester, 'Save');
      expect((await long())['activity'], null);
      expect((await long())['unlinked'], true);

      await tapText(tester, 'Long run');
      expect(chosen(tester), 2);
      expect(find.byType(RunComparison), findsNothing);
      await tapText(tester, 'Match automatically');
      await tapText(tester, 'Save');
      expect((await long())['unlinked'], false);
    });

    testWidgets('appears once the runs are read', (tester) async {
      run(20);
      run(21);
      await plan(
        (id) => [
          sessionOnMac(
            id,
            '2030-05-21',
            week: 1,
            activity: {'source': Origin.health, 'id': 'run 20'},
          ),
        ],
      );
      health
        ..allRoutes = [
          for (final run in health.allWorkouts)
            route(run.start, const Duration(hours: 1)),
        ]
        ..detailsGate = Completer();
      await openPlan(tester);
      await tapText(tester, 'Easy run');
      expect(find.text('Match automatically'), findsNothing);
      await tester.enterText(field('Distance'), '7');
      health.detailsGate!.complete();
      await tester.pumpAndSettle();
      expect(chosen(tester), 1);
      expect(find.byType(RunComparison), findsOneWidget);
      await tapText(tester, 'Save');
      expect((await session())['distance'], 7);
      expect((await session())['activity'], isNotNull);
    });

    testWidgets('can be matched again without any around', (tester) async {
      await plan(
        (id) => [
          sessionOnMac(id, '2030-05-21', week: 1, unlinked: true),
          sessionOnMac(id, '2030-05-22', week: 1, kind: 'long'),
        ],
      );
      await openPlan(tester);
      await tapText(tester, 'Easy run');
      expect(chosen(tester), 1);
      await tapText(tester, 'Match automatically');
      await tapText(tester, 'Save');
      expect((await stored(EntryKind.sessions)).first['unlinked'], false);
      // For the other one there is nothing to choose.
      await tapText(tester, 'Long run');
      expect(find.text('Match automatically'), findsNothing);
    });

    testWidgets('of today counts as missed only after it', (tester) async {
      run(21);
      await plan((id) => [sessionOnMac(id, '2030-05-23', week: 1)]);
      await openPlan(tester);
      await tapText(tester, 'Easy run');
      expect(rows(tester), [
        ('Match automatically', 'No matching run'),
        ('Tue, May 21 · 5.00 km', '12:20 /km'),
        ('No run for this session', 'Counts as missed after its day'),
      ]);
    });

    testWidgets('leads there from the day and from the activity', (
      tester,
    ) async {
      run(23, meters: 3000);
      await plan((id) => [sessionOnMac(id, '2030-05-23', week: 1)]);
      await show(tester);
      await tapText(tester, 'Day');
      await tapText(tester, 'Easy run');
      expect(find.byType(SessionScreen), findsOneWidget);
      await tester.pageBack2();
      await tap(tester, find.textContaining('3.00 km'));
      await tapText(tester, 'Open session');
      expect(find.byType(SessionScreen), findsOneWidget);
      expect(find.text('Partly done'), findsOneWidget);
    });

    testWidgets('leads there from an activity as planned', (tester) async {
      run(23);
      await plan((id) => [sessionOnMac(id, '2030-05-23', week: 1)]);
      await show(tester);
      await tapText(tester, 'Day');
      await tap(tester, find.textContaining('5.00 km'));
      await tapText(tester, 'Easy run');
      expect(find.byType(SessionScreen), findsOneWidget);
    });
  });

  group('a plan', () {
    testWidgets('is renamed, but not to nothing', (tester) async {
      await plan((id) => [sessionOnMac(id, '2030-05-24', week: 1)]);
      await openPlan(tester);
      await tapText(tester, 'Rename');
      expect(find.byType(RenameSheet), findsOneWidget);
      // The keyboard does not cover it.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.text('Save')).dy, lessThan(1400));
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await enter(tester, 'Name', '  ');
      expect(isOn(tester, 'Save'), isFalse);
      await enter(tester, 'Name', ' B ');
      await tapText(tester, 'Save');
      expect(find.text('B'), findsNWidgets(2));
      expect((await stored(EntryKind.plans)).single['name'], 'B');
    });

    testWidgets('keeps the name it has in the language of the app', (
      tester,
    ) async {
      await storePlan(
        entries(),
        // Made in German.
        planOnMac(
          name: 'In Form kommen',
          target: 'shape',
          distance: null,
          targetTime: null,
          start: '2030-05-13',
        ),
        (id) => const [],
      );
      await openPlan(tester);
      final before = (await entries().all(EntryKind.plans)).single;
      expect(find.text('Get in shape'), findsNWidgets(2));
      await tapText(tester, 'Rename');
      await tapText(tester, 'Save');
      expect(find.byType(RenameSheet), findsNothing);
      final after = (await entries().all(EntryKind.plans)).single;
      expect(after.changed, before.changed);
      expect(after.value, before.value);
    });

    testWidgets('is archived, and taken back', (tester) async {
      await plan((id) => [sessionOnMac(id, '2030-05-24', week: 1)]);
      await openPlan(tester);
      await tapText(tester, 'Archive');
      expect(find.text('No training plan yet'), findsOneWidget);
      expect((await stored(EntryKind.plans)).single['archived'], true);
      await tapText(tester, 'Show archived');
      expect(find.text('Archive'), findsNothing);
    });

    testWidgets('is adapted once the runs are read and it is confirmed', (
      tester,
    ) async {
      final id = await plan(
        (id) => [
          sessionOnMac(id, '2030-05-21', week: 1),
          sessionOnMac(id, '2030-05-26', week: 1, distance: 33),
          sessionOnMac(id, '2030-05-28', week: 2, distance: 44)
            ..['edited'] = true,
        ],
      );
      // Before the plan, so that it is only read for this.
      run(1);
      health
        ..allRoutes = [
          route(health.allWorkouts.single.start, const Duration(hours: 1)),
        ]
        ..detailsGate = Completer();
      await openPlan(tester);
      final button = find.descendant(
        of: find.byType(AdaptSheet),
        matching: find.byType(FilledButton),
      );
      bool canAdapt() => tester.widget<FilledButton>(button).enabled;
      await tapText(tester, 'Adapt plan');
      expect(
        find.textContaining('The sessions from today on are planned again'),
        findsOneWidget,
      );
      expect(find.byType(FirstReadCard), findsOneWidget);
      expect(canAdapt(), isFalse);
      health.detailsGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FirstReadCard), findsNothing);
      expect(find.textContaining('Not all of your runs'), findsNothing);
      expect(canAdapt(), isTrue);
      await tap(tester, find.byTooltip('Close without changing'));
      expect(await stored(EntryKind.sessions), hasLength(3));

      await tapText(tester, 'Adapt plan');
      await tap(tester, button);
      expect(find.byType(AdaptSheet), findsNothing);
      expect(find.text('Plan adapted to your recent runs'), findsOneWidget);
      final now = await stored(EntryKind.sessions);
      expect(now.length, greaterThan(15));
      expect(now.every((session) => session['plan'] == id), isTrue);
      final kilometers = [for (final one in now) one['distance']];
      expect(kilometers, contains(44));
      expect(kilometers, isNot(contains(33)));
      expect(find.byType(TrainingScreen), findsOneWidget);
    });

    testWidgets('says so if not all runs could be read', (tester) async {
      await plan((id) => [sessionOnMac(id, '2030-05-24', week: 1)]);
      run(1);
      health.historyError = Exception('no');
      await openPlan(tester);
      await tapText(tester, 'Adapt plan');
      expect(find.textContaining('Not all of your runs'), findsOneWidget);
    });

    testWidgets('that is over is not adapted', (tester) async {
      await storePlan(
        entries(),
        planOnMac(name: 'A', start: '2030-01-07'),
        (id) => const [],
      );
      await openPlan(tester);
      expect(find.text('Rename'), findsOneWidget);
      expect(find.text('Adapt plan'), findsNothing);
    });

    testWidgets('that cannot be made again is not adapted', (tester) async {
      await storePlan(
        entries(),
        planOnMac(name: 'A', start: '2030-05-13')..['days'] = <int>[],
        (id) => const [],
      );
      await openPlan(tester);
      expect(find.text('Rename'), findsOneWidget);
      expect(find.text('Adapt plan'), findsNothing);
    });
  });
}

extension on WidgetTester {
  /// With the button of the app.
  Future<void> pageBack2() async {
    await tap(find.byTooltip('Back').last);
    await pumpAndSettle();
  }
}
