import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/screens/first_read_card.dart';
import 'package:runningmate_companion/screens/goal_cards.dart';
import 'package:runningmate_companion/screens/goal_form_screen.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

/// Making, changing and deleting goals on the iPhone, in the whole app.
void main() {
  final now = DateTime(2030, 5, 23, 15);
  late FakeHealth health;
  late FakeMac mac;

  setUp(() {
    health = FakeHealth()..stepsFrom = {DateTime(2030, 5, 23, 9): 4000};
    mac = FakeMac(now: () => now);
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder.last);
    await tester.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester tester, [
    List<Map<String, Object?>> goals = const [],
  ]) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await ownGoals(testStore, goals);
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
    await tap(tester, find.text('Goals'));
  }

  bool isOn(WidgetTester tester, String label) => tester
      .widget<FilledButton>(find.widgetWithText(FilledButton, label))
      .enabled;

  Future<void> enter(WidgetTester tester, int field, String text) async {
    await tester.enterText(find.byType(TextField).at(field), text);
    await tester.pumpAndSettle();
  }

  String typed(WidgetTester tester, int field) => tester
      .widget<TextField>(find.byType(TextField).at(field))
      .controller!
      .text;

  Future<List<Map<String, dynamic>>> stored() async => [
    for (final entry in await EntryStore(testStore).all(EntryKind.goals))
      entry.value,
  ];

  testWidgets('without goals there is only the way to the first one', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('No goals yet'), findsOneWidget);
    expect(find.byTooltip('New goal'), findsNothing);
    await tap(tester, find.text('Create goal'));
    expect(find.byType(GoalFormScreen), findsOneWidget);
  });

  testWidgets('a new one starts empty and can be made once all is given', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, find.text('Create goal'));
    expect(find.text('What do you want to reach?'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(isOn(tester, 'Create goal'), isFalse);
    await tap(tester, find.text('Steps'));
    // A tap anywhere at the value opens the keyboard.
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tapAt(
      tester.getCenter(find.byType(TextField)) + const Offset(-34, -18),
    );
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    // Neither a value nor a period is suggested, and there is no sport.
    expect(typed(tester, 0), isEmpty);
    expect(find.text('Sport'), findsNothing);
    expect(find.text('Counted'), findsNothing);
    for (final period in ['Year', 'Number of days', 'No period']) {
      expect(find.text(period), findsNothing);
    }
    expect(isOn(tester, 'Create goal'), isFalse);
    await enter(tester, 0, '3000');
    expect(isOn(tester, 'Create goal'), isFalse);
    expect(find.text('Repeat'), findsNothing);
    await tap(tester, find.text('Day'));
    expect(find.text('3,000 steps a day'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('No end date'), findsOneWidget);
    expect(isOn(tester, 'Create goal'), isTrue);
    // Two quick taps make one.
    await tester.tap(find.widgetWithText(FilledButton, 'Create goal'));
    await tap(tester, find.widgetWithText(FilledButton, 'Create goal'));
    expect(find.byType(GoalFormScreen), findsNothing);
    expect(find.byType(GoalCard), findsOneWidget);
    expect(find.text('3,000 steps a day'), findsOneWidget);
    expect(find.text('reached'), findsOneWidget);
    expect((await stored()).single['name'], '3,000 steps every day');
    // What is read meanwhile counts at once.
    health.stepsFrom[DateTime(2030, 5, 23, 10)] = 1234;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.textContaining('5,234'), findsOneWidget);
    // The next one starts empty, too.
    await tap(tester, find.byTooltip('New goal'));
    expect(find.text('What do you want to reach?'), findsOneWidget);
  });

  testWidgets('one for a climb is made at once, however long its routes take', (
    tester,
  ) async {
    final gate = Completer<void>();
    final runs = [DateTime(2030, 5, 21, 8), DateTime(2030, 5, 22, 8)];
    health
      ..allWorkouts = [for (final start in runs) workout('${start.day}', start)]
      ..allRoutes = [
        for (final start in runs)
          route(start, const Duration(hours: 1), climb: 200),
      ]
      ..onRoutes = () async {
        if (health.routeReads > 1) await gate.future;
      };
    await open(tester);
    await tap(tester, find.text('Create goal'));
    await tap(tester, find.text('Elevation gain'));
    await tap(tester, find.text('Running'));
    await enter(tester, 0, '300');
    await tap(tester, find.text('Week'));
    await tap(tester, find.widgetWithText(FilledButton, 'Create goal'));
    expect(find.byType(GoalFormScreen), findsNothing);
    expect(find.byType(GoalCard), findsOneWidget);
    expect(find.text('reached'), findsNothing);
    // Until all are read it says so.
    expect(find.byType(FirstReadCard), findsOneWidget);
    expect(
      find.textContaining('Reading your earlier activities'),
      findsOneWidget,
    );
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(FirstReadCard), findsNothing);
    expect(find.text('reached'), findsOneWidget);
  });

  testWidgets('routes read for an archived one show only with it', (
    tester,
  ) async {
    final gates = [Completer<void>(), Completer<void>()];
    final runs = [DateTime(2030, 5, 21, 8), DateTime(2030, 5, 22, 8)];
    health
      ..allWorkouts = [for (final start in runs) workout('${start.day}', start)]
      ..onRoutes = () => gates[health.routeReads - 1].future;
    await open(tester, [
      {...goalOnMac(metric: 'elevation'), 'archived': true},
    ]);
    await tap(tester, find.byType(AppSwitch));
    expect(find.byType(GoalCard), findsOneWidget);
    expect(find.byType(FirstReadCard), findsNothing);
    // Shown as soon as there is something to say.
    gates.first.complete();
    await tester.pumpAndSettle();
    expect(find.byType(FirstReadCard), findsOneWidget);
    await tap(tester, find.byType(AppSwitch));
    expect(find.byType(FirstReadCard), findsNothing);
    gates.last.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('the name follows what is entered', (tester) async {
    await open(tester);
    await tap(tester, find.text('Create goal'));
    await tap(tester, find.text('Distance'));
    await tap(tester, find.text('Cycling'));
    await enter(tester, 0, '30.5');
    await tap(tester, find.text('Week'));
    expect(find.text('30.5 km of cycling a week'), findsOneWidget);
    await tap(tester, find.byTooltip('Increase: Distance'));
    expect(find.text('35.5 km of cycling a week'), findsOneWidget);
    await tap(tester, find.text('In one activity'));
    // Minutes; then with seconds, then with hours.
    await enter(tester, 1, '90');
    expect(
      find.text('35.5 km in under 1:30:00 in one ride every week'),
      findsOneWidget,
    );
    await enter(tester, 1, '1:15:00');
    await tap(tester, find.byTooltip('Decrease: Time limit'));
    await tap(tester, find.byType(AppSwitch));
    expect(
      find.text('35.5 km in under 1:14:00 in one ride in a week'),
      findsOneWidget,
    );
    // Down to nothing there is no value again.
    await enter(tester, 0, '4');
    await tap(tester, find.byTooltip('Decrease: Distance'));
    expect(typed(tester, 0), isEmpty);
    expect(isOn(tester, 'Create goal'), isFalse);
    await enter(tester, 0, 'x');
    expect(typed(tester, 0), isEmpty);
    // VoiceOver uses the buttons without leaving the field.
    await enter(tester, 0, '4');
    tester
        .widget<IconButton>(
          find.ancestor(
            of: find.text('+').first,
            matching: find.byType(IconButton),
          ),
        )
        .onPressed!();
    await tester.pumpAndSettle();
    expect(typed(tester, 0), '9');
    // Another kind starts without a value, also if that was not one.
    await enter(tester, 0, '0');
    await tap(tester, find.text('Time'));
    expect(typed(tester, 0), isEmpty);
    expect(find.text('Time limit'), findsNothing);
    await enter(tester, 0, '1.5');
    expect(find.text('1 h 30 min in one ride in a week'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Create goal'));
    expect((await stored()).single['spec'], containsPair('target', 5400));
  });

  testWidgets('a number of days is asked for', (tester) async {
    await open(tester);
    await tap(tester, find.text('Create goal'));
    await tap(tester, find.text('Activities'));
    expect(find.text('Counted'), findsNothing);
    await enter(tester, 0, '3');
    await tap(tester, find.text('Number of days'));
    expect(isOn(tester, 'Create goal'), isFalse);
    await enter(tester, 1, '4000');
    expect(find.text('Enter 1 to 3,650 days'), findsOneWidget);
    expect(isOn(tester, 'Create goal'), isFalse);
    await enter(tester, 1, '10');
    expect(find.text('3 activities every 10 days'), findsOneWidget);
    await tap(tester, find.text('No period'));
    expect(find.text('Repeat'), findsNothing);
    expect(find.text('3 activities'), findsOneWidget);
    expect(isOn(tester, 'Create goal'), isTrue);
  });

  testWidgets('start and end are picked, in this order', (tester) async {
    await open(tester, [goalOnMac(start: '2030-05-20')]);
    await tap(tester, find.text('Edit'));
    CupertinoDatePicker picker() =>
        tester.widget(find.byType(CupertinoDatePicker));
    await tap(tester, find.text('End'));
    expect(picker().minimumDate, DateTime(2030, 5, 20));
    picker().onDateTimeChanged(DateTime(2030, 6, 30));
    await tap(tester, find.text('Done'));
    expect(find.text('Sun, Jun 30'), findsOneWidget);
    await tap(tester, find.text('Start'));
    expect(picker().maximumDate, DateTime(2030, 6, 30));
    picker().onDateTimeChanged(DateTime(2030, 5, 23));
    // Closing changes nothing.
    await tap(tester, find.byTooltip('Close without changing'));
    expect(find.text('Mon, May 20'), findsOneWidget);
    await tap(tester, find.text('Start'));
    picker().onDateTimeChanged(DateTime(2030, 5, 23));
    await tap(tester, find.text('Done'));
    expect(find.text('Today'), findsOneWidget);
    await tap(tester, find.text('Save'));
    var goal = (await stored()).single;
    expect((goal['start'], goal['end']), ('2030-05-23', '2030-06-30'));
    await tap(tester, find.text('Edit'));
    await tap(tester, find.text('End'));
    await tap(tester, find.text('No end date'));
    await tap(tester, find.text('Save'));
    goal = (await stored()).single;
    expect(goal['end'], isNull);
  });

  testWidgets('changing one keeps its name, if it is the user’s', (
    tester,
  ) async {
    await open(tester, [goalOnMac(name: 'Before summer')]);
    await tap(tester, find.text('Edit'));
    expect(find.text('Before summer'), findsOneWidget);
    expect(find.text('3 runs a week'), findsOneWidget);
    await enter(tester, 0, '4');
    expect(find.text('4 runs a week'), findsOneWidget);
    // Without saving nothing happens.
    await tap(tester, find.byTooltip('Back'));
    expect((await stored()).single['spec'], containsPair('target', 3));
    await tap(tester, find.text('Edit'));
    await enter(tester, 0, '4');
    await tap(tester, find.text('Save'));
    final goal = (await stored()).single;
    expect(goal['name'], 'Before summer');
    expect(goal['spec'], containsPair('target', 4));
    expect(find.textContaining('/ 4 runs'), findsOneWidget);
  });

  testWidgets('deleting one asks first and says what goes', (tester) async {
    await open(tester, [
      goalOnMac(name: 'Steps', metric: 'steps', sport: 'All'),
      goalOnMac(),
    ]);
    await tap(tester, find.text('Edit').first);
    await tap(tester, find.text('Delete goal'));
    // Steps give no stars.
    expect(find.text('Delete goal?'), findsOneWidget);
    expect(find.textContaining('stars'), findsNothing);
    await tap(tester, find.text('Cancel'));
    expect(find.byType(GoalFormScreen), findsOneWidget);
    expect(await stored(), hasLength(2));
    await tap(tester, find.text('Delete goal'));
    await tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(find.byType(GoalFormScreen), findsNothing);
    expect((await stored()).single['name'], 'Goal');
    await tap(tester, find.text('Edit'));
    await tap(tester, find.text('Delete goal'));
    expect(find.textContaining('stars'), findsOneWidget);
    expect(find.textContaining('Mac'), findsNothing);
    await tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(find.text('No goals yet'), findsOneWidget);
  });

  testWidgets('with a Mac it is changed and deleted there, too', (
    tester,
  ) async {
    mac
      ..pair()
      ..goals = [goalOnMac(name: '3 activities every week')];
    await open(tester);
    await tap(tester, find.text('Edit'));
    await enter(tester, 0, '4');
    await tap(tester, find.text('Save'));
    expect(mac.goals.single['name'], '4 activities every week');
    await tap(tester, find.text('Edit'));
    await tap(tester, find.text('Delete goal'));
    expect(find.textContaining('Mac'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(find.text('No goals yet'), findsOneWidget);
    expect(find.text('Synced with your Mac'), findsNothing);
    expect(mac.goals, isEmpty);
    expect(mac.deletedGoals, hasLength(1));
  });

  testWidgets('says so if it could not be stored, and stays', (tester) async {
    await open(tester, [goalOnMac()]);
    await tap(tester, find.text('Edit'));
    await enter(tester, 0, '4');
    final database = await testStore.database;
    await database.execute('ALTER TABLE entries RENAME TO away');
    await tap(tester, find.text('Save'));
    expect(
      find.text('The change could not be saved. Try again.'),
      findsOneWidget,
    );
    expect(isOn(tester, 'Save'), isTrue);
    await database.execute('ALTER TABLE away RENAME TO entries');
    await tap(tester, find.text('Save'));
    expect((await stored()).single['spec'], containsPair('target', 4));
  });
}
