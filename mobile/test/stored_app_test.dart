import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/calendar_strip.dart';
import 'package:runningmate_companion/screens/day_course.dart';
import 'package:runningmate_companion/screens/no_activity.dart';
import 'package:runningmate_companion/screens/route_map.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

/// What the app shows of what it stored, and when it reads.
void main() {
  late FakeHealth health;
  late DateTime now;
  setUp(() {
    now = DateTime(2030, 5, 20, 15);
    health = FakeHealth()
      ..allWorkouts = [
        workout(
          'run',
          DateTime(2030, 5, 20, 8),
          sport: 'running_treadmill',
          distanceMeters: 5000,
        ),
        workout('ride', DateTime(2030, 3, 5, 8), sport: 'biking'),
      ]
      ..stepsFrom = {DateTime(2030, 5, 20): 4321};
  });

  /// Starts the app anew; what it stored stays.
  Future<void> start(
    WidgetTester tester, {
    String language = 'en',
    HealthStore? store,
  }) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      CompanionApp(
        providerKeychain: FakeProviderKeychain(),
        source: health,
        store: store ?? testStore,
        mac: noMac,
        tiles: noTiles,
        background: inTest,
        now: () => now,
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> comeBack(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  final button = find.byTooltip('Read Apple Health again');
  final progress = find.byType(LinearProgressIndicator);
  final spinner = find.byType(CircularProgressIndicator);
  final failed = find.textContaining('could not be read');

  testWidgets('a second start shows all that is stored before any read ends', (
    tester,
  ) async {
    await start(tester);
    await tester.pumpAndSettle();
    now = now.add(const Duration(minutes: 40));
    health.gate = Completer();
    health.workoutRanges.clear();
    await start(tester);
    // The treadmill has no route, and is there all the same.
    expect(find.byType(WorkoutTile), findsOneWidget);
    expect(find.text('Updated 40 min ago'), findsOneWidget);
    expect(spinner, findsNothing);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pump();
    expect(find.text('March 2030'), findsOneWidget);
    expect(find.byType(WorkoutTile), findsOneWidget);
    await tester.tap(find.text('Daily values'));
    await tester.pump();
    expect(find.text('4,321'), findsOneWidget);
    expect(health.workoutRanges, isEmpty);
    health.gate!.complete();
    await tester.pumpAndSettle();
    // Then it reads what is new, once and nothing older.
    expect(health.workoutRanges, [
      (DateTime(2030, 4, 20), now.add(const Duration(days: 1))),
    ]);
  });

  group('on the next morning', () {
    setUp(() {
      health.allSamples = {
        HealthKind.weight: [sample(DateTime(2030, 5, 20, 7), 70.4)],
      };
    });
    final weight = find.textContaining('70.4');

    Future<void> startNextDay(WidgetTester tester) async {
      await start(tester);
      await tester.pumpAndSettle();
      now = DateTime(2030, 5, 21, 7);
    }

    Future<void> openValues(WidgetTester tester) async {
      await tester.tap(find.text('Daily values'));
      await tester.pump();
      expect(weight, findsOneWidget);
      expect(find.textContaining('last Mon, May 20'), findsOneWidget);
      // The steps of today are not known, which is not the same as none.
      expect(find.byType(DayCourseCard), findsNothing);
    }

    testWidgets('the last values are there before any read ends', (
      tester,
    ) async {
      await startNextDay(tester);
      health.gate = Completer();
      await start(tester);
      await openValues(tester);
      expect(spinner, findsOneWidget);
      expect(
        tester.getTopLeft(spinner).dy,
        lessThan(tester.getTopLeft(weight).dy),
      );
      health.gate!.complete();
      await tester.pumpAndSettle();
      expect(spinner, findsNothing);
      expect(find.byType(DayCourseCard), findsOneWidget);
      expect(weight, findsOneWidget);
    });

    testWidgets('they are there while the iPhone is locked', (tester) async {
      await startNextDay(tester);
      health.accessError = const HealthLocked();
      await start(tester);
      await openValues(tester);
      expect(spinner, findsOneWidget);
      expect(failed, findsNothing);
    });

    testWidgets('they are there when the read fails', (tester) async {
      await startNextDay(tester);
      health.accessError = const FormatException('broken');
      await start(tester);
      await openValues(tester);
      expect(spinner, findsNothing);
      expect(failed, findsOneWidget);
    });

    testWidgets('a new week and month are still to be read', (tester) async {
      now = DateTime(2030, 6, 30, 15);
      await start(tester);
      await tester.pumpAndSettle();
      // A Monday, and the first of a month.
      now = DateTime(2030, 7, 1, 7);
      health.gate = Completer();
      await start(tester);
      await tester.tap(find.text('Daily values'));
      for (final view in ['Week', 'Month']) {
        await tester.tap(find.text(view));
        await tester.pump();
        expect(spinner, findsOneWidget, reason: view);
        expect(find.text('No daily values found'), findsNothing, reason: view);
      }
      health.gate!.complete();
      await tester.pumpAndSettle();
      expect(spinner, findsNothing);
    });
  });

  testWidgets('the button reads only what is new', (tester) async {
    await start(tester);
    await tester.pumpAndSettle();
    now = DateTime(2030, 5, 21, 9);
    health.workoutRanges.clear();
    health.stepRanges.clear();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(health.workoutRanges, [
      (DateTime(2030, 4, 20), now.add(const Duration(days: 1))),
    ]);
    expect(health.stepRanges, [
      for (var day = 13; day < 21; day++)
        (DateTime(2030, 5, day), DateTime(2030, 5, day + 1)),
      (DateTime(2030, 5, 21), now),
    ]);
  });

  for (final (language, text) in [
    ('en', 'Reading all your activities once, back to April 2030 so far'),
    (
      'de',
      'Alle deine Aktivitäten werden einmal gelesen, bisher zurück bis April 2030',
    ),
  ]) {
    testWidgets('the first read shows its progress in $language', (
      tester,
    ) async {
      final gate = health.historyGate = Completer();
      await start(tester, language: language);
      expect(find.text(text), findsOneWidget);
      expect(tester.widget<LinearProgressIndicator>(progress).value, 1 / 189);
      expect(find.byType(WorkoutTile), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(progress, findsNothing);
    });
  }

  testWidgets('the calendar strip stays as it is when the first read ends', (
    tester,
  ) async {
    final gate = health.historyGate = Completer();
    await start(tester);
    await tester.tap(find.text('Day'));
    await tester.pump();
    final before = tester.state(find.byType(CalendarStrip));
    gate.complete();
    await tester.pumpAndSettle();
    expect(progress, findsNothing);
    expect(tester.state(find.byType(CalendarStrip)), same(before));
  });

  testWidgets('a month is there as soon as it is stored', (tester) async {
    final slow = _MonthByMonth()..allWorkouts = health.allWorkouts;
    health = slow;
    await start(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pump();
    }
    expect(spinner, findsOneWidget);
    // The rest of April, then March.
    await slow.next(tester);
    expect(spinner, findsOneWidget);
    await slow.next(tester);
    expect(spinner, findsNothing);
    expect(find.byType(WorkoutTile), findsOneWidget);
    expect(progress, findsOneWidget);
    slow.stopped = false;
    await slow.next(tester);
    await tester.pumpAndSettle();
    expect(progress, findsNothing);
  });

  testWidgets('a first read that fails says so, and goes on when read again', (
    tester,
  ) async {
    health.historyError = const FormatException('broken');
    await start(tester);
    await tester.pumpAndSettle();
    expect(failed, findsOneWidget);
    expect(progress, findsNothing);
    expect(find.byType(WorkoutTile), findsOneWidget);
    health.historyError = null;
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Updated: 1 activity'), findsOneWidget);
    expect(failed, findsNothing);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.byType(WorkoutTile), findsOneWidget);
  });

  testWidgets('coming back during the first read looks for what is new first', (
    tester,
  ) async {
    final gate = health.historyGate = Completer();
    await start(tester);
    health.workoutRanges.clear();
    health.allWorkouts.add(workout('later', DateTime(2030, 5, 20, 14)));
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    expect(health.workoutRanges.first.$1, DateTime(2030, 4, 20));
    expect(find.byType(WorkoutTile), findsNWidgets(2));
    expect(progress, findsNothing);
  });

  testWidgets('without access to stored activities older ones are not taken '
      'for read', (tester) async {
    health.historyError = const FormatException('broken');
    await start(tester);
    await tester.pumpAndSettle();
    final all = health.allWorkouts;
    health
      ..allWorkouts = []
      ..historyError = null;
    await comeBack(tester);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // Not "Updated: no activity" for a month that is not known.
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
    health.allWorkouts = all;
    await comeBack(tester);
    expect(find.byType(WorkoutTile), findsOneWidget);
  });

  group('a locked iPhone', () {
    testWidgets('is no error, and the read goes on when the app is shown', (
      tester,
    ) async {
      health.historyError = const HealthLocked();
      await start(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(failed, findsNothing);
      expect(progress, findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      // Nor does the button say that it is updated.
      expect(find.byType(SnackBar), findsNothing);
      health.historyError = null;
      await comeBack(tester);
      expect(progress, findsNothing);
      expect(failed, findsNothing);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Updated: 1 activity'), findsOneWidget);
    });

    testWidgets('takes back an earlier error of the details', (tester) async {
      health.routesError = const FormatException('broken');
      await start(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(WorkoutTile));
      await tester.pumpAndSettle();
      expect(failed, findsOneWidget);
      health.routesError = const HealthLocked();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      await tester.pump();
      expect(failed, findsNothing);
    });

    testWidgets('before anything was read shows that it is still to come', (
      tester,
    ) async {
      health.accessError = const HealthLocked();
      await start(tester);
      expect(failed, findsNothing);
      expect(find.text('No activities found'), findsNothing);
      expect(spinner, findsOneWidget);
      health.accessError = null;
      await comeBack(tester);
      expect(find.byType(WorkoutTile), findsOneWidget);
    });

    testWidgets('takes back an earlier error', (tester) async {
      health.accessError = const FormatException('broken');
      await start(tester);
      expect(failed, findsOneWidget);
      health.accessError = const HealthLocked();
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(failed, findsNothing);
    });

    testWidgets('leaves the details of an activity to come', (tester) async {
      health.allRoutes = [
        route(DateTime(2030, 5, 20, 8), const Duration(hours: 1)),
      ];
      health.routesError = const HealthLocked();
      await start(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(WorkoutTile));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(failed, findsNothing);
      expect(find.text('No route'), findsNothing);
      expect(spinner, findsOneWidget);
      health.routesError = null;
      await comeBack(tester);
      expect(find.byType(RouteMap), findsOneWidget);
    });

    testWidgets('leaves the routes of the day to come', (tester) async {
      health.allRoutes = [
        route(DateTime(2030, 5, 20, 8), const Duration(hours: 1)),
      ];
      health.routesError = const HealthLocked();
      await start(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day'));
      await tester.pumpAndSettle();
      expect(failed, findsNothing);
      health.routesError = null;
      await comeBack(tester);
      expect(find.byType(RouteMap), findsOneWidget);
    });
  });

  group('what began after the last read', () {
    testWidgets('is not called empty before it is read', (tester) async {
      await start(tester);
      await tester.pumpAndSettle();
      now = DateTime(2030, 6, 20, 9);
      health.gate = Completer();
      await start(tester);
      for (final view in ['Month', 'Week', 'Day']) {
        await tester.tap(find.text(view));
        await tester.pump();
        expect(spinner, findsOneWidget, reason: view);
        expect(find.text('No activities found'), findsNothing, reason: view);
        expect(find.byType(NoActivity), findsNothing, reason: view);
      }
      // Nor is today without values before it is read.
      await tester.tap(find.text('Daily values'));
      await tester.pump();
      expect(spinner, findsOneWidget);
      expect(find.byType(DayCourseCard), findsNothing);
      health.gate!.complete();
      await tester.pumpAndSettle();
      expect(spinner, findsNothing);
      expect(find.byType(DayCourseCard), findsOneWidget);
    });

    testWidgets('is read when it is turned to', (tester) async {
      now = DateTime(2030, 5, 31, 23, 50);
      await start(tester);
      await tester.pumpAndSettle();
      now = DateTime(2030, 6, 1, 8);
      health.allWorkouts.add(workout('june', DateTime(2030, 6, 1, 7)));
      health.workoutRanges.clear();
      await tester.tap(find.text('Day'));
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutTile), findsOneWidget);
      expect(health.workoutRanges, hasLength(1));
    });
  });

  testWidgets('a store that cannot be opened is said', (tester) async {
    await start(
      tester,
      store: HealthStore(() => Future.error(const FormatException('store'))),
    );
    await comeBack(tester);
    expect(find.textContaining('store'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

/// Reads one older month for each [next].
class _MonthByMonth extends FakeHealth {
  bool stopped = true;

  Future<void> next(WidgetTester tester) async {
    final before = historyGate;
    if (stopped) historyGate = Completer();
    before!.complete();
    await tester.pump();
    await tester.pump();
  }

  _MonthByMonth() {
    historyGate = Completer();
  }
}
