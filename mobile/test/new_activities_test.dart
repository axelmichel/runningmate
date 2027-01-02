import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

void main() {
  late FakeHealth health;
  late DateTime now;
  setUp(() {
    health = FakeHealth();
    now = DateTime(2030, 5, 20, 15);
  });

  void add(
    String id, {
    int day = 20,
    int month = 5,
    String sport = 'running',
  }) => health.allWorkouts.add(
    workout(id, DateTime(2030, month, day, 8), sport: sport),
  );

  /// Starts the app anew, as after iOS or the user ended it; what it stored stays.
  Future<void> start(WidgetTester tester, {String language = 'en'}) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const SizedBox());
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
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
  }

  Future<void> hide(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
  }

  Future<void> show(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  /// Switches to another app and back after [away].
  Future<void> switchAway(WidgetTester tester, Duration away) async {
    await hide(tester);
    now = now.add(away);
    await show(tester);
  }

  Future<void> pullDown(WidgetTester tester) async {
    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pumpAndSettle();
  }

  /// The sports of the listed activities that carry the label.
  List<String> marked(WidgetTester tester) => [
    for (final tile in tester.widgetList<WorkoutTile>(find.byType(WorkoutTile)))
      if (tile.isNew) tile.workout.sport,
  ];

  /// An app that was opened before and has seen one run.
  Future<void> openedOnce(WidgetTester tester) async {
    add('old', day: 15, sport: 'yoga');
    await start(tester);
    await hide(tester);
    now = now.add(const Duration(days: 1));
  }

  testWidgets('nothing is new on the very first start, nor later in it', (
    tester,
  ) async {
    add('a');
    await start(tester);
    expect(find.text('New'), findsNothing);
    expect(find.textContaining(' new'), findsNothing);

    add('b', sport: 'walking');
    await pullDown(tester);
    expect(find.byType(WorkoutTile), findsNWidgets(2));
    expect(marked(tester), isEmpty);
    await switchAway(tester, const Duration(minutes: 5));
    expect(marked(tester), isEmpty);
  });

  testWidgets(
    'what was added since the last opening is new until the next one',
    (tester) async {
      await openedOnce(tester);
      add('a');
      await start(tester);
      expect(marked(tester), ['running']);
      expect(find.text('New'), findsOneWidget);
      expect(find.text('1 new'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('May 20.*, new')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('May 15.*, new')), findsNothing);

      await hide(tester);
      now = now.add(const Duration(hours: 1));
      await start(tester);
      expect(find.byType(WorkoutTile), findsNWidgets(2));
      expect(find.text('New'), findsNothing);
      expect(find.text('1 new'), findsNothing);
      expect(find.bySemanticsLabel(RegExp(', new')), findsNothing);
    },
  );

  testWidgets('the label is in German too', (tester) async {
    await openedOnce(tester);
    add('a');
    await start(tester, language: 'de');
    expect(find.text('Neu'), findsOneWidget);
    expect(find.text('1 neu'), findsOneWidget);
  });

  testWidgets('a start without having gone to the background is an opening', (
    tester,
  ) async {
    await openedOnce(tester);
    add('a');
    await start(tester);
    // Back from a short switch, then ended while shown.
    await switchAway(tester, const Duration(minutes: 1));
    now = now.add(const Duration(minutes: 1));
    await start(tester);
    expect(marked(tester), isEmpty);
  });

  testWidgets('a short switch to another app keeps the label', (tester) async {
    await openedOnce(tester);
    add('a');
    await start(tester);

    await switchAway(tester, const Duration(minutes: 29, seconds: 59));
    expect(marked(tester), ['running']);
    // The time counts from when it was left the last time, not the first.
    await switchAway(tester, const Duration(minutes: 29));
    expect(marked(tester), ['running']);
  });

  testWidgets('a short switch keeps the label if iOS ends the app during it', (
    tester,
  ) async {
    await openedOnce(tester);
    add('a');
    await start(tester);
    await hide(tester);
    now = now.add(const Duration(minutes: 10));
    await start(tester);
    expect(marked(tester), ['running']);
  });

  testWidgets('a return after 30 minutes is an opening', (tester) async {
    await openedOnce(tester);
    add('a');
    await start(tester);

    add('b', sport: 'walking');
    await switchAway(tester, const Duration(minutes: 30));
    expect(find.byType(WorkoutTile), findsNWidgets(3));
    expect(marked(tester), ['walking']);
  });

  testWidgets('what arrives during a short switch or a pull is new as well', (
    tester,
  ) async {
    await openedOnce(tester);
    add('a');
    await start(tester);

    add('b', sport: 'walking');
    await switchAway(tester, const Duration(minutes: 5));
    expect(marked(tester), unorderedEquals(['running', 'walking']));
    add('c', sport: 'biking');
    await pullDown(tester);
    expect(marked(tester), hasLength(3));
  });

  testWidgets('an activity of a month that is not shown is noticed at once', (
    tester,
  ) async {
    await openedOnce(tester);
    add('april', month: 4, day: 25);
    await start(tester);
    // Gone before the month is turned to: only the look at all of them can have seen it.
    await hide(tester);
    now = now.add(const Duration(hours: 1));
    await start(tester);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.byType(WorkoutTile), findsOneWidget);
    expect(marked(tester), isEmpty);
  });

  testWidgets('an old activity that was added is new in its month', (
    tester,
  ) async {
    await openedOnce(tester);
    add('april', month: 4, day: 25);
    // More than 30 days before the last read, which is not read again.
    add('older', month: 4, day: 3);
    await start(tester);
    expect(marked(tester), isEmpty);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(marked(tester), ['running']);
    expect(find.bySemanticsLabel(RegExp('April 25.*, new')), findsOneWidget);
  });

  testWidgets('what could not be read at the opening is new once it can', (
    tester,
  ) async {
    await openedOnce(tester);
    add('a');
    health.accessError = const HealthRequestFailed();
    await start(tester);
    expect(marked(tester), isEmpty);
    health.accessError = null;
    await pullDown(tester);
    expect(marked(tester), ['running']);
  });

  testWidgets('the labels of the last opening go before anything is read', (
    tester,
  ) async {
    await openedOnce(tester);
    add('a');
    await start(tester);
    expect(marked(tester), ['running']);

    final access = health.gate = Completer<void>();
    await switchAway(tester, const Duration(hours: 1));
    expect(find.byType(WorkoutTile), findsNWidgets(2));
    expect(marked(tester), isEmpty);
    access.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('turning keeps what was seen in other months', (tester) async {
    add('april', month: 4, day: 3);
    await openedOnce(tester);
    await start(tester);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    await hide(tester);
    now = now.add(const Duration(hours: 1));
    await start(tester);
    expect(find.byType(WorkoutTile), findsOneWidget);
    expect(marked(tester), isEmpty);
  });

  testWidgets('a read without any activity says nothing', (tester) async {
    // As on a first start without access.
    await start(tester);
    await hide(tester);
    now = now.add(const Duration(days: 1));
    add('a');
    await start(tester);
    expect(marked(tester), isEmpty);
  });

  testWidgets('nothing is marked before all activities were read once', (
    tester,
  ) async {
    add('may', day: 15, sport: 'yoga');
    add('april', month: 4, day: 3);
    // Only the last 30 days can be read on the very first start.
    health.historyError = const HealthAccessDenied();
    await start(tester);
    await hide(tester);
    now = now.add(const Duration(days: 1));

    // All of them are read now: the older ones were not added meanwhile.
    health.historyError = null;
    await start(tester);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.byType(WorkoutTile), findsOneWidget);
    expect(marked(tester), isEmpty);

    // From the next opening on, what is added is new.
    await hide(tester);
    now = now.add(const Duration(days: 1));
    add('a');
    await start(tester);
    expect(marked(tester), ['running']);
  });

  testWidgets('an opening before all activities are read marks nothing', (
    tester,
  ) async {
    add('may', day: 15, sport: 'yoga');
    add('april', month: 4, day: 3);
    final history = health.historyGate = Completer<void>();
    await start(tester);
    await switchAway(tester, const Duration(hours: 1));
    history.complete();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.byType(WorkoutTile), findsOneWidget);
    expect(marked(tester), isEmpty);
  });

  testWidgets('access taken away and given back makes nothing new', (
    tester,
  ) async {
    await openedOnce(tester);
    final all = health.allWorkouts;
    health.allWorkouts = [];
    await start(tester);
    health.allWorkouts = all;
    await hide(tester);
    now = now.add(const Duration(days: 1));
    await start(tester);
    expect(find.byType(WorkoutTile), findsOneWidget);
    expect(marked(tester), isEmpty);
  });
}
