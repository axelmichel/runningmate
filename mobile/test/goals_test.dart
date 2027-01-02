import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/goals/goals.dart';
import 'package:runningmate_companion/health/period.dart';

import 'fake_mac.dart';
import 'time_zone.dart';

/// The rules of the goals, with the examples of the tests in `app/src-tauri/src/db/goals.rs`.
void main() {
  DateTime november(int day, [int hour = 0]) => DateTime(2025, 11, day, hour);

  /// Runs on Mon 3, Wed 5 and Sun 9 November 2025, a ride on Tue 4 and a run on Mon 10.
  final seeded = [
    countedOnMac(november(3, 7)),
    countedOnMac(november(4, 17), sport: 'Cycling', kilometers: 40),
    countedOnMac(november(5, 7), kilometers: 10, seconds: 2900),
    countedOnMac(november(9, 9), kilometers: 21.1, seconds: 7200),
    countedOnMac(november(10, 7), kilometers: 8),
  ];

  GoalProgress progressOf(
    Map<String, Object?> goal,
    DateTime now, {
    List<Map<String, Object?>>? activities,
    Map<DateTime, int> steps = const {},
  }) => GoalProgress(
    Goal.tryParse(goal)!,
    GoalNumbers(
      activities: MacGoals.fromJson({
        'goals': [goal],
        'activities': activities ?? seeded,
      }).activities,
      steps: [
        for (final MapEntry(key: day, value: steps) in steps.entries)
          (day: day, steps: steps),
      ],
    ),
    now,
  );

  /// The first and the last day of every period up to [now], at most 13.
  List<(DateTime, DateTime?)> periods(Map<String, Object?> goal, DateTime now) {
    final progress = progressOf(goal, now);
    return [
      for (final window in [...progress.history, progress.current])
        (window.start, window.end),
    ];
  }

  test('periods follow the calendar', () {
    expect(periods(goalOnMac(start: '2025-11-05'), november(10)), [
      (november(3), november(10)),
      (november(10), november(17)),
    ]);
    final monthly = goalOnMac(period: 'month', start: '2025-01-31');
    expect(periods({...monthly}, DateTime(2025, 3, 5)), [
      (DateTime(2025), DateTime(2025, 2)),
      (DateTime(2025, 2), DateTime(2025, 3)),
      (DateTime(2025, 3), DateTime(2025, 4)),
    ]);
    expect(
      periods(
        goalOnMac(period: 'month', start: '2025-01-31', repeats: false),
        DateTime(2025, 6),
      ),
      [(DateTime(2025), DateTime(2025, 2))],
    );
    expect(
      periods(
        goalOnMac(period: 'year', start: '2025-06-15'),
        DateTime(2026, 2),
      ),
      [(DateTime(2025), DateTime(2026)), (DateTime(2026), DateTime(2027))],
    );
    // The one holding the end date is the last.
    expect(
      periods(
        goalOnMac(
          period: 'days',
          days: 10,
          start: '2025-11-01',
          end: '2025-11-12',
        ),
        DateTime(2026),
      ),
      [(november(1), november(11)), (november(11), november(21))],
    );
    Map<String, Object?> open(String? end) => goalOnMac(
      period: 'open',
      repeats: false,
      start: '2025-11-01',
      end: end,
    );
    expect(periods(open('2025-11-30'), november(5)), [
      (november(1), DateTime(2025, 12)),
    ]);
    expect(periods(open(null), november(5)), [(november(1), null)]);
  });

  group('leaves out', () {
    Map<String, Object?> steps({
      String sport = 'All',
      bool perActivity = false,
      String period = 'week',
      int? days,
      bool repeats = true,
    }) => goalOnMac(
      metric: 'steps',
      target: 8000,
      sport: sport,
      perActivity: perActivity,
      period: period,
      days: days,
      repeats: repeats,
    );
    final most = {
      'usable': goalOnMac(),
      'usable steps of a week': steps(),
      'usable steps of a month': steps(period: 'month', repeats: false),
      'usable steps of a day': steps(period: 'days', days: 1),
      'steps of a sport': steps(sport: 'Walking'),
      'steps in one activity': steps(perActivity: true),
      'steps of a year': steps(period: 'year'),
      'steps of several days': steps(period: 'days', days: 2),
      'steps without a period': steps(period: 'open', repeats: false),
      'metric': goalOnMac(metric: 'floors'),
      'period': goalOnMac(period: 'quarter'),
      'sport': goalOnMac(sport: 'Swimming'),
      'missing': {...goalOnMac()}..remove('spec'),
      'name': goalOnMac(name: ' '),
      'date': goalOnMac(start: 'soon'),
      'end': goalOnMac(start: '2030-01-02', end: '2030-01-01'),
      'target': goalOnMac(target: 0),
      'count in one': goalOnMac(perActivity: true),
      'limit of a total': goalOnMac(metric: 'distance', maxDuration: 60),
      'limit of a time': goalOnMac(
        metric: 'duration',
        perActivity: true,
        maxDuration: 60,
      ),
      'no time': goalOnMac(
        metric: 'distance',
        perActivity: true,
        maxDuration: 0,
      ),
      'no days': goalOnMac(period: 'days', days: 0),
      'too many days': goalOnMac(period: 'days', days: 3651),
      'open repeat': goalOnMac(period: 'open'),
    };
    for (final MapEntry(key: why, value: goal) in most.entries) {
      test('only a goal it cannot use: $why', () {
        expect(
          Goal.tryParse(goal),
          why.startsWith('usable') ? isNotNull : isNull,
        );
      });
    }
  });

  test('an activity of a sport it does not know counts for all sports', () {
    final activities = [countedOnMac(november(3, 7), sport: 'Swimming')];
    double done(String sport) => progressOf(
      goalOnMac(sport: sport, start: '2025-11-03'),
      november(5),
      activities: activities,
    ).current.value;
    expect((done('All'), done('Running')), (1, 0));
  });

  test('a total counts the activities of its sport in the period', () {
    final goal = goalOnMac(start: '2025-11-03');
    final progress = progressOf(goal, november(12, 12));
    expect(progress.status, GoalStatus.active);
    expect((progress.current.value, progress.current.reached), (1, false));
    expect(progress.history.single.value, 3);
    expect(progress.history.single.reached, isTrue);
    expect((progress.achieved, progress.windows, progress.streak), (1, 1, 1));

    // Two runs so far; the one on Sunday is still to come.
    final before = progressOf(goal, november(8, 23));
    expect((before.current.value, before.current.reached), (2, false));
    expect((before.achieved, before.windows, before.streak), (0, 0, 0));
  });

  test('a total just at the target reaches it, whatever the rounding', () {
    final runs = [0.7, 0.1];
    expect(runs.first + runs.last, lessThan(0.8));
    final progress = progressOf(
      goalOnMac(metric: 'distance', target: 0.8, start: '2025-11-03'),
      november(5),
      activities: [
        for (final kilometers in runs)
          countedOnMac(november(3, 7), kilometers: kilometers),
      ],
    );
    expect(progress.current.reached, isTrue);
  });

  test('totals add up distance, time and climb', () {
    GoalProgress of(String sport, String metric, num target, DateTime now) =>
        progressOf(
          goalOnMac(
            sport: sport,
            metric: metric,
            target: target,
            period: 'month',
            repeats: false,
            start: '2025-11-01',
          ),
          now,
        );
    final now = november(20, 12);
    final distance = of('All', 'distance', 80, now);
    expect(distance.current.value, closeTo(84.1, 1e-9));
    expect((distance.status, distance.current.share), (GoalStatus.achieved, 1));
    final time = of('Running', 'duration', 20000, now);
    expect(time.current.value, 3600 + 2900 + 7200 + 3600);
    expect(time.status, GoalStatus.active);
    expect(time.current.share, closeTo(0.865, 1e-9));
    expect(of('Cycling', 'elevation', 100, now).current.value, 50);
    expect(of('Walking', 'elevation', 100, now).current.value, 0);

    // December: the goals for November are over.
    final later = DateTime(2025, 12, 2, 12);
    expect(of('All', 'distance', 80, later).status, GoalStatus.achieved);
    expect(of('Running', 'duration', 20000, later).status, GoalStatus.missed);
  });

  test('one activity has to reach the distance within the time limit', () {
    GoalProgress of(num target, {int? maxDuration}) => progressOf(
      goalOnMac(
        metric: 'distance',
        target: target,
        perActivity: true,
        maxDuration: maxDuration,
        period: 'open',
        repeats: false,
        start: '2025-11-01',
      ),
      november(20, 12),
    );
    // 21.1 km in 7200 s is over the limit.
    final fast = of(10, maxDuration: 3000);
    expect((fast.current.value, fast.status), (10, GoalStatus.achieved));
    expect(of(10, maxDuration: 2900).status, GoalStatus.achieved);
    expect(of(10, maxDuration: 2899).current.value, 0);
    expect(of(21.1).status, GoalStatus.achieved);
    // Not all runs together.
    final far = of(30);
    expect((far.current.value, far.status), (21.1, GoalStatus.active));
    expect(far.current.daysLeft(far.now), isNull);
  });

  test('a week without the target ends the streak, a running one does not', () {
    final goal = goalOnMac(
      metric: 'distance',
      target: 8,
      perActivity: true,
      start: '2025-11-03',
    );
    // The weeks of 3 and 10 November are reached.
    final running = progressOf(goal, november(20, 12));
    expect((running.achieved, running.windows, running.streak), (2, 2, 2));
    // The week of 17 had no run, and that of 24 is still running.
    final broken = progressOf(goal, november(25, 12));
    expect((broken.achieved, broken.windows, broken.streak), (2, 3, 0));
    // A running one that is reached counts.
    final reached = progressOf(goal, november(10, 12));
    expect((reached.achieved, reached.windows, reached.streak), (2, 2, 2));
  });

  test('nothing before the start or after the end counts', () {
    final goal = goalOnMac(
      metric: 'distance',
      target: 100,
      period: 'open',
      repeats: false,
      start: '2025-11-04',
      end: '2025-11-09',
    );
    final over = progressOf(goal, november(20, 12));
    expect(over.current.value, closeTo(31.1, 1e-9));
    expect(over.status, GoalStatus.missed);
    // The end date itself still counts.
    final last = progressOf(goal, november(9, 23));
    expect(
      (last.status, last.current.daysLeft(last.now)),
      (GoalStatus.active, 1),
    );
  });

  test('is upcoming until its start date', () {
    // On a Wednesday, whose week counts in full.
    for (final repeats in [true, false]) {
      final goal = goalOnMac(target: 1, repeats: repeats, start: '2025-11-12');
      final before = progressOf(goal, november(11, 12), activities: []);
      expect(before.status, GoalStatus.upcoming);
      expect(before.current.start, november(10));
      expect(
        progressOf(goal, november(12), activities: []).status,
        GoalStatus.active,
      );
      // The run on Monday reaches it already.
      expect(
        progressOf(goal, november(11, 12)).status,
        repeats ? GoalStatus.upcoming : GoalStatus.achieved,
      );
    }
    final next = progressOf(goalOnMac(start: '2025-12-01'), november(11));
    expect(next.status, GoalStatus.upcoming);
    expect(next.history, isEmpty);
    expect((next.achieved, next.windows, next.streak), (0, 0, 0));
  });

  test('a repeating goal ends on its end date', () {
    final goal = goalOnMac(target: 1, start: '2025-11-03', end: '2025-11-09');
    expect(progressOf(goal, november(9, 23)).status, GoalStatus.active);
    final ended = progressOf(goal, DateTime(2025, 12, 1, 12));
    expect(ended.status, GoalStatus.ended);
    expect(ended.history, isEmpty);
    expect(ended.streak, 1);
  });

  test('shows at most twelve earlier periods but counts them all', () {
    final weekly = goalOnMac(target: 1, start: '2025-01-06');
    final runs = [
      for (var week = 0; week < 20; week++)
        countedOnMac(DateTime(2025, 1, 8 + 7 * week, 8)),
    ];
    for (final (weeks, shown) in [(1, 0), (2, 1), (13, 12), (14, 12)]) {
      final progress = progressOf(
        weekly,
        DateTime(2025, 1, 6 + 7 * weeks - 1, 12),
        activities: runs,
      );
      expect(progress.history, hasLength(shown));
      expect((progress.achieved, progress.streak), (weeks, weeks));
      if (shown > 0) {
        expect(progress.history.last.end, progress.current.start);
      }
    }
  });

  test('finds the period on the screen, also a long gone one', () {
    final now = DateTime(2026, 11, 12);
    final weekly = progressOf(goalOnMac(start: '2025-11-05'), now);
    GoalWindow? inWeek(GoalProgress progress, DateTime day) =>
        progress.windowIn(Period.week(day), PeriodKind.week);
    expect(inWeek(weekly, november(7))!.value, 3);
    expect(inWeek(weekly, now), same(weekly.current));
    expect(inWeek(weekly, november(2)), isNull);
    expect(
      weekly.windowIn(Period.month(DateTime(2026, 6)), PeriodKind.month),
      isNull,
    );
    // Also if it begins on the same day.
    final monthly = progressOf(
      goalOnMac(period: 'month', start: '2025-09-01'),
      now,
    );
    expect(inWeek(monthly, DateTime(2025, 9)), isNull);
    expect(
      monthly.windowIn(Period.month(november(20)), PeriodKind.month)!.value,
      4,
    );
  });

  test('belongs to the day, week or month it is for', () {
    PeriodKind? shownIn(String period, {int? days, bool repeats = true}) =>
        Goal.tryParse(goalOnMac(period: period, days: days, repeats: repeats))!
            .shownIn;
    expect(shownIn('days', days: 1), PeriodKind.day);
    expect(shownIn('week'), PeriodKind.week);
    expect(shownIn('month', repeats: false), PeriodKind.month);
    // These are only shown with all goals.
    expect(shownIn('days', days: 7), isNull);
    expect(shownIn('year'), isNull);
    expect(shownIn('open', repeats: false), isNull);
    final daily = progressOf(
      goalOnMac(target: 1, period: 'days', days: 1, start: '2025-11-01'),
      november(12),
    );
    expect(daily.windowIn(Period.day(november(4)), PeriodKind.day)!.value, 0);
    expect(
      daily.windowIn(Period.day(november(5)), PeriodKind.day)!.reachedAt,
      november(5, 7),
    );
  });

  group('the star', () {
    /// The hours of the activities that have it, of these with an id each.
    List<String> stars(
      Map<String, Object?> goal,
      List<(DateTime, double)> runs, {
      int seconds = 3600,
    }) => [
      ...GoalProgress(
        Goal.tryParse(goal)!,
        GoalNumbers(
          activities: [
            for (final (start, kilometers) in runs)
              (
                sport: GoalSport.running,
                start: start,
                kilometers: kilometers,
                seconds: seconds,
                climbed: 0,
                id: '${start.day}',
              ),
          ],
          steps: [(day: november(3), steps: 100000)],
        ),
        november(20),
      ).hits,
    ];
    final runs = [
      (november(3, 7), 8.0),
      (november(5, 7), 10.0),
      (november(9, 9), 21.1),
      (november(10, 7), 10.0),
    ];

    test('goes to every activity that reached it alone', () {
      final goal = goalOnMac(
        metric: 'distance',
        target: 10,
        perActivity: true,
        start: '2025-11-03',
      );
      expect(stars(goal, runs), ['5', '9', '10']);
      final fast = goalOnMac(
        metric: 'distance',
        target: 10,
        perActivity: true,
        maxDuration: 3000,
        start: '2025-11-03',
      );
      expect(stars(fast, runs), isEmpty);
      expect(stars(fast, runs, seconds: 3000), ['5', '9', '10']);
    });

    test('goes to the activity that filled a total, once a period', () {
      final goal = goalOnMac(
        metric: 'distance',
        target: 10,
        start: '2025-11-03',
      );
      expect(stars(goal, runs), ['5', '10']);
    });

    test('never comes from steps', () {
      final goal = goalOnMac(
        metric: 'steps',
        sport: 'All',
        target: 1,
        start: '2025-11-03',
      );
      expect(stars(goal, runs), isEmpty);
    });
  });

  test('steps count by the day, whatever was run', () {
    final steps = {
      for (var day = 3; day <= 12; day++) november(day): day * 1000,
    };
    GoalProgress of(num target, String period, {int? days, DateTime? now}) =>
        progressOf(
          goalOnMac(
            metric: 'steps',
            sport: 'All',
            target: target,
            period: period,
            days: days,
            start: '2025-11-03',
          ),
          now ?? november(12, 15),
          steps: steps,
        );
    final daily = of(11000, 'days', days: 1);
    expect((daily.current.value, daily.current.reached), (12000, true));
    expect((daily.achieved, daily.windows, daily.streak), (2, 10, 2));
    expect(daily.current.reachedAt, november(12));
    final weekly = of(42000, 'week');
    expect((weekly.current.value, weekly.history.single.value), (33000, 42000));
    // It was full on its last day.
    expect(weekly.history.single.reachedAt, november(9));
    expect(of(80000, 'month').current.share, closeTo(0.9375, 1e-9));
    // Without any there are none, not those of the activities.
    expect(
      progressOf(
        goalOnMac(metric: 'steps', sport: 'All', start: '2025-11-03'),
        november(5),
      ).current.value,
      0,
    );
  });

  test('steps of a day with a clock change count for that day', () async {
    await inTimeZone('Europe/Berlin', () async {
      final sunday = DateTime(2025, 10, 26);
      final progress = progressOf(
        goalOnMac(
          metric: 'steps',
          sport: 'All',
          target: 8000,
          period: 'days',
          days: 1,
          start: '2025-10-25',
        ),
        DateTime(2025, 10, 27, 12),
        steps: {
          DateTime(2025, 10, 25): 1000,
          sunday: 9000,
          DateTime(2025, 10, 27): 2000,
        },
      );
      expect(
        [for (final window in progress.history) window.value],
        [1000, 9000],
      );
      expect(progress.current.value, 2000);
      expect(progress.current.start, DateTime(2025, 10, 27));
    });
  });

  test('counts single days over many years', () {
    final daily = progressOf(
      goalOnMac(target: 1, period: 'days', days: 1, start: '2010-01-01'),
      DateTime(2025, 12, 31, 12),
      activities: [
        for (var day = 0; day < 365 * 16; day += 2)
          countedOnMac(DateTime(2010, 1, 1 + day, 8)),
      ],
    );
    expect((daily.achieved, daily.windows), (365 * 8, 5843));
    expect(daily.history, hasLength(12));
  });

  test('a day with a clock change is one day', () async {
    await inTimeZone('Europe/Berlin', () async {
      // On Sunday, October 26, the clocks go back.
      final goal = goalOnMac(target: 1, start: '2025-10-20');
      final monday = progressOf(goal, DateTime(2025, 10, 20), activities: []);
      expect(monday.current.daysLeft(monday.now), 7);
      final late = DateTime(2025, 10, 26, 23, 30);
      final sunday = progressOf(goal, late, activities: [countedOnMac(late)]);
      expect(sunday.current.daysLeft(sunday.now), 1);
      expect(sunday.current.reached, isTrue);
      expect(sunday.current.end, DateTime(2025, 10, 27));
    });
  });

  group('reached right now', () {
    // Thursday, May 23; its week is May 20 to 26.
    final now = DateTime(2030, 5, 23, 15);
    final ran = [countedOnMac(DateTime(2030, 5, 20, 8))];
    bool reachedNow(Map<String, Object?> goal) =>
        progressOf(goal, now, activities: ran).reachedNow;

    test('is a target reached in the running period', () {
      expect(reachedNow(goalOnMac(target: 1)), isTrue);
      expect(reachedNow(goalOnMac(target: 2)), isFalse);
      expect(
        reachedNow(
          goalOnMac(
            target: 1,
            period: 'open',
            repeats: false,
            start: '2030-05-01',
          ),
        ),
        isTrue,
      );
    });

    test('is not one reached in a period that is over', () {
      final goal = goalOnMac(
        target: 1,
        period: 'open',
        repeats: false,
        start: '2030-05-01',
        end: '2030-05-21',
      );
      expect(progressOf(goal, now, activities: ran).current.reached, isTrue);
      expect(reachedNow(goal), isFalse);
    });

    test('is not one of a goal that ended, though its week goes on', () {
      final goal = goalOnMac(target: 1, end: '2030-05-21');
      expect(progressOf(goal, now, activities: ran).current.reached, isTrue);
      expect(reachedNow(goal), isFalse);
    });
  });
}
