import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:runningmate_companion/health/period.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/activity_screen.dart';
import 'package:runningmate_companion/screens/calendar_strip.dart';
import 'package:runningmate_companion/screens/day_timeline.dart';
import 'package:runningmate_companion/screens/messages.dart';
import 'package:runningmate_companion/screens/month_calendar.dart';
import 'package:runningmate_companion/screens/no_activity.dart';
import 'package:runningmate_companion/screens/period_card.dart';
import 'package:runningmate_companion/screens/route_map.dart';
import 'package:runningmate_companion/screens/week_chart.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';
import 'package:runningmate_companion/texts.dart';
import 'package:runningmate_companion/theme/colors.dart';

import 'fake_health.dart';
import 'geist.dart';
import 'time_zone.dart';

void main() {
  late FakeHealth health;
  late DateTime now;
  setUpAll(initializeDateFormatting);
  setUp(() {
    health = FakeHealth();
    // A Thursday; its week is May 20 to 26.
    now = DateTime(2030, 5, 23, 15);
  });

  Future<void> open(
    WidgetTester tester, {
    String? view = 'Week',
    String language = 'en',
    Set<String> newActivities = const {},
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    if (newActivities.isNotEmpty) openedBefore(health, added: newActivities);
    await tester.pumpWidget(CompanionApp(source: health, now: () => now));
    await tester.pumpAndSettle();
    if (view != null) {
      await tester.tap(find.text(view));
      await tester.pumpAndSettle();
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester, String view) =>
      tap(tester, find.text(view));

  void leaveAndReturn(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  Future<void> comeBack(WidgetTester tester) async {
    leaveAndReturn(tester);
    await tester.pumpAndSettle();
  }

  final list = find.byType(ListView);
  final card = find.byType(PeriodCard);
  final strip = find.byType(CalendarStrip);
  final timeline = find.byType(DayTimeline);

  String title(WidgetTester tester) => tester.widget<PeriodCard>(card).title;

  DateTime picked(WidgetTester tester) =>
      tester.widget<CalendarStrip>(strip).selected;

  /// The totals of the card of a week or month, as written.
  List<String> totals(WidgetTester tester) => [
    for (final text in tester.widgetList<RichText>(
      find.descendant(
        of: find.descendant(of: card, matching: find.byType(Wrap)),
        matching: find.byType(RichText),
      ),
    ))
      text.text.toPlainText(),
  ];

  Finder bar(int day) => find.byKey(ValueKey(('bar', DateTime(2030, 5, day))));

  Color barColor(WidgetTester tester, int day) =>
      (tester.widget<Container>(bar(day)).decoration! as BoxDecoration).color!;

  /// The day of May in the chart of the week.
  Finder chartDay(int day) =>
      find.descendant(of: card, matching: find.text('$day'));

  Finder stripDay(int day) =>
      find.descendant(of: strip, matching: find.text('$day'));

  Finder inTimeline(String text) =>
      find.descendant(of: timeline, matching: find.textContaining(text));

  /// The sports of the listed activities from the top, also of those further down.
  Future<List<String>> listed(WidgetTester tester) async {
    await tester.drag(list, const Offset(0, -3000));
    await tester.pumpAndSettle();
    final sports = [
      for (final tile in tester.widgetList<WorkoutTile>(
        find.byType(WorkoutTile, skipOffstage: false),
      ))
        tile.workout.sport,
    ];
    await tester.drag(list, const Offset(0, 3000));
    await tester.pumpAndSettle();
    return sports;
  }

  /// Monday 6.1 km, Wednesday 31.6 km, Thursday a walk of 3.1 km and yoga without distance, and
  /// a run in the week before.
  void addWeek() {
    health.allWorkouts = [
      workout('mon', DateTime(2030, 5, 20, 7), distanceMeters: 6100),
      workout(
        'wed',
        DateTime(2030, 5, 22, 14),
        sport: 'biking',
        distanceMeters: 31600,
      ),
      workout(
        'walk',
        DateTime(2030, 5, 23, 8, 30),
        sport: 'walking',
        distanceMeters: 3100,
        length: const Duration(minutes: 30),
      ),
      workout('yoga', DateTime(2030, 5, 23, 7), sport: 'yoga'),
      workout('before', DateTime(2030, 5, 19, 9), distanceMeters: 20000),
    ];
  }

  group('the week', () {
    test('has bars by distance relative to its longest day', () {
      expect(barHeight(0, 0), noDistanceBar);
      expect(barHeight(0, 31600), noDistanceBar);
      expect(barHeight(1, 31600), 16);
      expect(barHeight(15800, 31600), 58);
      expect(barHeight(31600, 31600), 100);
    });

    test('is named by its days, with the year only when it is another', () {
      final today = DateTime(2026, 12, 24);
      final en = Texts(const Locale('en'));
      final de = Texts(const Locale('de'));
      for (final (monday, english, german) in [
        (DateTime(2026, 12, 21), 'December 21–27', '21.–27. Dezember'),
        (DateTime(2026, 11, 30), 'Nov 30 – Dec 6', '30. Nov. – 6. Dez.'),
        (
          DateTime(2025, 12, 15),
          'December 15–21, 2025',
          '15.–21. Dezember 2025',
        ),
        (
          DateTime(2025, 3, 31),
          'Mar 31 – Apr 6, 2025',
          '31. März – 6. Apr. 2025',
        ),
        (
          DateTime(2026, 12, 28),
          'Dec 28, 2026 – Jan 3, 2027',
          '28. Dez. 2026 – 3. Jan. 2027',
        ),
      ]) {
        final sunday = Period.week(monday).lastDay;
        expect(en.weekRange(monday, sunday, today), english);
        expect(de.weekRange(monday, sunday, today), german);
      }
    });

    testWidgets('shows its bars, totals and activities', (tester) async {
      addWeek();
      await open(tester);
      expect(title(tester), 'May 20–26');
      expect(
        [
          for (final day in [20, 21, 22, 23]) tester.getSize(bar(day)).height,
        ],
        [32, noDistanceBar, 100, 24],
      );
      expect(barColor(tester, 20), AppColors.light.primary);
      expect(barColor(tester, 21), AppColors.light.border);
      for (final km in ['6.1', '31.6', '3.1']) {
        expect(
          find.descendant(of: card, matching: find.text(km)),
          findsOneWidget,
        );
      }
      expect(totals(tester), ['40.8 km', '3:30 h', '3 active days']);
      expect(find.text('4 activities'), findsOneWidget);
      expect(await listed(tester), ['walking', 'yoga', 'biking', 'running']);
    });

    testWidgets('gives an active day without distance a low bar of its own', (
      tester,
    ) async {
      health.allWorkouts = [
        workout('yoga', DateTime(2030, 5, 21, 7), sport: 'yoga'),
      ];
      await open(tester);
      expect(tester.getSize(bar(21)).height, noDistanceBar);
      expect(barColor(tester, 21), AppColors.light.primary);
      expect(totals(tester), ['0.0 km', '1:00 h', '1 active day']);
      await tap(tester, chartDay(21));
      expect(find.text('Show all'), findsOneWidget);
    });

    testWidgets('filters by a tapped day until tapped again or all are shown', (
      tester,
    ) async {
      addWeek();
      await open(tester, newActivities: {'wed', 'walk'});
      expect(find.text('2 new'), findsOneWidget);
      // A day without activities cannot be picked.
      await tap(tester, chartDay(21));
      expect(find.text('Show all'), findsNothing);

      // Today carries a ring; a picked day gets one too, and the others are dimmed.
      BoxBorder? ring(int day) =>
          (tester
                      .widget<Container>(
                        find
                            .ancestor(
                              of: chartDay(day),
                              matching: find.byType(Container),
                            )
                            .first,
                      )
                      .decoration!
                  as BoxDecoration)
              .border;
      double opacity(int day) => tester
          .widget<Opacity>(
            find
                .ancestor(of: chartDay(day), matching: find.byType(Opacity))
                .first,
          )
          .opacity;
      expect((ring(22), ring(23) != null), (null, true));
      await tap(tester, chartDay(22));
      expect(ring(22), isNotNull);
      expect((opacity(22), opacity(23)), (1, 0.45));
      expect(find.text('Wed, May 22'), findsOneWidget);
      expect(find.text('2 new'), findsNothing);
      expect(await listed(tester), ['biking']);
      await tap(tester, chartDay(22));
      expect(await listed(tester), hasLength(4));

      await tap(tester, chartDay(23));
      expect(await listed(tester), ['walking', 'yoga']);
      await tap(tester, find.text('Show all'));
      expect(await listed(tester), hasLength(4));
    });

    testWidgets('tells VoiceOver about its days', (tester) async {
      final semantics = tester.ensureSemantics();
      addWeek();
      await open(tester, newActivities: {'walk'});
      for (final (label, enabled) in [
        ('Monday, May 20, 1 activity, 6.1 km', true),
        ('Tuesday, May 21, no activity', false),
        ('Thursday, May 23, today, 2 activities, 3.1 km, new', true),
      ]) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(label)),
          isSemantics(label: label, isButton: enabled, hasTapAction: enabled),
        );
      }
      expect(find.byTooltip('Previous week'), findsOneWidget);
      expect(find.byTooltip('Next week'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('turns to earlier weeks and back, not past the current one', (
      tester,
    ) async {
      addWeek();
      await open(tester);
      bool canTurnForward() => tester.widget<PeriodCard>(card).onNext != null;
      expect(canTurnForward(), isFalse);
      await tap(tester, chartDay(23));
      await tap(tester, find.byTooltip('Previous week'));
      expect(title(tester), 'May 13–19');
      expect(health.workoutRanges.last, (
        DateTime(2030, 5, 13),
        DateTime(2030, 5, 20),
      ));
      expect(totals(tester), ['20.0 km', '1:00 h', '1 active day']);
      expect(find.text('Show all'), findsNothing);
      expect(canTurnForward(), isTrue);
      await tap(tester, find.byTooltip('Next week'));
      expect(title(tester), 'May 20–26');
      expect(canTurnForward(), isFalse);
      // The day picked before does not come back.
      expect(find.text('Show all'), findsNothing);
    });

    testWidgets('across two months reads and counts all of its days', (
      tester,
    ) async {
      now = DateTime(2030, 6, 1, 12);
      health.allWorkouts = [
        workout('may', DateTime(2030, 5, 27, 9), distanceMeters: 5000),
        workout('june', DateTime(2030, 6, 1, 9), distanceMeters: 7000),
      ];
      await open(tester);
      expect(title(tester), 'May 27 – Jun 2');
      expect(totals(tester), ['12.0 km', '2:00 h', '2 active days']);
    });

    testWidgets('does not take a month that begins the same day for itself', (
      tester,
    ) async {
      // July 2030 begins on a Monday.
      now = DateTime(2030, 7, 3, 12);
      health.allWorkouts = [
        workout('a', DateTime(2030, 7, 2, 9), distanceMeters: 5000),
      ];
      await open(tester, view: null);
      health.gate = Completer();
      await tester.tap(find.text('Week'));
      await tester.pump();
      expect(totals(tester), isEmpty);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      health.gate!.complete();
      await tester.pumpAndSettle();
      expect(totals(tester), ['5.0 km', '1:00 h', '1 active day']);
    });

    testWidgets('without activities explains the access', (tester) async {
      await open(tester);
      expect(find.byType(NothingFound), findsOneWidget);
      expect(totals(tester), ['0.0 km', '0:00 h', '0 active days']);
      expect(tester.getSize(bar(20)).height, noDistanceBar);
    });

    testWidgets('that cannot be read says so', (tester) async {
      await open(tester, view: null);
      health.accessError = Exception('broken');
      await show(tester, 'Week');
      expect(find.textContaining('could not be read'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(totals(tester), isEmpty);
    });
  });

  group('the day', () {
    void addRoute() => health.allRoutes = [
      route(DateTime(2030, 5, 23, 8, 30), const Duration(minutes: 30)),
    ];

    testWidgets('is today, with strip, timeline and its activities', (
      tester,
    ) async {
      addWeek();
      addRoute();
      await open(tester, view: 'Day', newActivities: {'walk'});
      expect(picked(tester), DateTime(2030, 5, 23));
      expect(inTimeline('Thu, May 23'), findsOneWidget);
      expect(inTimeline('3.1 km · 1:30 h'), findsOneWidget);
      // Newest first, with the time alone; only the walk has a route.
      final tiles = find.byType(WorkoutTile);
      expect(
        [
          for (final tile in tester.widgetList<WorkoutTile>(tiles))
            tile.workout.id,
        ],
        ['walk', 'yoga'],
      );
      expect(find.text('8:30\u202fAM'), findsOneWidget);
      expect(find.text('New'), findsOneWidget);
      expect(find.byType(RouteMap), findsOneWidget);
      expect(
        find.descendant(of: tiles.first, matching: find.byType(RouteMap)),
        findsOneWidget,
      );
      // The preview needs no heart rate.
      expect(health.heartRateReads, 0);
      expect(find.byType(NoActivity), findsNothing);
      await tap(tester, find.text('Walking'));
      expect(find.byType(ActivityScreen), findsOneWidget);
    });

    testWidgets('can be another of the strip, not one after today', (
      tester,
    ) async {
      addWeek();
      await open(tester, view: 'Day');
      final reads = health.accessRequests;
      await tap(tester, stripDay(22));
      expect(find.text('Wed, May 22'), findsOneWidget);
      expect(find.byType(WorkoutTile), findsOneWidget);
      // Its week was read already.
      expect(health.accessRequests, reads);
      await tap(tester, stripDay(24));
      expect(picked(tester), DateTime(2030, 5, 22));
    });

    testWidgets('marks the days with activities in the strip', (tester) async {
      final semantics = tester.ensureSemantics();
      addWeek();
      await open(tester, view: 'Day');
      for (final label in [
        'Monday, May 20, 1 activity',
        'Tuesday, May 21, no activity',
        'Thursday, May 23, 2 activities',
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      semantics.dispose();
    });

    testWidgets('does not read a route again without another read', (
      tester,
    ) async {
      addWeek();
      addRoute();
      await open(tester, view: 'Day');
      final reads = health.routeReads;
      await tap(tester, stripDay(23));
      expect(health.routeReads, reads);
    });

    testWidgets('does not show the route of another day', (tester) async {
      addWeek();
      addRoute();
      await open(tester, view: 'Day');
      expect(find.byType(RouteMap), findsOneWidget);
      await tap(tester, stripDay(22));
      expect(find.byType(RouteMap), findsNothing);
    });

    testWidgets('without activity says so', (tester) async {
      addWeek();
      await open(tester, view: 'Day');
      await tap(tester, stripDay(21));
      expect(find.byType(NoActivity), findsOneWidget);
      expect(timeline, findsNothing);
      expect(find.byType(NothingFound), findsNothing);
    });

    testWidgets('in a week without any explains the access', (tester) async {
      await open(tester, view: 'Day');
      expect(find.byType(NothingFound), findsOneWidget);
      expect(find.byType(NoActivity), findsNothing);
      expect(timeline, findsNothing);
    });

    testWidgets('does not call a day empty before it is read', (tester) async {
      await open(tester, view: null);
      health.gate = Completer();
      await tester.tap(find.text('Day'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(NoActivity), findsNothing);
      expect(find.byType(NothingFound), findsNothing);
      health.gate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('that cannot be read says so', (tester) async {
      await open(tester, view: null);
      health.accessError = Exception('broken');
      await show(tester, 'Day');
      expect(find.textContaining('could not be read'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(NoActivity), findsNothing);
    });

    testWidgets('picks the same weekday when the strip is paged', (
      tester,
    ) async {
      addWeek();
      await open(tester, view: 'Day');
      await tester.fling(strip, const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
      expect(picked(tester), DateTime(2030, 5, 16));
      // What is below belongs to that day: nothing was on it, but on the Sunday of its week.
      expect(find.byType(NoActivity), findsOneWidget);
      // Forward from a Saturday: that of the current week is after today, so it is today.
      await tap(tester, stripDay(18));
      await tester.fling(strip, const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(picked(tester), DateTime(2030, 5, 23));
    });

    testWidgets('of another year names it', (tester) async {
      now = DateTime(2031, 1, 2, 12);
      health.allWorkouts = [workout('a', DateTime(2030, 12, 31, 9))];
      await open(tester, view: 'Day');
      await tap(tester, stripDay(31));
      expect(inTimeline('Tue, Dec 31 2030'), findsOneWidget);
    });

    testWidgets('keeps a route when scrolled away and reads it again after '
        'another read', (tester) async {
      health.allWorkouts = [
        for (var hour = 0; hour < 24; hour++)
          workout('$hour', DateTime(2030, 5, 23, hour)),
      ];
      await open(tester, view: 'Day');
      final first = health.routeReads;
      // Moved as by a finger, with a frame between its steps.
      Future<void> scroll(double by) async {
        await tester.timedDrag(list, Offset(0, by), const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }

      await scroll(-1400);
      final further = health.routeReads;
      expect(further, greaterThan(first));
      // Not so far that it pulls down to read again.
      await scroll(1100);
      expect(health.routeReads, further);
      // The strip that was scrolled away comes back with its week, not with another one.
      await scroll(300);
      await tester.drag(list, const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(picked(tester), DateTime(2030, 5, 23));
      await comeBack(tester);
      expect(health.routeReads, greaterThan(further));
    });

    testWidgets('says when a route cannot be read, until it can', (
      tester,
    ) async {
      addWeek();
      addRoute();
      health.routesError = Exception('broken');
      await open(tester, view: 'Day');
      expect(find.textContaining('could not be read'), findsNWidgets(2));
      expect(find.byType(RouteMap), findsNothing);
      health.routesError = null;
      await comeBack(tester);
      expect(find.byType(RouteMap), findsOneWidget);
      expect(find.textContaining('could not be read'), findsNothing);
      // A route read before stays.
      health.routesError = Exception('broken');
      await comeBack(tester);
      expect(find.byType(RouteMap), findsOneWidget);
      expect(find.textContaining('could not be read'), findsNothing);
    });
  });

  group('the timeline', () {
    DateTime at(int hour, [int minute = 0]) =>
        DateTime(2030, 5, 23, hour, minute);

    test('runs from 6 to 22 and wider for what lies before or after', () {
      ({int from, int to}) scale(DateTime start) =>
          dayScale([workout('a', start)]);
      expect(dayScale(const []), (from: 6, to: 22));
      expect(scale(at(6)), (from: 6, to: 22));
      expect(scale(at(5, 59)), (from: 5, to: 22));
      expect(scale(at(21)), (from: 6, to: 22));
      expect(scale(at(21, 1)), (from: 6, to: 23));
      expect(scale(at(0)), (from: 0, to: 22));
      // Across midnight it ends at midnight.
      expect(scale(at(23, 30)), (from: 6, to: 24));
      expect(dayScale([workout('a', at(5)), workout('b', at(22, 30))]), (
        from: 5,
        to: 24,
      ));
    });

    test('ends an activity not before its start when the clocks go back', () {
      return inTimeZone('Europe/Berlin', () async {
        // 2:50 summer time; half an hour later it is 2:20.
        final start = DateTime.utc(2026, 10, 25, 0, 50).toLocal();
        final hours = hoursOf(
          workout('a', start, length: const Duration(minutes: 30)),
        );
        expect(hours.to, hours.from);
      });
    });

    test('names its ends and about every quarter between', () {
      expect(scaleHours((from: 6, to: 22)), [6, 10, 14, 18, 22]);
      expect(scaleHours((from: 5, to: 22)), [5, 10, 15, 22]);
      expect(scaleHours((from: 0, to: 24)), [0, 6, 12, 18, 24]);
      final de = Texts(const Locale('de'));
      expect(de.hourOfDay(6, atEnd: true), '6 Uhr');
      expect(de.hourOfDay(10, atEnd: false), '10');
      expect(de.hourOfDay(24, atEnd: true), '24 Uhr');
    });

    Finder mark(String id) => find.byKey(ValueKey(('mark', id)));

    testWidgets(
      'marks each activity where it was, in the colour of its sport',
      (tester) async {
        final semantics = tester.ensureSemantics();
        health.allWorkouts = [
          workout('run', at(10), length: const Duration(hours: 4)),
          workout(
            'short',
            at(21, 59),
            sport: 'walking',
            length: const Duration(minutes: 1),
          ),
        ];
        await open(tester, view: 'Day');
        final line = tester.getRect(
          find.ancestor(of: mark('run'), matching: find.byType(Stack)).first,
        );
        expect(tester.getRect(mark('run')).left, line.left + line.width / 4);
        expect(tester.getRect(mark('run')).width, line.width / 4);
        // Wide enough to see, and inside the timeline.
        expect(tester.getRect(mark('short')).width, 6);
        expect(tester.getRect(mark('short')).right, closeTo(line.right, 0.01));
        final box = tester.widget<DecoratedBox>(
          find.descendant(
            of: mark('short'),
            matching: find.byType(DecoratedBox),
          ),
        );
        expect(
          (box.decoration as BoxDecoration).color,
          AppColors.light.walking,
        );
        expect(
          find.bySemanticsLabel(
            'Timeline from 6\u202fAM to 10\u202fPM: '
            'Running 10:00\u202fAM to 2:00\u202fPM, '
            'Walking 9:59\u202fPM to 10:00\u202fPM',
          ),
          findsOneWidget,
        );
        for (final hour in ['6', '10', '2', '6', '10']) {
          expect(inTimeline(hour), findsWidgets);
        }
        semantics.dispose();
      },
    );
  });

  group('switching', () {
    testWidgets('keeps the picked day and what was turned to', (tester) async {
      addWeek();
      await open(tester);
      await tap(tester, chartDay(22));
      await show(tester, 'Day');
      expect(picked(tester), DateTime(2030, 5, 22));
      await show(tester, 'Week');
      expect(find.text('Show all'), findsNothing);
      await show(tester, 'Month');
      await tap(tester, find.byTooltip('Previous month'));
      // The last day of April, and the week of that one.
      await show(tester, 'Week');
      expect(title(tester), 'Apr 29 – May 5');
      await show(tester, 'Day');
      expect(picked(tester), DateTime(2030, 4, 30));
      await show(tester, 'Month');
      expect(
        tester.widget<MonthCalendar>(find.byType(MonthCalendar)).month.start,
        DateTime(2030, 4),
      );
    });

    testWidgets('from a picked day of the month shows that day', (
      tester,
    ) async {
      addWeek();
      await open(tester, view: null);
      await tap(
        tester,
        find.descendant(
          of: find.byType(MonthCalendar),
          matching: find.text('19'),
        ),
      );
      await show(tester, 'Week');
      expect(title(tester), 'May 13–19');
    });
  });

  testWidgets('day, week and month show the same totals for the same days', (
    tester,
  ) async {
    // All in the week of May 20, so that the week and the month hold the same days.
    addWeek();
    health.allWorkouts.removeWhere((activity) => activity.id == 'before');
    await open(tester, view: null);
    final month = totals(tester);
    expect(month, ['40.8 km', '3:30 h', '3 active days']);
    await show(tester, 'Week');
    expect(totals(tester), month);
    // The days add up to them.
    await show(tester, 'Day');
    for (final (day, written) in [
      (20, '6.1 km · 1:00 h'),
      (22, '31.6 km · 1:00 h'),
      (23, '3.1 km · 1:30 h'),
    ]) {
      await tap(tester, stripDay(day));
      expect(inTimeline(written), findsOneWidget);
    }
  });

  group('what is shown moves on with the clock', () {
    testWidgets('from today to the next day', (tester) async {
      await open(tester, view: 'Day');
      now = DateTime(2030, 5, 27, 8);
      await comeBack(tester);
      expect(picked(tester), DateTime(2030, 5, 27));
      // The strip turns to the new week.
      expect(stripDay(27), findsOneWidget);
    });

    testWidgets('but not from an earlier day that was picked', (tester) async {
      await open(tester, view: 'Day');
      await tap(tester, stripDay(21));
      now = DateTime(2030, 5, 27, 8);
      await comeBack(tester);
      expect(picked(tester), DateTime(2030, 5, 21));
    });

    testWidgets(
      'from the current week, also with an earlier day of it picked',
      (tester) async {
        await open(tester, view: 'Day');
        await tap(tester, stripDay(21));
        await show(tester, 'Week');
        now = DateTime(2030, 5, 24, 8);
        await comeBack(tester);
        await show(tester, 'Day');
        expect(picked(tester), DateTime(2030, 5, 21));
        await show(tester, 'Week');
        now = DateTime(2030, 5, 27, 8);
        await comeBack(tester);
        expect(title(tester), 'May 27 – Jun 2');
      },
    );

    testWidgets('but not from a week turned to', (tester) async {
      await open(tester);
      await tap(tester, find.byTooltip('Previous week'));
      now = DateTime(2030, 5, 27, 8);
      await comeBack(tester);
      expect(title(tester), 'May 13–19');
    });

    testWidgets('unless something else was picked during the read', (
      tester,
    ) async {
      await open(tester, view: 'Day');
      now = DateTime(2030, 5, 24, 8);
      health.gate = Completer();
      leaveAndReturn(tester);
      await tester.pump();
      final reads = health.accessRequests;
      await tester.tap(stripDay(21));
      health.gate!.complete();
      await tester.pumpAndSettle();
      expect(picked(tester), DateTime(2030, 5, 21));
      // The read that was running is for the week of that day: there is no second one.
      expect(health.accessRequests, reads);
    });

    testWidgets('and reads the week of a day picked during the read of the '
        'next one', (tester) async {
      // A Sunday.
      now = DateTime(2030, 5, 26, 20);
      await open(tester, view: 'Day');
      health.allWorkouts = [workout('late', DateTime(2030, 5, 26, 19))];
      now = DateTime(2030, 5, 27, 8);
      health.gate = Completer();
      leaveAndReturn(tester);
      await tester.pump();
      await tester.tap(stripDay(24));
      health.gate!.complete();
      await tester.pumpAndSettle();
      expect(picked(tester), DateTime(2030, 5, 24));
      await tap(tester, stripDay(26));
      expect(find.byType(WorkoutTile), findsOneWidget);
    });
  });

  group('after a failed read', () {
    final failed = find.textContaining('could not be read');

    testWidgets('another day or view of the same week tries again', (
      tester,
    ) async {
      addWeek();
      await open(tester, view: null);
      health.accessError = Exception('broken');
      await show(tester, 'Week');
      health.accessError = null;
      await show(tester, 'Day');
      expect(failed, findsNothing);
      expect(timeline, findsOneWidget);

      // Also when what was read before is still there.
      health.accessError = Exception('broken');
      await comeBack(tester);
      expect(failed, findsOneWidget);
      health.accessError = null;
      await tap(tester, stripDay(22));
      expect(failed, findsNothing);
    });

    /// Lets the next read fail, as one of [step] does.
    Future<void> fail(WidgetTester tester, Future<void> Function() step) async {
      health.accessError = Exception('broken');
      await step();
      expect(failed, findsOneWidget);
    }

    testWidgets('going back to the month held reads it again', (tester) async {
      addWeek();
      await open(tester, view: null);
      Future<void> back() => tap(tester, find.byTooltip('Next month'));
      await fail(tester, () => tap(tester, find.byTooltip('Previous month')));
      var reads = health.accessRequests;
      // Still broken: the error comes back instead of passing for read.
      await fail(tester, back);
      expect(health.accessRequests, reads + 1);

      health.accessError = null;
      await comeBack(tester);
      await fail(tester, () => tap(tester, find.byTooltip('Previous month')));
      health.accessError = null;
      reads = health.accessRequests;
      await back();
      expect(health.accessRequests, reads + 1);
      expect(failed, findsNothing);
    });

    testWidgets('going back to the view held reads it again', (tester) async {
      addWeek();
      await open(tester, view: null);
      await fail(tester, () => show(tester, 'Week'));
      health.accessError = null;
      final reads = health.accessRequests;
      await show(tester, 'Month');
      expect(health.accessRequests, reads + 1);
      expect(failed, findsNothing);
    });

    for (final view in ['Week', 'Month']) {
      testWidgets('a tap on a day of the $view tries again, once', (
        tester,
      ) async {
        addWeek();
        await open(tester, view: view);
        var reads = health.accessRequests;
        await tap(tester, chartDay(22));
        // Without a failure there is nothing to read.
        expect(health.accessRequests, reads);

        await fail(tester, () => comeBack(tester));
        health.accessError = null;
        health.gate = Completer();
        reads = health.accessRequests;
        await tester.tap(chartDay(20));
        await tester.pump();
        await tester.tap(chartDay(22));
        await tester.pump();
        health.gate!.complete();
        await tester.pumpAndSettle();
        expect(health.accessRequests, reads + 1);
        expect(failed, findsNothing);
      });
    }

    testWidgets('the strip and the routes stay as they are', (tester) async {
      addWeek();
      health.allRoutes = [
        route(DateTime(2030, 5, 23, 8, 30), const Duration(minutes: 30)),
      ];
      await open(tester, view: 'Day');
      final before = tester.state(strip);
      final reads = health.routeReads;
      health.accessError = Exception('broken');
      await comeBack(tester);
      expect(failed, findsOneWidget);
      expect(tester.state(strip), same(before));
      expect(health.routeReads, reads);
      expect(find.byType(RouteMap), findsOneWidget);
    });
  });

  testWidgets('a route stays when an activity comes before its card', (
    tester,
  ) async {
    addWeek();
    health.allRoutes = [
      route(DateTime(2030, 5, 23, 8, 30), const Duration(minutes: 30)),
    ];
    await open(tester, view: 'Day');
    health.allWorkouts.add(workout('later', DateTime(2030, 5, 23, 12)));
    health.routesError = Exception('broken');
    await comeBack(tester);
    expect(find.byType(RouteMap), findsOneWidget);
  });

  testWidgets('week and day fit a narrow iPhone with very large text', (
    tester,
  ) async {
    health.allWorkouts = [
      workout(
        'a',
        DateTime(2030, 5, 23, 5),
        sport: 'high_intensity_interval_training',
        distanceMeters: 100250,
      ),
    ];
    // The font of the test is much wider than that of the app.
    await tester.runAsync(loadGeist);
    // The second accessibility size of iOS.
    tester.platformDispatcher.textScaleFactorTestValue = 1.94;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, view: null, language: 'de');
    tester.view.physicalSize = const Size(375, 812);
    await tester.pumpAndSettle();
    await show(tester, 'Woche');
    expect(tester.takeException(), isNull);
    double top(String text) =>
        tester.getRect(find.textContaining(text).first).top;
    expect(top('aktiver Tag'), greaterThan(top(' km')));
    await show(tester, 'Tag');
    await tester.drag(list, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
