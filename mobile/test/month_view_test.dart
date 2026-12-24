import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/period.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/month_calendar.dart';
import 'package:runningmate_companion/screens/activity_screen.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';
import 'package:runningmate_companion/texts.dart';
import 'package:runningmate_companion/theme/colors.dart';
import 'package:runningmate_companion/widgets/app_tab_bar.dart';
import 'package:runningmate_companion/widgets/line_icon.dart';

import 'fake_health.dart';

void main() {
  late FakeHealth health;
  late DateTime now;
  setUp(() {
    health = FakeHealth();
    // A Monday; May 2030 has five calendar rows, from April 29 to June 2.
    now = DateTime(2030, 5, 20, 15);
  });

  Future<void> open(
    WidgetTester tester, {
    String language = 'en',
    Brightness brightness = Brightness.light,
    Set<String> newActivities = const {},
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    if (newActivities.isNotEmpty) openedBefore(health, added: newActivities);
    await tester.pumpWidget(CompanionApp(source: health, now: () => now));
    await tester.pumpAndSettle();
  }

  /// Three activities on two days of May, one of them without distance, and one in April.
  void addMay() {
    health.allWorkouts = [
      workout('a', DateTime(2030, 5, 15, 8), distanceMeters: 10000),
      workout(
        'b',
        DateTime(2030, 5, 15, 18),
        sport: 'walking',
        distanceMeters: 6000,
      ),
      workout(
        'c',
        DateTime(2030, 5, 7, 19),
        sport: 'yoga',
        length: const Duration(minutes: 45),
      ),
      workout('april', DateTime(2030, 4, 30, 8), sport: 'biking'),
    ];
  }

  final calendar = find.byType(MonthCalendar);

  /// The cell of a day whose number the calendar shows only once.
  Finder day(int number) =>
      find.descendant(of: calendar, matching: find.text('$number'));

  /// The circle or plain box around the number.
  Container circle(WidgetTester tester, int number) => tester.widget(
    find.ancestor(of: day(number), matching: find.byType(Container)).first,
  );
  BoxDecoration decoration(WidgetTester tester, int number) =>
      circle(tester, number).decoration! as BoxDecoration;
  double opacity(WidgetTester tester, int number) => tester
      .widget<Opacity>(
        find.ancestor(of: day(number), matching: find.byType(Opacity)).first,
      )
      .opacity;

  Future<void> tapDay(WidgetTester tester, int number) async {
    await tester.tap(day(number));
    await tester.pumpAndSettle();
  }

  /// The sports in the list from top to bottom; scrolls to its end to see all of them.
  Future<List<String>> listed(WidgetTester tester) async {
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final before = position.pixels;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    final sports = [
      for (final tile in tester.widgetList<WorkoutTile>(
        find.byType(WorkoutTile, skipOffstage: false),
      ))
        tile.workout.sport,
    ];
    position.jumpTo(before);
    await tester.pumpAndSettle();
    return sports;
  }

  Future<void> previous(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
  }

  Future<void> refresh(WidgetTester tester) async {
    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pumpAndSettle();
  }

  bool canTurnForward(WidgetTester tester) =>
      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip('Next month'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed !=
      null;

  /// The totals under the calendar, as written.
  List<String> totals(WidgetTester tester) => [
    for (final text in tester.widgetList<RichText>(
      find.descendant(
        of: find.descendant(of: calendar, matching: find.byType(Wrap)),
        matching: find.byType(RichText),
      ),
    ))
      text.text.toPlainText(),
  ];

  group('the calendar', () {
    test('draws a day from 29 without distance to 38 from 32 km on', () {
      for (final (meters, diameter) in [
        (0, 29.0),
        (1000, 29.0),
        (16000, 34.0),
        (31999, 38.0),
        (32000, 38.0),
        (100000, 38.0),
      ]) {
        expect(dayDiameter(meters), diameter, reason: '$meters');
      }
    });

    testWidgets('sizes the circle of a day by all its distance', (
      tester,
    ) async {
      addMay();
      await open(tester);
      // 16 km in two activities, and yoga.
      expect(circle(tester, 15).constraints!.maxWidth, 34);
      expect(circle(tester, 7).constraints!.maxWidth, 29);
      for (final number in [7, 15]) {
        expect(decoration(tester, number).color, AppColors.light.primary);
      }
      expect(decoration(tester, 14).color, isNull);
      expect(decoration(tester, 14).boxShadow, isNull);
    });

    testWidgets('rings today, with or without activities', (tester) async {
      addMay();
      await open(tester);
      expect(decoration(tester, 20).boxShadow, hasLength(2));
      expect(decoration(tester, 20).color, isNull);
      // The 20th of another month is not today.
      await previous(tester);
      expect(decoration(tester, 20).boxShadow, isNull);
    });

    testWidgets('mutes the days to come and those of other months', (
      tester,
    ) async {
      addMay();
      await open(tester);
      Color color(Finder text) => tester.widget<Text>(text).style!.color!;
      expect(color(day(14)), AppColors.light.text);
      expect(color(day(21)), AppColors.light.textMuted);
      // April 30 has an activity, which May neither shows nor counts.
      expect(
        color(day(30).first),
        AppColors.light.textMuted.withValues(alpha: 0.5),
      );
      expect(decoration(tester, 14).color, isNull);
      expect(
        find.descendant(
          of: calendar,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.decoration is BoxDecoration &&
                (widget.decoration! as BoxDecoration).color ==
                    AppColors.light.primary,
          ),
        ),
        findsNWidgets(2),
      );
    });

    testWidgets('has the rows of the month below the weekdays', (tester) async {
      for (final (month, cells, language, weekdays) in [
        (DateTime(2027, 2), 28, 'en', ['Mon', 'Sun']),
        (DateTime(2030, 5), 35, 'de', ['Mo', 'So']),
        (DateTime(2030, 9), 42, 'en', ['Mon', 'Sun']),
      ]) {
        now = month;
        await open(tester, language: language);
        expect(
          find.descendant(
            of: calendar,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Text &&
                  RegExp(r'^\d+$').hasMatch(widget.data ?? ''),
            ),
          ),
          findsNWidgets(cells),
          reason: '$month',
        );
        for (final weekday in weekdays) {
          expect(find.text(weekday), findsOneWidget, reason: weekday);
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('shows the totals of period.dart for the month', (
      tester,
    ) async {
      addMay();
      await open(tester);
      final expected = await readPeriod(health, Period.month(now));
      expect(
        (expected.distanceMeters, expected.duration, expected.activeDays),
        (16000, const Duration(hours: 2, minutes: 45), 2),
      );
      expect(totals(tester), ['16.0 km', '2:45 h', '2 active days']);
    });

    testWidgets('counts a single active day as one', (tester) async {
      health.allWorkouts = [workout('a', DateTime(2030, 5, 15, 8))];
      await open(tester, language: 'de');
      expect(totals(tester), ['0,0 km', '1:00 Std.', '1 aktiver Tag']);
    });

    testWidgets('says each day to VoiceOver', (tester) async {
      final semantics = tester.ensureSemantics();
      addMay();
      await open(tester);
      SemanticsNode node(int number) => tester.getSemantics(day(number));
      expect(
        node(15),
        isSemantics(
          label: 'Wednesday, May 15, 2 activities',
          isButton: true,
          hasTapAction: true,
          isSelected: false,
        ),
      );
      expect(
        node(7),
        isSemantics(label: 'Tuesday, May 7, 1 activity', isButton: true),
      );
      expect(
        node(20),
        isSemantics(
          label: 'Monday, May 20, today, no activity',
          isButton: false,
          hasTapAction: false,
        ),
      );
      // The row of weekdays is not said on its own: every day says its weekday.
      expect(find.semantics.byLabel(RegExp(r'\bMon\b')), findsNothing);
      // The days of April and June are not said.
      expect(find.semantics.byLabel(RegExp('April|June')), findsNothing);

      tester.semantics.tap(
        find.semantics.byLabel(RegExp('^Wednesday, May 15')),
      );
      await tester.pumpAndSettle();
      expect(node(15), isSemantics(isSelected: true));
      expect(await listed(tester), ['walking', 'running']);
      semantics.dispose();
    });

    testWidgets('says each day to VoiceOver in German', (tester) async {
      final semantics = tester.ensureSemantics();
      addMay();
      await open(tester, language: 'de');
      expect(
        tester.getSemantics(day(20)),
        isSemantics(label: 'Montag, 20. Mai, heute, keine Aktivität'),
      );
      expect(
        tester.getSemantics(day(15)),
        isSemantics(label: 'Mittwoch, 15. Mai, 2 Aktivitäten'),
      );
      semantics.dispose();
    });

    testWidgets('grows only a little with very large text', (tester) async {
      addMay();
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      expect(tester.takeException(), isNull);
      final scaler = MediaQuery.textScalerOf(tester.element(day(15)));
      expect(scaler.scale(10), 13);
    });
  });

  group('picking a day', () {
    testWidgets('filters the list until "Show all"', (tester) async {
      addMay();
      await open(tester);
      expect(find.text('3 activities'), findsOneWidget);
      expect(find.text('Show all'), findsNothing);
      expect(opacity(tester, 7), 1);

      await tapDay(tester, 7);
      expect(find.text('Tue, May 7'), findsOneWidget);
      expect(find.text('3 activities'), findsNothing);
      expect(await listed(tester), ['yoga']);
      expect(decoration(tester, 7).boxShadow, hasLength(2));
      expect((opacity(tester, 7), opacity(tester, 15)), (1, 0.45));
      // The totals stay those of the month.
      expect(totals(tester).last, '2 active days');

      await tapDay(tester, 15);
      expect(await listed(tester), ['walking', 'running']);

      await tester.ensureVisible(find.text('Show all'));
      await tester.tap(find.text('Show all'));
      await tester.pumpAndSettle();
      expect(await listed(tester), ['walking', 'running', 'yoga']);
      expect(find.text('Show all'), findsNothing);
      expect(opacity(tester, 7), 1);
    });

    testWidgets('again shows all, and a day without activities does nothing', (
      tester,
    ) async {
      addMay();
      await open(tester);
      await tapDay(tester, 14);
      expect(find.text('3 activities'), findsOneWidget);
      await tapDay(tester, 15);
      await tapDay(tester, 15);
      expect(find.text('3 activities'), findsOneWidget);
    });

    testWidgets('stays while looking at the daily values', (tester) async {
      addMay();
      await open(tester);
      await tapDay(tester, 7);
      await tester.tap(find.text('Daily values'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activities'));
      await tester.pumpAndSettle();
      expect(await listed(tester), ['yoga']);
    });

    testWidgets('ends when the day loses its activities', (tester) async {
      addMay();
      await open(tester);
      await tapDay(tester, 7);
      health.allWorkouts.removeWhere((activity) => activity.id == 'c');
      await refresh(tester);
      expect(find.text('Show all'), findsNothing);
      expect(find.text('2 activities'), findsOneWidget);
      expect(opacity(tester, 15), 1);
    });

    for (final tab in ['Activities', 'Daily values']) {
      testWidgets(
        'stays ended when the day gets activities again, lost on "$tab"',
        (tester) async {
          addMay();
          await open(tester);
          await tapDay(tester, 7);
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
          final yoga = health.allWorkouts.singleWhere(
            (activity) => activity.id == 'c',
          );
          health.allWorkouts.remove(yoga);
          await refresh(tester);
          health.allWorkouts.add(yoga);
          await refresh(tester);
          await tester.tap(find.text('Activities').last);
          await tester.pumpAndSettle();
          expect(find.text('Show all'), findsNothing);
          expect(await listed(tester), ['walking', 'running', 'yoga']);
        },
      );
    }

    testWidgets('ends when another month is shown', (tester) async {
      addMay();
      await open(tester);
      await tapDay(tester, 7);
      await previous(tester);
      expect(find.text('Show all'), findsNothing);
      await next(tester);
      expect(find.text('Show all'), findsNothing);
      expect(find.text('3 activities'), findsOneWidget);
    });
  });

  group('new activities', () {
    final dots = find.descendant(
      of: find.byType(MonthCalendar),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).color ==
                AppColors.light.newDot,
      ),
    );

    /// The sports of the rows with the label.
    List<String> labelled(WidgetTester tester) => [
      for (final tile in tester.widgetList<WorkoutTile>(
        find.ancestor(
          of: find.text('New', skipOffstage: false),
          matching: find.byType(WorkoutTile, skipOffstage: false),
        ),
      ))
        tile.workout.sport,
    ];

    testWidgets('are not marked unless named', (tester) async {
      addMay();
      await open(tester);
      expect(dots, findsNothing);
      expect(labelled(tester), isEmpty);
      expect(find.textContaining(RegExp(r'\bnew\b')), findsNothing);
    });

    testWidgets('have a label, a dot on their day and are counted', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      addMay();
      // Two on one day, and one of April, which May neither shows nor counts.
      await open(tester, newActivities: {'a', 'b', 'april'});
      expect(dots, findsOneWidget);
      // At the top right of the 15th.
      final cell = tester.getRect(
        find.ancestor(of: day(15), matching: find.byType(Stack)).first,
      );
      expect(tester.getRect(dots).top, cell.top + 2);
      expect(tester.getRect(dots).right, cell.right - 5);
      expect(find.text('2 new'), findsOneWidget);
      expect(labelled(tester), ['walking', 'running']);
      expect(
        tester.getSemantics(day(15)),
        isSemantics(label: 'Wednesday, May 15, 2 activities, new'),
      );
      expect(
        tester.getSemantics(day(7)),
        isSemantics(label: 'Tuesday, May 7, 1 activity'),
      );

      // With a picked day "Show all" takes the place of the count.
      await tapDay(tester, 15);
      expect(find.text('2 new'), findsNothing);
      expect(labelled(tester), ['walking', 'running']);
      await tapDay(tester, 7);
      expect(labelled(tester), isEmpty);
      expect(dots, findsOneWidget);
      semantics.dispose();
    });

    testWidgets('are named in German, also with very large text', (
      tester,
    ) async {
      addMay();
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, language: 'de', newActivities: {'b'});
      await tester.scrollUntilVisible(find.text('Neu'), 200);
      expect(find.text('1 neu', skipOffstage: false), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('tapping an activity opens its details', (tester) async {
    addMay();
    await open(tester);
    // A row of the design, with smaller corners than a card.
    final material = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(WorkoutTile).first,
            matching: find.byType(Material),
          )
          .first,
    );
    expect(
      (material.shape! as RoundedRectangleBorder).borderRadius,
      BorderRadius.circular(16),
    );
    await tester.tap(find.text('Walking'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ActivityScreen>(find.byType(ActivityScreen)).activity.id,
      'b',
    );
  });

  group('turning the months', () {
    testWidgets('reads and shows them, up to the current one', (tester) async {
      addMay();
      await open(tester);
      expect(find.text('May 2030'), findsOneWidget);
      expect(canTurnForward(tester), isFalse);

      await previous(tester);
      expect(find.text('April 2030'), findsOneWidget);
      expect(health.workoutRanges.last, (DateTime(2030, 4), DateTime(2030, 5)));
      expect(await listed(tester), ['biking']);
      expect(find.text('1 activity'), findsOneWidget);
      expect(canTurnForward(tester), isTrue);

      await next(tester);
      expect(find.text('May 2030'), findsOneWidget);
      expect(await listed(tester), hasLength(3));
      expect(canTurnForward(tester), isFalse);
    });

    testWidgets('goes across the turn of the year', (tester) async {
      now = DateTime(2031, 1, 10);
      await open(tester);
      await previous(tester);
      expect(find.text('December 2030'), findsOneWidget);
      await next(tester);
      expect(find.text('January 2031'), findsOneWidget);
    });

    testWidgets('follows into a new month unless an older one is shown', (
      tester,
    ) async {
      addMay();
      await open(tester);
      now = DateTime(2030, 6, 1, 9);
      await refresh(tester);
      expect(find.text('June 2030'), findsOneWidget);
      expect(find.text('No activities found'), findsOneWidget);
      expect(totals(tester), ['0.0 km', '0:00 h', '0 active days']);

      await previous(tester);
      now = DateTime(2030, 7, 1, 9);
      await refresh(tester);
      expect(find.text('May 2030'), findsOneWidget);
      expect(canTurnForward(tester), isTrue);
    });

    testWidgets('keeps the shown month until a new one is read', (
      tester,
    ) async {
      addMay();
      await open(tester);
      now = DateTime(2030, 6, 1, 0, 1);
      // Draws the screen again without reading.
      await tester.tap(find.text('Daily values'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activities'));
      await tester.pumpAndSettle();
      expect(find.text('May 2030'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(await listed(tester), hasLength(3));
      expect(canTurnForward(tester), isTrue);

      await previous(tester);
      expect(find.text('April 2030'), findsOneWidget);
    });

    testWidgets('leads from the month that just ended to the new one', (
      tester,
    ) async {
      addMay();
      await open(tester);
      now = DateTime(2030, 6, 1, 0, 1);
      await tester.tap(find.text('Daily values'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activities'));
      await tester.pumpAndSettle();
      await next(tester);
      expect(find.text('June 2030'), findsOneWidget);
      expect(canTurnForward(tester), isFalse);
    });

    /// Starts a read that has not ended yet.
    Future<Completer<void>> startReading(WidgetTester tester) async {
      final gate = health.gate = Completer();
      unawaited(
        tester
            .widget<RefreshIndicator>(find.byType(RefreshIndicator))
            .onRefresh(),
      );
      await tester.pump();
      return gate;
    }

    Future<void> finishReading(
      WidgetTester tester,
      Completer<void> gate,
    ) async {
      health.gate = null;
      gate.complete();
      await tester.pumpAndSettle();
    }

    testWidgets('turns back from the shown month while a new one is read', (
      tester,
    ) async {
      addMay();
      await open(tester);
      now = DateTime(2030, 6, 1, 0, 1);
      final gate = await startReading(tester);
      expect(find.text('May 2030'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pump();
      expect(find.text('April 2030'), findsOneWidget);
      await finishReading(tester, gate);
      expect(find.text('April 2030'), findsOneWidget);
      expect(await listed(tester), ['biking']);

      // An older month was chosen, so it stays.
      await refresh(tester);
      expect(find.text('April 2030'), findsOneWidget);
    });

    testWidgets('turns forward from the shown month while a new one is read', (
      tester,
    ) async {
      addMay();
      await open(tester);
      now = DateTime(2030, 6, 1, 0, 1);
      // Draws the screen again without reading, which frees the way forward.
      await tester.tap(find.text('Daily values'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activities'));
      await tester.pumpAndSettle();
      final gate = await startReading(tester);
      await tester.tap(find.byTooltip('Next month'));
      await tester.pump();
      expect(find.text('June 2030'), findsOneWidget);
      await finishReading(tester, gate);
      expect(find.text('June 2030'), findsOneWidget);
      expect(canTurnForward(tester), isFalse);
    });

    testWidgets('moves into a new month that cannot be read and says why', (
      tester,
    ) async {
      addMay();
      await open(tester);
      now = DateTime(2030, 6, 1, 9);
      health.accessError = const FormatException('broken');
      await refresh(tester);
      expect(find.text('June 2030'), findsOneWidget);
      expect(find.textContaining('could not be read'), findsOneWidget);
      expect(find.byType(WorkoutTile), findsNothing);
    });

    testWidgets('follows again after turning back to the current one', (
      tester,
    ) async {
      await open(tester);
      await previous(tester);
      await next(tester);
      now = DateTime(2030, 6, 1, 9);
      await refresh(tester);
      expect(find.text('June 2030'), findsOneWidget);
    });

    /// Nothing is said about a month that is not read: no circles, totals or "no activity".
    void expectUnknown(WidgetTester tester) {
      expect(find.text('April 2030'), findsOneWidget);
      expect(totals(tester), isEmpty);
      expect(find.byType(WorkoutTile), findsNothing);
      expect(find.text('No activities found'), findsNothing);
      expect(find.textContaining('activit', findRichText: true), findsNothing);
    }

    testWidgets('shows that it reads, also if a read is already running', (
      tester,
    ) async {
      addMay();
      await open(tester);
      health.gate = Completer();
      unawaited(
        tester
            .widget<RefreshIndicator>(find.byType(RefreshIndicator))
            .onRefresh(),
      );
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pump();
      expectUnknown(tester);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      health.gate!.complete();
      health.gate = null;
      await tester.pumpAndSettle();
      expect(await listed(tester), ['biking']);
    });

    testWidgets('says nothing of a read of the month before that fails', (
      tester,
    ) async {
      addMay();
      await open(tester);
      final first = health.gate = Completer();
      unawaited(
        tester
            .widget<RefreshIndicator>(find.byType(RefreshIndicator))
            .onRefresh(),
      );
      await tester.tap(find.byTooltip('Previous month'));
      final second = health.gate = Completer();
      first.completeError(const FormatException('broken'));
      await tester.pump();
      expectUnknown(tester);
      expect(find.textContaining('could not be read'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      second.complete();
      await tester.pumpAndSettle();
      expect(await listed(tester), ['biking']);
    });

    testWidgets('keeps the month turned back to when the left one is read', (
      tester,
    ) async {
      addMay();
      await open(tester);
      final april = health.gate = Completer();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pump();
      await tester.tap(find.byTooltip('Next month'));
      await tester.pump();
      await tapDay(tester, 7);
      final may = health.gate = Completer();
      april.complete();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(totals(tester), isNotEmpty);
      expect(await listed(tester), ['yoga']);

      may.completeError(const FormatException('broken'));
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be read'), findsOneWidget);
      expect(await listed(tester), ['yoga']);
    });

    testWidgets('during the first read leaves its daily values to be seen', (
      tester,
    ) async {
      final first = health.gate = Completer();
      await tester.pumpWidget(CompanionApp(source: health, now: () => now));
      await tester.pump();
      await tester.tap(find.byTooltip('Previous month'));
      final second = health.gate = Completer();
      first.complete();
      await tester.pump();
      await tester.tap(find.text('Daily values'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      second.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('after a failed read shows that it reads, not the old error', (
      tester,
    ) async {
      addMay();
      await open(tester);
      health.accessError = const FormatException('broken');
      await refresh(tester);
      health.accessError = null;
      health.gate = Completer();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pump();
      expectUnknown(tester);
      expect(find.textContaining('could not be read'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      health.gate!.complete();
      await tester.pumpAndSettle();
      expect(await listed(tester), ['biking']);
    });

    testWidgets('that cannot be read shows why and nothing of another month', (
      tester,
    ) async {
      addMay();
      await open(tester);
      health.accessError = const FormatException('broken');
      await previous(tester);
      expect(find.textContaining('could not be read'), findsOneWidget);
      expectUnknown(tester);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('the header', () {
    testWidgets('says how long ago Apple Health was read', (tester) async {
      await open(tester);
      expect(find.text('Updated just now'), findsOneWidget);
      // Without any further read: the screen itself keeps it up to date.
      now = now.add(const Duration(minutes: 4));
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('Updated 4 min ago'), findsOneWidget);

      // A failed read does not count.
      health.accessError = const FormatException('broken');
      await refresh(tester);
      expect(find.text('Updated 4 min ago'), findsOneWidget);
      health.accessError = null;
      await refresh(tester);
      expect(find.text('Updated just now'), findsOneWidget);
    });

    testWidgets('says nothing before anything was read', (tester) async {
      health.accessError = const FormatException('broken');
      await open(tester);
      expect(find.textContaining('Updated'), findsNothing);
      // The calendar is there, without totals.
      expect(calendar, findsOneWidget);
      expect(totals(tester), isEmpty);
      expect(find.text('No activities found'), findsNothing);
    });

    test('writes the time since the read in minutes, hours or as a date', () {
      final readAt = DateTime(2030, 5, 20, 8);
      for (final (ago, english, german) in [
        (const Duration(seconds: -5), 'Updated just now', 'Gerade abgeglichen'),
        (const Duration(seconds: 59), 'Updated just now', 'Gerade abgeglichen'),
        (
          const Duration(minutes: 1),
          'Updated 1 min ago',
          'Abgeglichen vor 1 Min.',
        ),
        (
          const Duration(minutes: 59),
          'Updated 59 min ago',
          'Abgeglichen vor 59 Min.',
        ),
        (const Duration(hours: 1), 'Updated 1 h ago', 'Abgeglichen vor 1 Std.'),
        (
          const Duration(hours: 23),
          'Updated 23 h ago',
          'Abgeglichen vor 23 Std.',
        ),
        (
          const Duration(days: 1),
          'Updated on May 20',
          'Abgeglichen am 20. Mai',
        ),
      ]) {
        final now = readAt.add(ago);
        expect(Texts(const Locale('en')).readAgo(readAt, now), english);
        expect(Texts(const Locale('de')).readAgo(readAt, now), german);
      }
    });

    testWidgets('has the title as a heading for VoiceOver', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      expect(
        tester.getSemantics(find.text('Activities').first),
        isSemantics(label: 'Activities', isHeader: true),
      );
      semantics.dispose();
    });

    testWidgets('its button reads Apple Health again and says how it went', (
      tester,
    ) async {
      await open(tester);
      final button = find.byTooltip('Read Apple Health again');
      expect(
        tester
            .widget<LineIcon>(
              find.descendant(of: button, matching: find.byType(LineIcon)),
            )
            .icon,
        LineIcons.refresh,
      );
      addMay();
      final reads = health.accessRequests;
      health.gate = Completer();
      await tester.tap(button);
      await tester.pump();
      // Busy while it reads: a spinner, and a second tap does nothing.
      expect(
        find.descendant(
          of: button,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      await tester.tap(button);
      health.gate!.complete();
      health.gate = null;
      await tester.pumpAndSettle();
      expect(health.accessRequests, reads + 1);
      // The three of May, the month shown.
      expect(find.text('Updated: 3 activities'), findsOneWidget);
      expect(
        find.descendant(of: button, matching: find.byType(LineIcon)),
        findsOneWidget,
      );
    });

    testWidgets('its button says so when the read fails', (tester) async {
      await open(tester);
      health.accessError = const FormatException('broken');
      await tester.tap(find.byTooltip('Read Apple Health again'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('could not be read'),
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('both tabs show that the first read is running', (tester) async {
    health.gate = Completer();
    await tester.pumpWidget(CompanionApp(source: health, now: () => now));
    await tester.pump();
    for (final tab in ['Activities', 'Daily values']) {
      await tester.tap(find.text(tab).last);
      await tester.pump();
      expect(
        find.byType(CircularProgressIndicator),
        findsOneWidget,
        reason: tab,
      );
      // The activities have their header and calendar already.
      expect(
        calendar,
        tab == 'Activities' ? findsOneWidget : findsNothing,
        reason: tab,
      );
    }
    health.gate!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a failed read is said on the daily values too', (tester) async {
    await open(tester);
    await tester.tap(find.text('Daily values'));
    await tester.pumpAndSettle();
    health.accessError = const FormatException('broken');
    await refresh(tester);
    expect(find.textContaining('could not be read'), findsOneWidget);
  });

  testWidgets('each tab keeps its own place in its list', (tester) async {
    addMay();
    await open(tester);
    ScrollPosition position() =>
        tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    position().jumpTo(100);
    await tester.tap(find.text('Daily values'));
    await tester.pumpAndSettle();
    expect(position().pixels, 0);
    await tester.tap(find.text('Activities'));
    await tester.pumpAndSettle();
    expect(position().pixels, 100);
  });

  testWidgets('day and week can be picked', (tester) async {
    final semantics = tester.ensureSemantics();
    addMay();
    await open(tester);
    for (final label in ['Day', 'Week']) {
      expect(
        tester.getSemantics(find.text(label)),
        isSemantics(
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
        reason: label,
      );
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(calendar, findsNothing);
    }
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(calendar, findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the connections tab leads nowhere yet', (tester) async {
    final semantics = tester.ensureSemantics();
    addMay();
    await open(tester);
    expect(
      tester.getSemantics(find.text('Connections')),
      isSemantics(
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
        hasTapAction: false,
      ),
    );
    await tester.tap(find.text('Connections'));
    await tester.pumpAndSettle();
    expect(calendar, findsOneWidget);
    expect(tester.widget<AppTabBar>(find.byType(AppTabBar)).selected, 0);
    // The other tabs work as before.
    expect(
      tester.getSemantics(find.text('Daily values')),
      isSemantics(isEnabled: true, hasTapAction: true),
    );
    semantics.dispose();
  });

  for (final (brightness, style) in [
    (Brightness.light, SystemUiOverlayStyle.dark),
    (Brightness.dark, SystemUiOverlayStyle.light),
  ]) {
    testWidgets('has a readable status bar in ${brightness.name} mode', (
      tester,
    ) async {
      tester.view.padding = const FakeViewPadding(top: 47);
      await open(tester, brightness: brightness);
      expect(SystemChrome.latestStyle, style);
      // Nothing is under it, also when scrolled.
      expect(tester.getRect(find.byType(ListView)).top, 47);
    });
  }
}
