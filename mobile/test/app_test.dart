import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/activities_header.dart';
import 'package:runningmate_companion/screens/heart_rate_chart.dart';
import 'package:runningmate_companion/screens/route_map.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';
import 'package:runningmate_companion/widgets/app_tab_bar.dart';
import 'package:runningmate_companion/widgets/sport_icon.dart';

import 'fake_health.dart';

/// The button beside the title of the activities, which leads to what is in Apple Health.
final inventoryButton = find.descendant(
  of: find.byType(ActivitiesHeader),
  matching: find.byType(IconButton),
);

void main() {
  final now = DateTime(2030, 5, 20, 15);
  final morning = DateTime(2030, 5, 20, 8);
  late FakeHealth health;
  setUp(() => health = FakeHealth());

  Future<void> open(
    WidgetTester tester, {
    String language = 'en',
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(CompanionApp(source: health, now: () => now));
    if (settle) await tester.pumpAndSettle();
  }

  Future<void> pullDown(WidgetTester tester) async {
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
  }

  void addRun() {
    health.allWorkouts = [
      workout(
        'a',
        morning,
        distanceMeters: 10250,
        energyKcal: 600,
        sourceName: 'Run app',
      ),
    ];
    health.allRoutes = [route(morning, const Duration(hours: 1))];
    health.allSamples[HealthKind.heartRate] = [
      sample(morning, 100),
      sample(DateTime(2030, 5, 20, 8, 30), 160),
      sample(DateTime(2030, 5, 20, 8, 45), 130),
    ];
  }

  group('activities', () {
    testWidgets(
      'are listed with date, sport, distance and duration, without their details',
      (tester) async {
        addRun();
        health.allWorkouts.add(
          workout(
            'b',
            DateTime(2030, 5, 18, 18),
            sport: 'yoga',
            sourceName: 'Yoga app',
          ),
        );
        await open(tester);

        Finder inTile(String sport, String text) => find.descendant(
          of: find.widgetWithText(WorkoutTile, sport),
          matching: find.textContaining(text),
        );
        for (final text in ['Mon, May 20 · 8:00', '10.25 km', '1:00:00']) {
          expect(inTile('Running', text), findsOneWidget, reason: text);
        }
        expect((health.routeReads, health.heartRateReads), (0, 0));
        await tester.scrollUntilVisible(
          find.text('Yoga'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        for (final text in ['Sat, May 18 · 6:00', '1:00:00']) {
          expect(inTile('Yoga', text), findsOneWidget, reason: text);
        }
        expect(inTile('Yoga', 'km'), findsNothing);
        for (final (name, sport) in [
          ('Yoga', 'yoga'),
          ('Running', 'running'),
        ]) {
          await tester.scrollUntilVisible(
            find.text(name),
            sport == 'yoga' ? 100 : -100,
            scrollable: find.byType(Scrollable).first,
          );
          final icon = tester.widget<SportIcon>(
            find.descendant(
              of: find.widgetWithText(WorkoutTile, name),
              matching: find.byType(SportIcon),
            ),
          );
          expect(icon.sport, sport);
        }
      },
    );

    testWidgets('fit a narrow iPhone with very large text', (tester) async {
      health.allWorkouts = [
        workout(
          'a',
          morning,
          sport: 'high_intensity_interval_training',
          distanceMeters: 100250,
        ),
      ];
      // The second accessibility size of iOS.
      tester.platformDispatcher.textScaleFactorTestValue = 1.94;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, language: 'de');
      tester.view.physicalSize = const Size(375, 812);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // The totals wrap instead of overflowing.
      double top(String text) => tester.getRect(find.textContaining(text)).top;
      expect(top('aktiver Tag'), greaterThan(top(' km')));
      // In the row the values move below the name.
      await tester.scrollUntilVisible(
        find.text('100,25 km'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final name = find.text('Hochintensives Intervalltraining');
      expect(
        tester.getRect(find.text('100,25 km')).top,
        greaterThanOrEqualTo(tester.getRect(name).bottom),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('open their details with the heart rate curve', (tester) async {
      addRun();
      await open(tester);
      await tester.tap(find.text('Running'));
      await tester.pumpAndSettle();

      for (final text in [
        '10.25 km',
        '600 kcal',
        'From Run app',
        '130 bpm',
        'Max. 160 bpm',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(tester.widget<RouteMap>(find.byType(RouteMap)).route.length, 2);
      expect(find.textContaining('measured by'), findsNothing);
      final chart = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(HeartRateChart),
          matching: find.byType(CustomPaint),
        ),
      );
      expect((chart.painter! as HeartRatePainter).points, const [
        Offset(0, 1),
        Offset(0.5, 0),
        Offset(0.75, 0.5),
      ]);
    });

    testWidgets('name who measured the heart rate if it was another source', (
      tester,
    ) async {
      addRun();
      health.allWorkouts = [workout('a', morning, sourceId: other)];
      await open(tester);
      await tester.tap(find.text('Running'));
      await tester.pumpAndSettle();
      expect(find.text('Heart rate measured by Watch'), findsOneWidget);
    });

    testWidgets('without heart rate have no curve', (tester) async {
      health.allWorkouts = [workout('a', morning)];
      await open(tester);
      await tester.tap(find.text('Running'));
      await tester.pumpAndSettle();
      expect(find.byType(HeartRateChart), findsNothing);
      expect(find.text('No heart rate'), findsOneWidget);
      expect(find.text('No route'), findsOneWidget);
    });

    Future<void> openRun(WidgetTester tester) async {
      await open(tester);
      await tester.tap(find.text('Running'));
      await tester.pumpAndSettle();
    }

    testWidgets('say why their details could not be read, until they can', (
      tester,
    ) async {
      addRun();
      health.routesError = const HealthAccessDenied();
      await openRun(tester);
      expect(
        find.textContaining('Privacy > Apps > RunningMate'),
        findsOneWidget,
      );
      expect(find.text('10.25 km'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('No route'), findsNothing);

      health.routesError = null;
      await pullDown(tester);
      expect(find.textContaining('Privacy > Apps'), findsNothing);
      expect(find.byType(RouteMap), findsOneWidget);
    });

    testWidgets('keep the details read before when reading again fails', (
      tester,
    ) async {
      addRun();
      await openRun(tester);
      health.routesError = const FormatException('broken');
      await pullDown(tester);
      expect(find.textContaining('could not be read'), findsOneWidget);
      expect(find.byType(RouteMap), findsOneWidget);
    });

    testWidgets('show what was read last, however late an older read ends', (
      tester,
    ) async {
      addRun();
      final routes = health.allRoutes;
      // The first read ends after the second: with nothing found, or with an error.
      for (final error in [null, const HealthAccessDenied()]) {
        health.allRoutes = routes;
        health.routesError = null;
        final first = health.detailsGate = Completer<void>();
        await open(tester);
        await tester.tap(find.text('Running'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        health.detailsGate = null;
        await pullDown(tester);
        expect(find.byType(RouteMap), findsOneWidget);

        health.allRoutes = [];
        health.routesError = error;
        first.complete();
        await tester.pumpAndSettle();
        expect(find.byType(RouteMap), findsOneWidget);
        expect(find.textContaining('Privacy > Apps'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('can be left while their details are still being read', (
      tester,
    ) async {
      addRun();
      for (final error in [null, const HealthAccessDenied()]) {
        health.detailsGate = Completer();
        health.routesError = error;
        await open(tester);
        await tester.tap(find.text('Running'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        health.detailsGate!.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });

    test('an even heart rate runs through the middle of the curve', () {
      final even = Workout(
        id: 'a',
        sport: 'running',
        start: morning,
        end: DateTime(2030, 5, 20, 9),
        duration: const Duration(hours: 1),
        sourceId: watch,
        sourceName: 'Watch',
        heartRate: [
          HeartRatePoint(morning, 100),
          HeartRatePoint(DateTime(2030, 5, 20, 9), 100),
        ],
      );
      expect(heartRateCurve(even), const [Offset(0, 0.5), Offset(1, 0.5)]);
    });
  });

  testWidgets('daily values are on their own tab', (tester) async {
    health.allSamples = {
      HealthKind.restingHeartRate: [sample(morning, 50)],
      HealthKind.hrv: [sample(morning, 61)],
      HealthKind.weight: [sample(morning, 70.25)],
      HealthKind.vo2max: [sample(morning, 45.5)],
    };
    health.sleep = [
      entry(
        DateTime(2030, 5, 19, 23),
        length: const Duration(hours: 7, minutes: 5),
      ),
    ];
    health.stepsFrom = {DateTime(2030, 5, 20): 12345};
    await open(tester);
    await tester.tap(find.text('Daily values'));
    await tester.pumpAndSettle();
    expect(tester.widget<AppTabBar>(find.byType(AppTabBar)).selected, 1);

    final today = find.widgetWithText(Card, 'Mon, May 20, 2030');
    for (final text in [
      '50 bpm',
      '61 ms',
      '7 h 05 min',
      '70.3 kg',
      '45.5',
      '12,345',
    ]) {
      expect(
        find.descendant(of: today, matching: find.text(text)),
        findsOneWidget,
        reason: text,
      );
    }
    final yesterday = find.widgetWithText(Card, 'Sun, May 19, 2030');
    expect(
      find.descendant(of: yesterday, matching: find.text('–')),
      findsNWidgets(6),
    );
    await tester.scrollUntilVisible(
      find.text('Tue, May 7, 2030'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
  });

  group('reading', () {
    testWidgets('asks for access when the app opens and shows that it reads', (
      tester,
    ) async {
      health.gate = Completer();
      addRun();
      await open(tester, settle: false);
      expect(health.accessRequests, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      health.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Running'), findsOneWidget);
    });

    testWidgets('happens again by pulling down', (tester) async {
      await open(tester);
      expect(find.text('Running'), findsNothing);
      addRun();
      await pullDown(tester);
      expect(find.text('Running'), findsOneWidget);
    });

    testWidgets('happens again when the app comes back from the background', (
      tester,
    ) async {
      await open(tester);
      addRun();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(health.accessRequests, 2);
      expect(find.text('Running'), findsOneWidget);
    });

    testWidgets(
      'does not run twice at the same time, but once more afterwards',
      (tester) async {
        health.gate = Completer();
        health.onRead = () {
          // Access is granted only after the first read found nothing.
          if (health.accessRequests == 1) return;
          addRun();
        };
        await open(tester, settle: false);
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pump();
        expect(health.accessRequests, 1);
        health.gate!.complete();
        await tester.pumpAndSettle();
        expect(health.accessRequests, 2);
        expect(find.text('Running'), findsOneWidget);
        await pullDown(tester);
        expect(health.accessRequests, 3);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      },
    );
  });

  group('without access', () {
    testWidgets('empty lists explain how to grant it', (tester) async {
      await open(tester);
      expect(find.text('No activities found'), findsOneWidget);
      expect(
        find.textContaining('Privacy > Apps > RunningMate'),
        findsOneWidget,
      );
      await tester.tap(find.text('Daily values'));
      await tester.pumpAndSettle();
      expect(find.text('No daily values in the last 14 days'), findsOneWidget);
      expect(
        find.textContaining('Privacy > Apps > RunningMate'),
        findsOneWidget,
      );
    });

    testWidgets(
      'a refused request explains how to grant it, until a read succeeds',
      (tester) async {
        health.accessError = const HealthAccessDenied();
        await open(tester);
        expect(
          find.textContaining('Privacy > Apps > RunningMate'),
          findsOneWidget,
        );
        health.accessError = null;
        addRun();
        await pullDown(tester);
        expect(
          find.textContaining('Privacy > Apps > RunningMate'),
          findsNothing,
        );
        expect(find.text('Running'), findsOneWidget);
      },
    );

    testWidgets('a request that failed is not taken for missing access', (
      tester,
    ) async {
      health.accessError = const HealthRequestFailed();
      await open(tester);
      expect(
        find.textContaining('could not be asked for access'),
        findsOneWidget,
      );
      expect(find.textContaining('Privacy > Apps'), findsNothing);
    });

    testWidgets('a failed request shows the reason HealthKit gave', (
      tester,
    ) async {
      health.accessError = const HealthRequestFailed('Missing entitlement.');
      await open(tester);
      expect(
        find.textContaining('could not be asked for access'),
        findsOneWidget,
      );
      expect(find.textContaining('Missing entitlement.'), findsOneWidget);
    });

    testWidgets('another failure is named and keeps what was read before', (
      tester,
    ) async {
      addRun();
      await open(tester);
      health.accessError = const FormatException('broken');
      await pullDown(tester);
      expect(find.textContaining('could not be read'), findsOneWidget);
      expect(find.textContaining('broken'), findsOneWidget);
      expect(find.textContaining('Privacy > Apps'), findsNothing);
      expect(find.text('Running'), findsOneWidget);
    });
  });

  group('what is in Apple Health', () {
    Future<void> openInventory(
      WidgetTester tester, {
      String language = 'en',
    }) async {
      await open(tester, language: language);
      await tester.tap(inventoryButton);
      await tester.pumpAndSettle();
    }

    void addEntries() {
      const hour = Duration(hours: 1);
      health.entries = {
        HealthKind.workouts: [
          [
            for (var day = 1; day <= 3; day++)
              entry(
                DateTime(2030, 5, day),
                length: hour,
                sourceName: 'Run app',
              ),
          ],
        ],
        HealthKind.routes: [
          [entry(DateTime(2030, 5, 1), length: hour, sourceName: 'Run app')],
        ],
        HealthKind.steps: [
          [
            for (var i = 0; i < 1500; i++)
              entry(morning, sourceId: phone, sourceName: 'Phone'),
          ],
        ],
      };
    }

    testWidgets('lists the counts per source, with and without route', (
      tester,
    ) async {
      addEntries();
      await openInventory(tester);
      final app = find.widgetWithText(Card, 'Run app');
      expect(
        find.descendant(of: app, matching: find.text('3')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: app,
          matching: find.text('with route: 1 · without route: 2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: app, matching: find.text('Steps')),
        findsNothing,
      );
      final steps = find.widgetWithText(Card, 'Phone');
      expect(
        find.descendant(of: steps, matching: find.text('1,500')),
        findsOneWidget,
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('counts again by pulling down', (tester) async {
      await openInventory(tester);
      expect(find.text('No entries found'), findsOneWidget);
      expect(
        find.textContaining('Privacy > Apps > RunningMate'),
        findsOneWidget,
      );
      addEntries();
      await pullDown(tester);
      expect(find.text('Run app'), findsOneWidget);
    });

    /// Opens the screen while counting waits, so its progress bar never settles.
    Future<void> openWhileCounting(WidgetTester tester) async {
      health.entriesGate = Completer();
      await open(tester);
      await tester.tap(inventoryButton);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('shows what is being counted and can be left meanwhile', (
      tester,
    ) async {
      await openWhileCounting(tester);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Counting: Activities'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      health.entriesGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('No activities found'), findsOneWidget);
    });

    testWidgets('leaving it stops the reading', (tester) async {
      health.batchTime = const Duration(milliseconds: 100);
      health.entries = {
        HealthKind.heartRate: [
          for (var i = 0; i < 1000; i++) [entry(morning)],
        ],
      };
      await open(tester);
      await tester.tap(inventoryButton);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(health.batchesRead, greaterThan(1));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      final read = health.batchesRead;
      await tester.pump(const Duration(seconds: 1));
      expect(health.batchesRead, read);
    });

    testWidgets('a kind that fails halfway shows no partial count', (
      tester,
    ) async {
      addEntries();
      health.lateEntriesError = (
        HealthKind.steps,
        const FormatException('broken'),
      );
      await openInventory(tester);
      expect(find.text('Run app'), findsOneWidget);
      expect(find.text('Phone'), findsNothing);
      expect(
        find.text('Incomplete: counting stopped at Steps.'),
        findsOneWidget,
      );
    });

    testWidgets('a new count replaces the one still running', (tester) async {
      await openWhileCounting(tester);
      final first = health.entriesGate!;
      health.entriesGate = null;
      addEntries();
      await pullDown(tester);
      expect(find.text('with route: 1 · without route: 2'), findsOneWidget);
      first.complete();
      await tester.pumpAndSettle();
      expect(find.text('with route: 1 · without route: 2'), findsOneWidget);
    });

    testWidgets('keeps the counts so far when a kind cannot be read', (
      tester,
    ) async {
      addEntries();
      health.entriesError = (HealthKind.sleep, const HealthAccessDenied());
      await openInventory(tester);
      expect(find.text('Run app'), findsOneWidget);
      expect(
        find.textContaining('Privacy > Apps > RunningMate'),
        findsOneWidget,
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
      health.entriesError = null;
      await pullDown(tester);
      expect(find.textContaining('Privacy > Apps > RunningMate'), findsNothing);
      expect(find.text('Phone'), findsOneWidget);
    });

    testWidgets('in German', (tester) async {
      addEntries();
      await openInventory(tester, language: 'de');
      expect(find.text('Was in Apple Health steht'), findsOneWidget);
      expect(find.text('mit Strecke: 1 · ohne Strecke: 2'), findsOneWidget);
      expect(find.text('1.500'), findsOneWidget);
    });
  });

  testWidgets('speaks German', (tester) async {
    addRun();
    await open(tester, language: 'de');
    // Title and tab.
    expect(find.text('Aktivitäten'), findsNWidgets(2));
    for (final text in [
      'Tageswerte',
      'Tag',
      'Woche',
      'Monat',
      'Mai 2030',
      '1 Aktivität',
      'Laufen',
      '10,25 km',
      'Mo, 20. Mai · 08:00',
      'Gerade abgeglichen',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await tester.tap(find.text('Laufen'));
    await tester.pumpAndSettle();
    for (final text in [
      'Mai 2030',
      'Mo, 20. Mai · 08:00 Uhr',
      'Distanz',
      '5:51 /km',
      '130 S/min',
      'Max. 160 S/min',
      'Synchronisiert mit',
      'Quelle',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    // As a value, as the only curve of the analysis and above the curve.
    expect(find.text('Herzfrequenz'), findsNWidgets(3));
  });

  testWidgets('explains the access in German', (tester) async {
    await open(tester, language: 'de');
    expect(find.text('Keine Aktivitäten gefunden'), findsOneWidget);
    expect(
      find.textContaining('Datenschutz > Apps > RunningMate'),
      findsOneWidget,
    );
  });

  testWidgets('falls back to English for other languages', (tester) async {
    await open(tester, language: 'fr');
    expect(find.text('No activities found'), findsOneWidget);
  });
}
