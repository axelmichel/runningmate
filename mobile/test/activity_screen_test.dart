import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/activity_screen.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';
import 'package:runningmate_companion/screens/calendar_strip.dart';
import 'package:runningmate_companion/screens/heart_rate_chart.dart';
import 'package:runningmate_companion/screens/route_map.dart';
import 'package:runningmate_companion/screens/synced_with.dart';
import 'package:runningmate_companion/texts.dart';
import 'package:runningmate_companion/theme/colors.dart';
import 'package:runningmate_companion/theme/theme.dart';
import 'package:runningmate_companion/widgets/line_icon.dart';
import 'package:runningmate_companion/widgets/sport_icon.dart';
import 'package:runningmate_companion/widgets/value_tile.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';

void main() {
  // A Wednesday.
  var now = DateTime(2030, 5, 22, 15);
  final monday = DateTime(2030, 5, 20, 8);
  late FakeHealth health;
  setUp(() {
    health = FakeHealth();
    now = DateTime(2030, 5, 22, 15);
  });

  Future<void> open(
    WidgetTester tester,
    String activity, {
    String language = 'en',
    Size size = const Size(390, 844),
  }) async {
    await tester.runAsync(loadGeist);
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
        mac: noMac,
        tiles: noTiles,
        background: inTest,
        now: () => now,
      ),
    );
    await tester.pumpAndSettle();
    // Below the calendar of the month the row can be further down.
    final row = find.textContaining(activity);
    for (var i = 0; i < 10 && row.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(row.first);
    await tester.pumpAndSettle();
    await tester.tap(row.first);
    await tester.pumpAndSettle();
  }

  Future<void> pullDown(WidgetTester tester) async {
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
  }

  /// Into the background and back.
  Future<void> leaveAndReturn(
    WidgetTester tester, {
    required void Function() meanwhile,
  }) async {
    const away = [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    away.forEach(tester.binding.handleAppLifecycleStateChanged);
    meanwhile();
    for (final state in [...away.reversed.skip(1), AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  Finder day(int number) => find.descendant(
    of: find.byType(CalendarStrip),
    matching: find.text('$number'),
  );

  Future<void> tapDay(WidgetTester tester, int number) async {
    await tester.tap(day(number));
    await tester.pumpAndSettle();
  }

  Future<void> page(WidgetTester tester, double distance) async {
    await tester.drag(find.byType(PageView), Offset(distance, 0));
    await tester.pumpAndSettle();
  }

  Future<void> weekBack(WidgetTester tester) => page(tester, 300);

  /// To the week of April 10, a Wednesday, which only the first read of all activities reaches.
  Future<void> toApril10(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await weekBack(tester);
    }
  }

  Future<void> weekOn(WidgetTester tester) => page(tester, -300);

  SemanticsNode dayNode(WidgetTester tester, int number) =>
      tester.getSemantics(day(number));

  List<String> tiles(WidgetTester tester) => [
    for (final tile in tester.widgetList<ValueTile>(find.byType(ValueTile)))
      '${tile.label} ${tile.value} ${tile.unit ?? ''}'.trim(),
  ];

  group('the calendar strip', () {
    setUp(() {
      health.allWorkouts = [
        workout('mon', monday, distanceMeters: 5000),
        workout(
          'evening',
          DateTime(2030, 5, 21, 18),
          sport: 'yoga',
          length: const Duration(minutes: 30),
        ),
        workout(
          'morning',
          DateTime(2030, 5, 21, 7),
          sport: 'walking',
          distanceMeters: 3000,
        ),
        workout(
          'before',
          DateTime(2030, 5, 15, 7),
          sport: 'biking',
          distanceMeters: 20000,
        ),
      ];
    });

    testWidgets('shows the week of the activity and picks other days', (
      tester,
    ) async {
      await open(tester, '5.00 km');
      expect(find.text('May 2030'), findsOneWidget);
      for (var number = 20; number <= 26; number++) {
        expect(day(number), findsOneWidget);
      }
      expect(find.text('Mon, May 20 · 8:00\u202fAM'), findsOneWidget);
      expect(find.byTooltip('Previous activity'), findsNothing);
      expect(find.byTooltip('Next activity'), findsNothing);

      // The first one of the day.
      await tapDay(tester, 21);
      expect(find.text('Tue, May 21 · 7:00\u202fAM'), findsOneWidget);

      await tapDay(tester, 22);
      expect(find.text('No activity'), findsOneWidget);
      expect(find.byType(ValueTile), findsNothing);
      expect(find.text('Synced with'), findsNothing);

      await tapDay(tester, 20);
      expect(find.text('Mon, May 20 · 8:00\u202fAM'), findsOneWidget);
      // Has not come yet.
      await tapDay(tester, 23);
      expect(find.text('Mon, May 20 · 8:00\u202fAM'), findsOneWidget);
    });

    testWidgets('switches between the activities of a day', (tester) async {
      await open(tester, 'Yoga');
      // The one tapped, not the first one of the day.
      expect(find.text('Tue, May 21 · 6:00\u202fPM'), findsOneWidget);
      expect(find.text('Yoga · 30:00'), findsOneWidget);
      expect(find.text(' · 2/2'), findsOneWidget);
      expect(find.text('Walking · 3.00 km'), findsNothing);

      final reads = health.routeReads;
      await tester.tap(find.byTooltip('Previous activity'));
      await tester.pumpAndSettle();
      expect(find.text('Walking · 3.00 km'), findsOneWidget);
      expect(find.text(' · 1/2'), findsOneWidget);
      expect(find.text('Tue, May 21 · 7:00\u202fAM'), findsOneWidget);
      expect(tester.widget<SportIcon>(find.byType(SportIcon)).sport, 'walking');
      expect(health.routeReads, reads + 1);

      // Tapping its day again changes nothing.
      await tester.tap(find.byTooltip('Next activity'));
      await tester.pumpAndSettle();
      await tapDay(tester, 21);
      expect(find.text('Tue, May 21 · 6:00\u202fPM'), findsOneWidget);
    });

    testWidgets('shows the first activity of another day picked', (
      tester,
    ) async {
      await open(tester, 'Yoga');
      await tapDay(tester, 20);
      expect(find.byTooltip('Next activity'), findsNothing);
      await tapDay(tester, 21);
      expect(find.text('Walking · 3.00 km'), findsOneWidget);
      expect(find.text(' · 1/2'), findsOneWidget);
    });

    testWidgets('pages through the weeks and keeps what is shown', (
      tester,
    ) async {
      await open(tester, '5.00 km');
      health.workoutRanges.clear();
      // The current week is the last one.
      await weekOn(tester);
      expect(day(20), findsOneWidget);

      await weekBack(tester);
      expect(find.text('Mon, May 20 · 8:00\u202fAM'), findsOneWidget);
      await weekBack(tester);
      await weekBack(tester);
      // Its Monday is April 29.
      expect(find.text('April 2030'), findsOneWidget);
      await weekOn(tester);
      await weekOn(tester);
      await tapDay(tester, 15);
      expect(find.text('Wed, May 15 · 7:00\u202fAM'), findsOneWidget);
      expect(tiles(tester), contains('Speed (average) 20.0 km/h'));
      // All of it is stored.
      expect(health.workoutRanges, isEmpty);
    });

    testWidgets('names the month of the day picked in a week with two', (
      tester,
    ) async {
      await open(tester, '5.00 km');
      for (var i = 0; i < 3; i++) {
        await weekBack(tester);
      }
      await tapDay(tester, 1);
      expect(find.text('May 2030'), findsOneWidget);
      await tapDay(tester, 30);
      expect(find.text('April 2030'), findsOneWidget);
    });

    testWidgets('marks days with activities and tells VoiceOver', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester, '5.00 km');
      void expectDay(
        int number,
        String label, {
        bool selected = false,
        bool enabled = true,
        Color? dot,
      }) {
        expect(
          dayNode(tester, number),
          isSemantics(
            label: label,
            isButton: true,
            isSelected: selected,
            hasEnabledState: true,
            isEnabled: enabled,
            hasTapAction: enabled,
          ),
        );
        final cell = find
            .ancestor(of: day(number), matching: find.byType(Column))
            .first;
        final marks = tester.widgetList<Container>(
          find.descendant(of: cell, matching: find.byType(Container)),
        );
        expect(
          [for (final mark in marks) (mark.decoration! as BoxDecoration).color],
          [?dot],
          reason: label,
        );
      }

      const colors = AppColors.light;
      expectDay(
        20,
        'Monday, May 20, 1 activity',
        selected: true,
        dot: colors.onPrimary,
      );
      expectDay(21, 'Tuesday, May 21, 2 activities', dot: colors.primary);
      expectDay(22, 'Wednesday, May 22, no activity');
      expectDay(23, 'Thursday, May 23', enabled: false);

      // As VoiceOver taps.
      tester.semantics.tap(find.semantics.byLabel(RegExp('^Tuesday')));
      await tester.pumpAndSettle();
      expect(find.text('Tue, May 21 · 7:00\u202fAM'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('does not call a week empty before it is read', (tester) async {
      final semantics = tester.ensureSemantics();
      health.allWorkouts.add(workout('april', DateTime(2030, 4, 10, 7)));
      final gate = health.historyGate = Completer<void>();
      await open(tester, '5.00 km');
      await toApril10(tester);
      expect(dayNode(tester, 10).label, 'Wednesday, April 10');
      await tester.tap(day(10));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('No activity'), findsNothing);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Wed, Apr 10 · 7:00\u202fAM'), findsOneWidget);
      expect(find.text('No route'), findsOneWidget);
      expect(dayNode(tester, 11).label, 'Thursday, April 11, no activity');
      semantics.dispose();
    });

    testWidgets('does not keep the opened activity waiting for older ones', (
      tester,
    ) async {
      final gate = health.historyGate = Completer<void>();
      await open(tester, '5.00 km');
      expect(find.text('No route'), findsOneWidget);
      // It can also be left meanwhile.
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      gate.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('never shows the details of another activity', (tester) async {
      health.allRoutes = [route(monday, const Duration(hours: 1))];
      await open(tester, '5.00 km');
      expect(find.byType(RouteMap), findsOneWidget);
      final gate = health.detailsGate = Completer<void>();
      await tester.tap(day(21));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Tue, May 21 · 7:00\u202fAM'), findsOneWidget);
      expect(tiles(tester), contains('Distance 3.00 km'));
      expect(find.byType(RouteMap), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('No route'), findsOneWidget);
    });

    testWidgets('pulling down reads the week shown and that of the day', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester, '5.00 km');
      await weekBack(tester);
      health.allWorkouts = [
        workout('mon', monday, distanceMeters: 6000),
        workout('new', DateTime(2030, 5, 14, 8), distanceMeters: 1000),
      ];
      await pullDown(tester);
      expect(find.text('6.00 km'), findsOneWidget);
      expect(dayNode(tester, 14).label, 'Tuesday, May 14, 1 activity');
      expect(dayNode(tester, 15).label, 'Wednesday, May 15, no activity');
      semantics.dispose();
    });

    testWidgets('says when a week cannot be read, until it can', (
      tester,
    ) async {
      health.allWorkouts.add(workout('april', DateTime(2030, 4, 10, 7)));
      health.historyError = const HealthAccessDenied();
      await open(tester, '5.00 km');
      expect(find.textContaining('Privacy > Apps'), findsOneWidget);
      // What was read before stays.
      expect(find.text('Mon, May 20 · 8:00\u202fAM'), findsOneWidget);
      await toApril10(tester);
      await tapDay(tester, 10);
      expect(find.text('No activity'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      health.historyError = null;
      await pullDown(tester);
      expect(find.textContaining('Privacy > Apps'), findsNothing);
      expect(find.text('Wed, Apr 10 · 7:00\u202fAM'), findsOneWidget);
    });

    testWidgets(
      'keeps what is stored when pulling down fails, until it works',
      (tester) async {
        await open(tester, '5.00 km');
        health.accessError = const HealthAccessDenied();
        await pullDown(tester);
        expect(find.textContaining('Privacy > Apps'), findsOneWidget);
        expect(find.text('Mon, May 20 · 8:00\u202fAM'), findsOneWidget);
        health.accessError = null;
        await pullDown(tester);
        expect(find.textContaining('Privacy > Apps'), findsNothing);
      },
    );

    testWidgets('forgets what was deleted in every week when pulled down', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester, '5.00 km');
      health.allWorkouts.removeWhere((workout) => workout.id == 'before');
      await weekBack(tester);
      // Known from before until it is read again.
      expect(dayNode(tester, 15).label, 'Wednesday, May 15, 1 activity');
      await pullDown(tester);
      expect(dayNode(tester, 15).label, 'Wednesday, May 15, no activity');
      semantics.dispose();
    });

    testWidgets('reads again when back from the background', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, '5.00 km');
      expect(find.text('No route'), findsOneWidget);
      await leaveAndReturn(
        tester,
        meanwhile: () {
          now = DateTime(2030, 5, 23, 9);
          health.allRoutes = [route(monday, const Duration(hours: 1))];
          health.allWorkouts.add(
            workout('new', DateTime(2030, 5, 23, 8), distanceMeters: 7000),
          );
        },
      );
      expect(find.byType(RouteMap), findsOneWidget);
      expect(dayNode(tester, 23).label, 'Thursday, May 23, 1 activity');
      await tapDay(tester, 23);
      expect(find.text('7.00 km'), findsOneWidget);

      // No longer once it was left.
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      final reads = health.routeReads;
      await leaveAndReturn(tester, meanwhile: () {});
      expect(health.routeReads, reads);
      semantics.dispose();
    });

    testWidgets('stays on its week when scrolled away and back', (
      tester,
    ) async {
      health.allRoutes = [route(monday, const Duration(hours: 1))];
      health.allSamples[HealthKind.heartRate] = [sample(monday, 140)];
      await open(tester, '5.00 km', size: const Size(375, 500));
      for (var i = 0; i < 3; i++) {
        await weekBack(tester);
      }
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(find.byType(CalendarStrip, skipOffstage: false), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(find.text('April 2030'), findsOneWidget);
      expect(day(29), findsOneWidget);
    });

    testWidgets('says once why neither activities nor details can be read', (
      tester,
    ) async {
      await openedBefore(health, added: const {});
      health.accessError = const HealthAccessDenied();
      health.routesError = const HealthAccessDenied();
      await open(tester, '5.00 km');
      expect(find.textContaining('Privacy > Apps'), findsOneWidget);
      expect(find.text('Mon, May 20 · 8:00\u202fAM'), findsOneWidget);
      expect(find.text('5.00 km'), findsOneWidget);
    });

    testWidgets('shows an activity from after the clock of the iPhone', (
      tester,
    ) async {
      health.allWorkouts = [
        workout('later', DateTime(2030, 5, 23, 8), distanceMeters: 5000),
      ];
      await open(tester, '5.00 km');
      expect(day(23), findsOneWidget);
      expect(find.text('Thu, May 23 · 8:00\u202fAM'), findsOneWidget);
    });
  });

  testWidgets('pulling down reads activity and details again', (tester) async {
    health.allWorkouts = [workout('a', monday, distanceMeters: 5000)];
    await open(tester, '5.00 km');
    expect(find.text('No route'), findsOneWidget);
    health.allWorkouts = [workout('a', monday, distanceMeters: 6000)];
    health.allRoutes = [route(monday, const Duration(hours: 1))];
    await pullDown(tester);
    expect(find.text('6.00 km'), findsOneWidget);
    expect(find.byType(RouteMap), findsOneWidget);

    // Deleted in Apple Health.
    health.allWorkouts = [workout('b', DateTime(2030, 5, 19, 8))];
    await pullDown(tester);
    expect(find.text('No activity'), findsOneWidget);
  });

  group('the values', () {
    void addRoute(List<double?> altitudes) => health.allRoutes = [
      HealthRoute(
        start: monday,
        end: monday.add(const Duration(hours: 1)),
        sourceId: watch,
        sourceName: 'Watch',
        points: [
          for (final (i, altitude) in altitudes.indexed)
            RoutePoint(
              time: monday.add(Duration(seconds: i)),
              latitude: i / 1000,
              longitude: 0,
              altitude: altitude,
            ),
        ],
      ),
    ];

    testWidgets('of a run are all there', (tester) async {
      health.allWorkouts = [
        workout('a', monday, distanceMeters: 10000, energyKcal: 1200),
      ];
      health.allSamples[HealthKind.heartRate] = [sample(monday, 140)];
      addRoute([100, 110, 105, 107]);
      await open(tester, '10.00 km');
      expect(tiles(tester), [
        'Distance 10.00 km',
        'Duration 1:00:00',
        'Pace 6:00 /km',
        'Heart rate 140 bpm',
        'Elevation gain 12 m',
        'Energy 1,200 kcal',
      ]);
      double top(String label) => tester
          .getTopLeft(
            find.ancestor(
              of: find.text(label).first,
              matching: find.byType(ValueTile),
            ),
          )
          .dy;
      expect(top('Duration'), top('Distance'));
      expect(top('Elevation gain'), top('Pace'));
      expect(top('Energy'), greaterThan(top('Pace')));
    });

    testWidgets('that are missing have no tile', (tester) async {
      health.allWorkouts = [workout('a', monday, sport: 'yoga')];
      await open(tester, 'Yoga');
      expect(tiles(tester), ['Duration 1:00:00']);
      expect(find.text('No route'), findsOneWidget);
      expect(find.text('No heart rate'), findsOneWidget);
    });

    testWidgets('wrap instead of overflowing with large text', (tester) async {
      health.allWorkouts = [
        workout('a', monday, distanceMeters: 10000, energyKcal: 1200),
        workout(
          'b',
          DateTime(2030, 5, 20, 18),
          sport: 'high_intensity_interval_training',
          sourceName: 'An app with a very long name for its source',
        ),
      ];
      health.allSamples[HealthKind.heartRate] = [
        sample(monday, 140, sourceId: other, sourceName: 'Another long name'),
      ];
      addRoute([100, 110]);
      for (final scale in [1.94, 3.1]) {
        // The narrowest iPhone.
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await open(
          tester,
          '10,00 km',
          language: 'de',
          size: const Size(320, 568),
        );
        expect(tester.takeException(), isNull, reason: '$scale');
        final found = find.byType(ValueTile);
        final rects = [for (var i = 0; i < 6; i++) tester.getRect(found.at(i))];
        for (final (i, rect) in rects.indexed) {
          expect((rect.left, rect.right), (16, 304));
          if (i > 0) expect(rect.top, greaterThan(rects[i - 1].bottom));
        }
        // The button in the map stays within it, and "Verbinden" on one line.
        final map = tester.getRect(find.byType(RouteMap));
        final openMap = tester.getRect(find.text('Karte öffnen'));
        expect(openMap.left, greaterThan(map.center.dx));
        expect(openMap.height, lessThan(34));
        expect(
          tester.getSize(find.text('Verbinden').first).height,
          lessThan(2 * 14 * scale),
        );
        await tester.tap(find.byTooltip('Nächste Aktivität'));
        await tester.pumpAndSettle();
        expect(find.textContaining('very long name'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$scale');
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('the switch between the activities of a day', () {
    /// [count] runs on the Monday, of 1 km, 2 km and so on.
    void runs(int count) => health.allWorkouts = [
      for (var i = 1; i <= count; i++)
        workout(
          'run$i',
          monday.add(Duration(hours: i)),
          distanceMeters: 1000 * i,
        ),
    ];

    Finder previous(Texts texts) => find.byTooltip(texts.previousActivity);
    Finder next(Texts texts) => find.byTooltip(texts.nextActivity);

    /// Which of the arrows can be tapped, and that the other one is dimmed.
    (bool, bool) arrows(WidgetTester tester, Texts texts) {
      bool isActive(Finder arrow) {
        final button = tester.widget<IconButton>(
          find.ancestor(of: arrow, matching: find.byType(IconButton)),
        );
        final icon = button.icon as LineIcon;
        final isActive = button.onPressed != null;
        expect(icon.color.a, isActive ? 1 : closeTo(0.35, 0.01));
        return isActive;
      }

      return (isActive(previous(texts)), isActive(next(texts)));
    }

    for (final count in [2, 3, 5]) {
      testWidgets('reaches each of $count, without going round', (
        tester,
      ) async {
        runs(count);
        final texts = Texts(const Locale('en'));
        await open(tester, '1.00 km');

        void expectShown(int position) {
          final name = 'Running · $position.00 km';
          expect(find.text(name), findsOneWidget);
          expect(find.text(' · $position/$count'), findsOneWidget);
          expect(tiles(tester), contains('Distance $position.00 km'));
          expect(arrows(tester, texts), (position > 1, position < count));
        }

        expectShown(1);
        await tester.tap(previous(texts));
        await tester.pumpAndSettle();
        expectShown(1);
        for (var position = 2; position <= count; position++) {
          await tester.tap(next(texts));
          await tester.pumpAndSettle();
          expectShown(position);
        }
        await tester.tap(next(texts));
        await tester.pumpAndSettle();
        expectShown(count);
        for (var position = count - 1; position >= 1; position--) {
          await tester.tap(previous(texts));
          await tester.pumpAndSettle();
          expectShown(position);
        }
      });
    }

    testWidgets('counts anew after reading Apple Health again', (tester) async {
      runs(3);
      final texts = Texts(const Locale('en'));
      await open(tester, '2.00 km');
      expect(find.text(' · 2/3'), findsOneWidget);

      health.allWorkouts = [
        workout('early', monday, distanceMeters: 9000),
        ...health.allWorkouts,
      ];
      await pullDown(tester);
      expect(find.text('Running · 2.00 km'), findsOneWidget);
      expect(find.text(' · 3/4'), findsOneWidget);

      // The one shown is gone: the first one of the day.
      health.allWorkouts = [
        for (final activity in health.allWorkouts)
          if (activity.id != 'run2') activity,
      ];
      await pullDown(tester);
      expect(find.text('Running · 9.00 km'), findsOneWidget);
      expect(find.text(' · 1/3'), findsOneWidget);

      health.allWorkouts = [health.allWorkouts.first];
      await pullDown(tester);
      expect(previous(texts), findsNothing);
      expect(next(texts), findsNothing);
    });

    for (final (language, before, after, position) in [
      ('en', 'Previous activity', 'Next activity', '2 of 3'),
      ('fr', 'Activité précédente', 'Activité suivante', '2 sur 3'),
      ('de', 'Vorige Aktivität', 'Nächste Aktivität', '2 von 3'),
    ]) {
      testWidgets('tells VoiceOver what it does, in $language', (tester) async {
        final semantics = tester.ensureSemantics();
        runs(3);
        final texts = Texts(Locale(language));
        await open(
          tester,
          language == 'en' ? '2.00 km' : '2,00 km',
          language: language,
        );
        expect((texts.previousActivity, texts.nextActivity), (before, after));
        for (final arrow in [previous(texts), next(texts)]) {
          expect(
            tester.getSemantics(arrow),
            isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
          );
        }
        final name = texts.activityName(health.allWorkouts[1]);
        expect(find.bySemanticsLabel('$name, $position'), findsOneWidget);

        // As VoiceOver taps.
        tester.semantics.tap(
          find.semantics.byPredicate((node) => node.tooltip == after),
        );
        await tester.pumpAndSettle();
        expect(find.text(' · 3/3'), findsOneWidget);
        expect(
          tester.getSemantics(next(texts)),
          isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
        );
        semantics.dispose();
      });

      testWidgets('stays one line with a long name, in $language', (
        tester,
      ) async {
        runs(3);
        health.allWorkouts[1] = workout(
          'run2',
          monday.add(const Duration(hours: 2)),
          sport: 'high_intensity_interval_training',
          distanceMeters: 2000,
        );
        final texts = Texts(Locale(language));
        // The narrowest iPhone.
        for (final scale in [1.0, 3.1]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await open(
            tester,
            language == 'en' ? '2.00 km' : '2,00 km',
            language: language,
            size: const Size(320, 568),
          );
          final reason = '$scale';
          expect(tester.takeException(), isNull, reason: reason);
          final name = find.text(texts.activityName(health.allWorkouts[1]));
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(of: name, matching: find.byType(RichText)),
          );
          expect(paragraph.didExceedMaxLines, isTrue, reason: reason);
          expect(paragraph.overflow, TextOverflow.ellipsis);
          final position = find.text(' · 2/3');
          expect(tester.getSize(name).height, tester.getSize(position).height);
          Rect button(Finder arrow) => tester.getRect(
            find.ancestor(of: arrow, matching: find.byType(IconButton)),
          );
          final left = button(previous(texts));
          final right = button(next(texts));
          expect((left.left, right.right), (20, 300), reason: reason);
          expect((left.width, right.width), (44, 44), reason: reason);
          expect(tester.getRect(name).left, greaterThanOrEqualTo(left.right));
          expect(
            tester.getRect(position).right,
            lessThanOrEqualTo(right.left),
            reason: reason,
          );
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    for (final (brightness, colors) in [
      (Brightness.light, AppColors.light),
      (Brightness.dark, AppColors.dark),
    ]) {
      testWidgets('has the surface of a switch, ${brightness.name}', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        runs(2);
        await open(tester, '1.00 km');
        final box = tester.widget<Container>(
          find
              .ancestor(
                of: find.byTooltip('Next activity'),
                matching: find.byType(Container),
              )
              .first,
        );
        final decoration = box.decoration! as BoxDecoration;
        expect(decoration.color, colors.surface);
        expect(
          decoration.borderRadius,
          BorderRadius.circular(AppRadius.segmentedOuter),
        );
      });
    }
  });

  group('the route', () {
    /// Of an activity that goes one step to the north every second, or along [places].
    Future<RoutePainter> show(
      WidgetTester tester,
      List<int> seconds, {
      List<(double, double)>? places,
    }) async {
      health.allWorkouts = [workout('a', monday, distanceMeters: 5000)];
      health.allRoutes = [
        HealthRoute(
          start: monday,
          end: monday.add(const Duration(hours: 1)),
          sourceId: watch,
          sourceName: 'Watch',
          points: [
            for (final (i, second) in seconds.indexed)
              RoutePoint(
                time: monday.add(Duration(seconds: second)),
                latitude: places?[i].$1 ?? second / 100000,
                longitude: places?[i].$2 ?? 0,
              ),
          ],
        ),
      ];
      await open(tester, '5.00 km');
      expect(tester.takeException(), isNull);
      return tester
              .widget<CustomPaint>(
                find.descendant(
                  of: find.byType(RouteMap),
                  matching: find.byType(CustomPaint),
                ),
              )
              .painter!
          as RoutePainter;
    }

    testWidgets('with one point is a dot', (tester) async {
      final semantics = tester.ensureSemantics();
      final painter = await show(tester, [0]);
      expect(painter.parts.single, hasLength(1));
      expect(
        find.byType(RouteMap),
        paints
          ..rect(color: AppColors.light.mapGround)
          ..circle(color: AppColors.light.primary),
      );
      expect(find.byType(RouteMap), isNot(paints..path()));
      expect(
        find.bySemanticsLabel('Route with a single point'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('has no line across a gap', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, [0, 1, 2, 600, 601, 602]);
      final line = AppColors.light.primary;
      expect(
        find.byType(RouteMap),
        paints
          ..rect(color: AppColors.light.mapGround)
          ..path(color: line)
          ..path(color: line)
          ..circle(color: AppColors.light.card)
          ..circle(color: line),
      );
      expect(
        find.bySemanticsLabel('Shape of the route, with gaps in the recording'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('stays clear of the button in the map', (tester) async {
      for (final (shape, places) in [
        ('a single place', [(0.0, 0.0)]),
        ('to the north', [(0.0, 0.0), (0.01, 0.0)]),
        ('to the east', [(0.0, 0.0), (0.0, 0.01)]),
        // Starts at the corner where the button is.
        ('wide', [(0.0, 0.04), (0.01, 0.04), (0.01, 0.0), (0.0, 0.0)]),
        ('high', [(0.0, 0.01), (0.04, 0.01), (0.04, 0.0), (0.0, 0.0)]),
      ]) {
        await show(tester, [
          for (var i = 0; i < places.length; i++) i,
        ], places: places);
        final map = tester.getRect(find.byType(RouteMap));
        final button = tester
            .getRect(
              find
                  .ancestor(
                    of: find.text('Open map'),
                    matching: find.byType(Container),
                  )
                  .first,
            )
            .shift(-map.topLeft);
        final drawn = <Rect>[];
        expect(
          find.byType(RouteMap),
          paints..everything((method, arguments) {
            if (method == #drawPath) {
              drawn.add((arguments[0] as Path).getBounds().inflate(2));
            } else if (method == #drawCircle) {
              drawn.add(
                Rect.fromCircle(
                  center: arguments[0] as Offset,
                  radius: (arguments[1] as double) + 2,
                ),
              );
            }
            return true;
          }),
        );
        expect(drawn, isNotEmpty, reason: shape);
        for (final rect in drawn) {
          expect(rect.bottom, lessThan(button.top), reason: shape);
          expect(rect.top, greaterThan(0), reason: shape);
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('without a gap is one line', (tester) async {
      final semantics = tester.ensureSemantics();
      final painter = await show(tester, [0, 1, 2, 3]);
      expect(painter.parts, hasLength(1));
      expect(find.bySemanticsLabel('Shape of the route'), findsOneWidget);
      semantics.dispose();
    });
  });

  testWidgets('the heart rate curve has its colours and a label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    health.allWorkouts = [workout('a', monday, distanceMeters: 5000)];
    for (final (beats, label) in [
      ([100.0, 160.0], 'Heart rate over 1:00:00: 100 to 160 bpm'),
      ([120.0, 120.0], 'Heart rate over 1:00:00: 120 bpm'),
    ]) {
      testStore = memoryStore();
      health.allSamples[HealthKind.heartRate] = [
        for (final (i, bpm) in beats.indexed)
          sample(monday.add(Duration(minutes: 20 * i)), bpm),
      ];
      await open(tester, '5.00 km');
      expect(find.bySemanticsLabel(label), findsOneWidget);
      final painter =
          tester
                  .widget<CustomPaint>(
                    find.descendant(
                      of: find.byType(HeartRateChart),
                      matching: find.byType(CustomPaint),
                    ),
                  )
                  .painter!
              as HeartRatePainter;
      expect(
        (painter.line, painter.grid),
        (AppColors.light.heartRate, AppColors.light.border),
      );
      await tester.pumpWidget(const SizedBox());
    }
    semantics.dispose();
  });

  testWidgets('says only the source under "Synced with" without a Mac', (
    tester,
  ) async {
    health.allWorkouts = [
      workout('a', monday, distanceMeters: 5000, sourceName: 'Run app'),
    ];
    await open(tester, '5.00 km');
    final texts = tester.widgetList<Text>(
      find.descendant(of: find.byType(SyncedWith), matching: find.byType(Text)),
    );
    expect(texts.map((text) => text.data), [
      'Synced with',
      'Apple Health',
      'From Run app',
      'Source',
      'RunningMate on the Mac',
      'Connect',
    ]);
  });

  group('the switch between the activities of a day', () {
    /// [count] runs on the Monday, of 1 km, 2 km and so on.
    void runs(int count) => health.allWorkouts = [
      for (var i = 1; i <= count; i++)
        workout(
          'run$i',
          monday.add(Duration(hours: i)),
          distanceMeters: 1000 * i,
        ),
    ];

    Finder previous(Texts texts) => find.byTooltip(texts.previousActivity);
    Finder next(Texts texts) => find.byTooltip(texts.nextActivity);

    /// Which of the arrows can be tapped, and that the other one is dimmed.
    (bool, bool) arrows(WidgetTester tester, Texts texts) {
      bool isActive(Finder arrow) {
        final button = tester.widget<IconButton>(
          find.ancestor(of: arrow, matching: find.byType(IconButton)),
        );
        final icon = button.icon as LineIcon;
        final isActive = button.onPressed != null;
        expect(icon.color.a, isActive ? 1 : closeTo(0.35, 0.01));
        return isActive;
      }

      return (isActive(previous(texts)), isActive(next(texts)));
    }

    for (final count in [2, 3, 5]) {
      testWidgets('reaches each of $count, without going round', (
        tester,
      ) async {
        runs(count);
        final texts = Texts(const Locale('en'));
        await open(tester, '1.00 km');

        void expectShown(int position) {
          final name = 'Running · $position.00 km';
          expect(find.text(name), findsOneWidget);
          expect(find.text(' · $position/$count'), findsOneWidget);
          expect(tiles(tester), contains('Distance $position.00 km'));
          expect(arrows(tester, texts), (position > 1, position < count));
        }

        expectShown(1);
        await tester.tap(previous(texts));
        await tester.pumpAndSettle();
        expectShown(1);
        for (var position = 2; position <= count; position++) {
          await tester.tap(next(texts));
          await tester.pumpAndSettle();
          expectShown(position);
        }
        await tester.tap(next(texts));
        await tester.pumpAndSettle();
        expectShown(count);
        for (var position = count - 1; position >= 1; position--) {
          await tester.tap(previous(texts));
          await tester.pumpAndSettle();
          expectShown(position);
        }
      });
    }

    testWidgets('counts anew after reading Apple Health again', (tester) async {
      runs(3);
      final texts = Texts(const Locale('en'));
      await open(tester, '2.00 km');
      expect(find.text(' · 2/3'), findsOneWidget);

      health.allWorkouts = [
        workout('early', monday, distanceMeters: 9000),
        ...health.allWorkouts,
      ];
      await pullDown(tester);
      expect(find.text('Running · 2.00 km'), findsOneWidget);
      expect(find.text(' · 3/4'), findsOneWidget);

      // The one shown is gone: the first one of the day.
      health.allWorkouts = [
        for (final activity in health.allWorkouts)
          if (activity.id != 'run2') activity,
      ];
      await pullDown(tester);
      expect(find.text('Running · 9.00 km'), findsOneWidget);
      expect(find.text(' · 1/3'), findsOneWidget);

      health.allWorkouts = [health.allWorkouts.first];
      await pullDown(tester);
      expect(previous(texts), findsNothing);
      expect(next(texts), findsNothing);
    });

    for (final (language, before, after, position) in [
      ('en', 'Previous activity', 'Next activity', '2 of 3'),
      ('fr', 'Activité précédente', 'Activité suivante', '2 sur 3'),
      ('de', 'Vorige Aktivität', 'Nächste Aktivität', '2 von 3'),
    ]) {
      testWidgets('tells VoiceOver what it does, in $language', (tester) async {
        final semantics = tester.ensureSemantics();
        runs(3);
        final texts = Texts(Locale(language));
        await open(
          tester,
          language == 'en' ? '2.00 km' : '2,00 km',
          language: language,
        );
        expect((texts.previousActivity, texts.nextActivity), (before, after));
        for (final arrow in [previous(texts), next(texts)]) {
          expect(
            tester.getSemantics(arrow),
            isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
          );
        }
        final name = texts.activityName(health.allWorkouts[1]);
        expect(find.bySemanticsLabel('$name, $position'), findsOneWidget);

        // As VoiceOver taps.
        tester.semantics.tap(
          find.semantics.byPredicate((node) => node.tooltip == after),
        );
        await tester.pumpAndSettle();
        expect(find.text(' · 3/3'), findsOneWidget);
        expect(
          tester.getSemantics(next(texts)),
          isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
        );
        semantics.dispose();
      });

      testWidgets('stays one line with a long name, in $language', (
        tester,
      ) async {
        runs(3);
        health.allWorkouts[1] = workout(
          'run2',
          monday.add(const Duration(hours: 2)),
          sport: 'high_intensity_interval_training',
          distanceMeters: 2000,
        );
        final texts = Texts(Locale(language));
        // The narrowest iPhone.
        for (final scale in [1.0, 3.1]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await open(
            tester,
            language == 'en' ? '2.00 km' : '2,00 km',
            language: language,
            size: const Size(320, 568),
          );
          final reason = '$scale';
          expect(tester.takeException(), isNull, reason: reason);
          final name = find.text(texts.activityName(health.allWorkouts[1]));
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(of: name, matching: find.byType(RichText)),
          );
          expect(paragraph.didExceedMaxLines, isTrue, reason: reason);
          expect(paragraph.overflow, TextOverflow.ellipsis);
          final position = find.text(' · 2/3');
          expect(tester.getSize(name).height, tester.getSize(position).height);
          Rect button(Finder arrow) => tester.getRect(
            find.ancestor(of: arrow, matching: find.byType(IconButton)),
          );
          final left = button(previous(texts));
          final right = button(next(texts));
          expect((left.left, right.right), (20, 300), reason: reason);
          expect((left.width, right.width), (44, 44), reason: reason);
          expect(tester.getRect(name).left, greaterThanOrEqualTo(left.right));
          expect(
            tester.getRect(position).right,
            lessThanOrEqualTo(right.left),
            reason: reason,
          );
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    for (final (brightness, colors) in [
      (Brightness.light, AppColors.light),
      (Brightness.dark, AppColors.dark),
    ]) {
      testWidgets('has the surface of a switch, ${brightness.name}', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        runs(2);
        await open(tester, '1.00 km');
        final box = tester.widget<Container>(
          find
              .ancestor(
                of: find.byTooltip('Next activity'),
                matching: find.byType(Container),
              )
              .first,
        );
        final decoration = box.decoration! as BoxDecoration;
        expect(decoration.color, colors.surface);
        expect(
          decoration.borderRadius,
          BorderRadius.circular(AppRadius.segmentedOuter),
        );
      });
    }
  });

  group('the route', () {
    testWidgets('has a map only of a route', (tester) async {
      health.allWorkouts = [workout('a', monday, distanceMeters: 5000)];
      for (final hasRoute in [true, false]) {
        testStore = memoryStore();
        health.allRoutes = [
          if (hasRoute) route(monday, const Duration(hours: 1)),
        ];
        await open(tester, '5.00 km', size: const Size(390, 1400));
        expect(find.text('Open map'), hasRoute ? findsOneWidget : findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  testWidgets('its header keeps the background and leads back', (tester) async {
    health.allWorkouts = [workout('a', monday, distanceMeters: 5000)];
    await open(tester, '5.00 km', size: const Size(390, 500));
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    final bar = tester.widget<Material>(
      find
          .descendant(of: find.byType(AppBar), matching: find.byType(Material))
          .first,
    );
    expect(bar.color, AppColors.light.background);
    expect(
      tester.getRect(find.byTooltip('Back')),
      const Rect.fromLTWH(16, 6, 44, 44),
    );
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ActivityScreen), findsNothing);
    expect(find.byType(WorkoutTile), findsOneWidget);
  });

  testWidgets('days are wide enough to tap on a narrow iPhone', (tester) async {
    health.allWorkouts = [workout('a', monday, distanceMeters: 5000)];
    await open(tester, '5.00 km', size: const Size(375, 812));
    final cell = find.ancestor(of: day(20), matching: find.byType(InkWell));
    expect(tester.getSize(cell).width, greaterThanOrEqualTo(44));
  });

  testWidgets('speaks German to VoiceOver', (tester) async {
    final semantics = tester.ensureSemantics();
    health.allWorkouts = [workout('a', monday, distanceMeters: 5000)];
    await open(tester, '5,00 km', language: 'de');
    expect(dayNode(tester, 20).label, 'Montag, 20. Mai, 1 Aktivität');
    await tapDay(tester, 21);
    expect(dayNode(tester, 21).label, 'Dienstag, 21. Mai, keine Aktivität');
    expect(find.text('Keine Aktivität'), findsOneWidget);
    semantics.dispose();
  });
}
