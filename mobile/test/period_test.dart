import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/period.dart';

import 'fake_health.dart';
import 'time_zone.dart';

void main() {
  late FakeHealth health;
  setUp(() => health = FakeHealth());

  Future<PeriodActivities> read(Period period) async =>
      PeriodActivities(period, await health.workouts(period.start, period.end));
  List<String> ids(PeriodActivities found) => [
    for (final activity in found.activities) activity.id,
  ];
  (int, Duration, int) totals(PeriodActivities found) =>
      (found.distanceMeters, found.duration, found.activeDays);

  group('a period', () {
    test('is a day, a week from Monday or a month', () {
      // A Wednesday.
      final date = DateTime(2030, 5, 15, 17, 30);
      for (final (period, start, end) in [
        (Period.day(date), DateTime(2030, 5, 15), DateTime(2030, 5, 16)),
        (Period.week(date), DateTime(2030, 5, 13), DateTime(2030, 5, 20)),
        (Period.month(date), DateTime(2030, 5), DateTime(2030, 6)),
      ]) {
        expect((period.start, period.end), (start, end));
      }
      // Monday and Sunday belong to the same week.
      for (final day in [13, 19]) {
        expect(
          Period.week(DateTime(2030, 5, day, 23)).start,
          DateTime(2030, 5, 13),
        );
      }
    });

    test('of a week has a number that counts on from week to week', () async {
      for (final zone in ['UTC', 'Europe/Berlin', 'America/New_York']) {
        await inTimeZone(zone, () async {
          var monday = DateTime(1970, 1, 5);
          for (var number = 0; number < 4000; number++) {
            final week = Period.weekNumbered(number);
            expect(week.start, monday);
            expect(Period.weekNumber(monday), number);
            expect(Period.weekNumber(week.days.last), number);
            monday = week.end;
          }
        });
      }
    });

    test('has a calendar row per week it touches', () {
      for (final (month, rows, first, last) in [
        (DateTime(2027, 2), 4, DateTime(2027, 2, 1), DateTime(2027, 2, 28)),
        (DateTime(2030, 5), 5, DateTime(2030, 4, 29), DateTime(2030, 6, 2)),
        (DateTime(2030, 9), 6, DateTime(2030, 8, 26), DateTime(2030, 10, 6)),
      ]) {
        final weeks = Period.month(month).weeks;
        expect(weeks, hasLength(rows), reason: '$month');
        expect(weeks.every((week) => week.length == 7), isTrue);
        expect(weeks.every((week) => week.first.weekday == 1), isTrue);
        expect((weeks.first.first, weeks.last.last), (first, last));
      }
    });
  });

  test('a month reads and counts only its own activities', () async {
    health.allWorkouts = [
      workout('before', DateTime(2030, 4, 30, 23, 59), distanceMeters: 1),
      workout('first', DateTime(2030, 5), distanceMeters: 5000),
      workout('last', DateTime(2030, 5, 31, 23, 59), distanceMeters: 7000),
      workout('after', DateTime(2030, 6), distanceMeters: 1),
    ];
    final found = await read(Period.month(DateTime(2030, 5, 15)));
    expect(ids(found), ['last', 'first']);
    expect(totals(found), (12000, const Duration(hours: 2), 2));
  });

  test('a day can be taken from the activities of a month', () async {
    health.allWorkouts = [
      workout('a', DateTime(2030, 5, 14, 8), distanceMeters: 1000),
      workout('b', DateTime(2030, 5, 15, 8), distanceMeters: 2000),
    ];
    final month = await read(Period.month(DateTime(2030, 5)));
    final day = PeriodActivities(
      Period.day(DateTime(2030, 5, 15)),
      month.activities,
    );
    expect(ids(day), ['b']);
    expect(day.distanceMeters, 2000);
  });

  test('a week and a month across the turn of the year', () async {
    health.allWorkouts = [
      workout('old', DateTime(2030, 12, 31, 10), distanceMeters: 3000),
      workout('new', DateTime(2031, 1, 1, 10), distanceMeters: 4000),
    ];
    final week = await read(Period.week(DateTime(2031, 1, 1)));
    expect(
      (week.period.start, week.period.end),
      (DateTime(2030, 12, 30), DateTime(2031, 1, 6)),
    );
    expect(ids(week), ['new', 'old']);
    expect(week.distanceMeters, 7000);
    final december = Period.month(DateTime(2030, 12, 31));
    expect(december.end, DateTime(2031));
    expect(ids(await read(december)), ['old']);
    expect(ids(await read(Period.month(DateTime(2031)))), ['new']);
  });

  test('two activities on one day are one active day', () async {
    health.allWorkouts = [
      workout(
        'a',
        DateTime(2030, 5, 15, 8),
        distanceMeters: 5000,
        duration: const Duration(minutes: 30),
      ),
      workout('b', DateTime(2030, 5, 15, 18), distanceMeters: 2000),
    ];
    final found = await read(Period.day(DateTime(2030, 5, 15)));
    expect(ids(found), ['b', 'a']);
    expect(totals(found), (7000, const Duration(minutes: 90), 1));
  });

  test('an activity across midnight counts for the day it starts on', () async {
    health.allWorkouts = [
      // Sunday night into Monday.
      workout('a', DateTime(2030, 5, 19, 23, 30), distanceMeters: 8000),
    ];
    for (final (period, count) in [
      (Period.day(DateTime(2030, 5, 19)), 1),
      (Period.day(DateTime(2030, 5, 20)), 0),
      (Period.week(DateTime(2030, 5, 19)), 1),
      (Period.week(DateTime(2030, 5, 20)), 0),
    ]) {
      expect((await read(period)).activeDays, count, reason: '${period.start}');
    }
  });

  test('an activity without distance counts its time and day', () async {
    health.allWorkouts = [
      workout('a', DateTime(2030, 5, 15, 8), sport: 'yoga'),
    ];
    final found = await read(Period.week(DateTime(2030, 5, 15)));
    expect(totals(found), (0, const Duration(hours: 1), 1));
  });

  test('a period without activities', () async {
    expect(totals(await read(Period.month(DateTime(2030, 5)))), (
      0,
      Duration.zero,
      0,
    ));
  });

  test('a test in another time zone leaves the own one as it was', () async {
    Duration offset() => DateTime(2030, 7).timeZoneOffset;
    final own = offset();
    await inTimeZone('Pacific/Kiritimati', () async {
      expect(offset(), const Duration(hours: 14));
    });
    expect(offset(), own);
  });

  // Summer time begins and ends on these Sundays. Each test sets its time zone itself: the
  // machines that run the tests are often in one without clock changes.
  for (final (name, hours, changes) in [
    (
      'to',
      23,
      [('Europe/Berlin', 2030, 3, 31), ('America/New_York', 2030, 3, 10)],
    ),
    (
      'from',
      25,
      [('Europe/Berlin', 2030, 10, 27), ('America/New_York', 2030, 11, 3)],
    ),
  ]) {
    for (final (zone, year, monthOfYear, dayOfMonth) in changes) {
      test('days at the change $name daylight saving time in $zone', () {
        return inTimeZone(zone, () async {
          // Local times, so only built once the zone is set.
          final date = DateTime(year, monthOfYear, dayOfMonth);
          final next = DateTime(year, monthOfYear, dayOfMonth + 1);
          expect(next.difference(date), Duration(hours: hours));
          health.allWorkouts = [
            workout('early', date),
            workout('late', DateTime(date.year, date.month, date.day, 23, 30)),
            workout('next', next),
          ];
          final day = await read(Period.day(date));
          expect((day.period.start, day.period.end), (date, next));
          expect(ids(day), ['late', 'early']);

          final week = await read(Period.week(date));
          expect(week.period.days, [
            for (var i = 6; i >= 0; i--)
              DateTime(date.year, date.month, date.day - i),
          ]);
          expect(week.period.end, next);
          expect(week.activeDays, 1);

          final month = await read(Period.month(date));
          expect(month.period.days.map((day) => (day.day, day.hour)), [
            for (var i = 1; i <= month.period.days.length; i++) (i, 0),
          ]);
          expect(month.period.days.last.month, date.month);
          expect(
            month.period.weeks.expand((week) => week).map((day) => day.hour),
            everyElement(0),
          );
          expect(month.activeDays, next.month == date.month ? 2 : 1);
        });
      });
    }
  }
}
