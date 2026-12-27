import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/splits.dart';
import 'package:runningmate_companion/training/matching.dart';
import 'package:runningmate_companion/training/paces.dart';
import 'package:runningmate_companion/training/plan.dart';
import 'package:runningmate_companion/training/training.dart';

import 'made_up_plans.dart';

/// The cases of `app/src-tauri/src/training/matching.rs` and `paces.rs`, with the same results, and
/// the bounds in between.
void main() {
  Planned session(
    String day,
    SessionKind kind,
    double kilometers, {
    PaceRange? pace = (fast: 300, slow: 330),
    Structure? structure,
    bool isSkipped = false,
    String? activity,
    bool isUnlinked = false,
  }) => Planned(
    day: DateTime.parse(day),
    kind: kind,
    kilometers: kilometers,
    pace: pace,
    structure: structure,
    isSkipped: isSkipped,
    activity: activity,
    isUnlinked: isUnlinked,
  );

  MatchedRun run(int id, String day, double kilometers, double? pace) =>
      MatchedRun(
        id: '$id',
        day: DateTime.parse(day),
        kilometers: kilometers,
        pace: pace,
        bpm: 140,
      );

  group('which run did which session', () {
    test('same day first, then a day off', () {
      final sessions = [
        session('2026-11-16', SessionKind.easy, 8),
        session('2026-11-18', SessionKind.easy, 8),
        session('2026-11-20', SessionKind.long, 15),
      ];
      // Monday's run, two on Wednesday and Thursday's run that Friday's session takes.
      final runs = [
        run(1, '2026-11-16', 8, 320),
        run(2, '2026-11-18', 4, 320),
        run(3, '2026-11-18', 7.5, 320),
        run(4, '2026-11-19', 14, 320),
      ];
      expect(assign(sessions, runs), [0, 2, 3]);
    });

    test('a run is never taken twice', () {
      final sessions = [
        session('2026-11-16', SessionKind.easy, 8),
        session('2026-11-17', SessionKind.easy, 8),
      ];
      // Monday's session is earlier but Tuesday's has the run on its own day.
      expect(assign(sessions, [run(1, '2026-11-17', 8, 320)]), [null, 0]);
    });

    test('links by hand win', () {
      final sessions = [
        session('2026-11-16', SessionKind.easy, 8, activity: '2'),
        session('2026-11-17', SessionKind.easy, 8, isUnlinked: true),
        session('2026-11-18', SessionKind.easy, 8, isSkipped: true),
      ];
      final runs = [
        run(1, '2026-11-16', 8, 320),
        run(2, '2026-11-19', 8, 320),
        run(3, '2026-11-17', 8, 320),
        run(4, '2026-11-18', 8, 320),
      ];
      expect(assign(sessions, runs), [1, null, null]);
    });

    test('two days off is too far, and of two as close the first counts', () {
      final sessions = [session('2026-11-16', SessionKind.easy, 8)];
      expect(assign(sessions, [run(1, '2026-11-18', 8, 320)]), [null]);
      expect(
        assign(sessions, [
          run(1, '2026-11-15', 7, 320),
          run(2, '2026-11-17', 9, 320),
        ]),
        [0],
      );
    });

    test('of two sessions on one day the first takes its run first', () {
      final sessions = [
        session('2026-11-16', SessionKind.easy, 8),
        session('2026-11-16', SessionKind.easy, 7),
      ];
      expect(assign(sessions, [run(1, '2026-11-16', 7, 320)]), [0, null]);
    });

    test('a clock change is no day', () {
      expect(daysBetween(DateTime(2030, 3, 31), DateTime(2030, 3, 30)), 1);
      expect(daysBetween(DateTime(2030, 4), DateTime(2030, 3, 31)), 1);
      expect(daysBetween(DateTime(2030, 10, 28), DateTime(2030, 10, 27)), 1);
      expect(daysBetween(DateTime(2027), DateTime(2026, 12, 31)), 1);
    });
  });

  group('how a run did', () {
    final today = DateTime(2026, 11, 20);
    Verdict verdict(
      Planned session,
      MatchedRun? run, {
      double? work,
      int? zoneTwo,
    }) => check(
      session,
      run,
      today: today,
      workPace: work,
      zoneTwo: zoneTwo,
    ).verdict;
    final easy = session('2026-11-16', SessionKind.easy, 8);
    Verdict ofEasy(double kilometers, double? pace, [int? zoneTwo]) =>
        verdict(easy, run(1, '2026-11-16', kilometers, pace), zoneTwo: zoneTwo);

    test('an easy one', () {
      expect(ofEasy(8, 315), Verdict.done);
      // Faster than 4:50 /km on an easy day, too long, or above zone 2.
      expect(ofEasy(8, 280), Verdict.tooHard);
      expect(ofEasy(12, 320), Verdict.tooHard);
      expect(ofEasy(8, 320, 135), Verdict.tooHard);
      expect(ofEasy(5, 320), Verdict.partial);
    });

    test('at the bounds it did as planned', () {
      expect(ofEasy(8, 290), Verdict.done);
      expect(ofEasy(8, 289.9), Verdict.tooHard);
      expect(ofEasy(8, null), Verdict.done);
      expect(ofEasy(8, 320, 140), Verdict.done);
      expect(ofEasy(6.4, 320), Verdict.done);
      expect(ofEasy(6.39, 320), Verdict.partial);
      expect(ofEasy(10.4, 320), Verdict.done);
      expect(ofEasy(10.41, 320), Verdict.tooHard);
      // A long run cannot be too long.
      final long = session('2026-11-16', SessionKind.long, 8);
      expect(verdict(long, run(1, '2026-11-16', 12, 320)), Verdict.done);
      expect(verdict(long, run(1, '2026-11-16', 12, 280)), Verdict.tooHard);
    });

    test('without a run', () {
      expect(verdict(easy, null), Verdict.missed);
      expect(
        verdict(session('2026-11-20', SessionKind.easy, 8), null),
        Verdict.planned,
      );
      expect(
        verdict(
          session('2026-11-16', SessionKind.easy, 8, isSkipped: true),
          null,
        ),
        Verdict.skipped,
      );
    });

    test('one with fast parts', () {
      final intervals = session(
        '2026-11-17',
        SessionKind.intervals,
        10,
        pace: (fast: 230, slow: 240),
      );
      final done = run(2, '2026-11-17', 10, 290);
      expect(verdict(intervals, done, work: 238), Verdict.done);
      expect(verdict(intervals, done, work: 255), Verdict.done);
      expect(verdict(intervals, done, work: 262), Verdict.tooEasy);
      // Hard sessions go above zone 2 on purpose.
      expect(verdict(intervals, done, work: 238, zoneTwo: 135), Verdict.done);
    });

    test('a race measured a little short is done', () {
      final race = session('2026-11-15', SessionKind.race, 10);
      expect(verdict(race, run(3, '2026-11-15', 9.8, 270)), Verdict.done);
      expect(verdict(race, run(3, '2026-11-15', 9.7, 270)), Verdict.done);
      expect(verdict(race, run(3, '2026-11-15', 9.6, 270)), Verdict.partial);
    });
  });

  test('the work of a session is as many of the fastest splits', () {
    Split split(double pace, [double kilometers = 1]) => Split(
      bpm: 0,
      pace: pace,
      speed: null,
      power: (perKg: 0, fixed: 0),
      seconds: 0,
      kilometers: kilometers,
    );
    // The short last one does not count, nor one without a pace.
    final splits = [split(6), split(4), split(5), split(3, 0.5), split(0)];
    expect(bestSplits(splits, 1), 240);
    expect(bestSplits(splits, 2), 270);
    expect(bestSplits(splits, 9), 300);
    expect(bestSplits([split(3, 0.5)], 1), null);

    int work(
      Structure? structure, {
      PaceRange? pace = (fast: 230, slow: 250),
    }) => workSplits(
      session(
        '2026-11-17',
        SessionKind.intervals,
        10,
        pace: pace,
        structure: structure,
      ),
    );
    expect(work(null), 1);
    expect(work((reps: 5, metres: 1000, seconds: null, rest: 90)), 5);
    expect(work((reps: 6, metres: 400, seconds: null, rest: 90)), 2);
    expect(work((reps: 1, metres: 400, seconds: null, rest: 90)), 1);
    expect(work((reps: 2, metres: null, seconds: 600, rest: 90)), 5);
    expect(
      work((reps: 2, metres: null, seconds: 660, rest: 90), pace: null),
      4,
    );
  });

  test('paces match the tables of Daniels', () {
    String clock(double seconds) =>
        '${seconds.round() ~/ 60}:${'${seconds.round() % 60}'.padLeft(2, '0')}';
    final paces = pacesOf(50);
    expect(clock(paces.easy.fast), '5:07');
    expect(clock(paces.easy.slow), '5:38');
    expect(paces.marathon.fast + 5, closeTo(271, 4));
    expect(paces.threshold.fast, closeTo(253, 4));
    expect(paces.interval.fast, closeTo(233, 4));
    expect(paces.repetition.fast, closeTo(220, 5));
    // 5 km in 19:57 and 10 km in 50:03.
    expect(raceTime(50, 5), closeTo(1197, 5));
    expect(raceTime(40, 10), closeTo(3003, 10));
  });

  group('a plan', () {
    TrainingPlan plan(Map<String, Object?> value, [String id = 'p']) =>
        TrainingPlan.tryParse((id: id, changed: 0, value: value))!;
    PlanProgress progress(
      TrainingPlan plan,
      DateTime today, [
      List<Map<String, Object?>> sessions = const [],
    ]) => PlanProgress.of(
      plan,
      [
        for (final (index, value) in sessions.indexed)
          TrainingSession.tryParse((id: '$index', changed: 0, value: value))!,
      ],
      const [],
      readAt: today,
      linked: const {},
      today: today,
      zoneTwo: null,
    );

    test('starts from the slower of what runs and target time say', () {
      double? easy({double? vdot, int? time}) =>
          plan(planOnMac(start: '2026-11-30', vdot: vdot, targetTime: time))
              .paces
              ?.easy
              .fast;
      expect(easy(), null);
      final slow = easy(vdot: 40)!;
      expect(easy(vdot: 40, time: 2700), slow);
      expect(easy(vdot: 60, time: 2700), easy(time: 2700));
      final race = plan(planOnMac(start: '2026-11-30')).racePace!;
      expect((race.fast, race.slow), (267, 273));
      final guessed = plan(planOnMac(start: '2026-11-30', targetTime: null));
      expect(guessed.racePace!.fast, closeTo(raceTime(46, 10) / 10 - 3, 0.001));
      expect(
        plan(planOnMac(start: '2026-11-30', target: 'shape')).racePace,
        null,
      );
    });

    test('is planned, active until its race or last day, then finished', () {
      final race = [
        sessionOnMac('p', '2027-01-24', week: 7, kind: 'race', distance: 10),
      ];
      final ten = plan(planOnMac(start: '2026-11-30'));
      PlanState on(DateTime day, [List<Map<String, Object?>> of = const []]) =>
          progress(ten, day, of).state;
      expect(on(DateTime(2026, 11, 29)), PlanState.planned);
      expect(on(DateTime(2026, 11, 30)), PlanState.active);
      expect(on(DateTime(2027, 1, 24)), PlanState.active);
      expect(on(DateTime(2027, 1, 25)), PlanState.finished);
      expect(
        on(DateTime(2027, 1, 23), [
          sessionOnMac('p', '2027-01-22', week: 7, kind: 'race', distance: 10),
        ]),
        PlanState.finished,
      );
      // Its week, also across the turn of the year.
      for (final (day, week) in [
        (DateTime(2026, 11, 1), 0),
        (DateTime(2026, 12, 6), 0),
        (DateTime(2026, 12, 7), 1),
        (DateTime(2027, 1, 3), 4),
        (DateTime(2027, 1, 4), 5),
        (DateTime(2027, 5), 7),
      ]) {
        expect(progress(ten, day, race).week, week, reason: '$day');
      }
    });

    test('the active one stands first, then the next, then the newest', () {
      final today = DateTime(2026, 12, 24);
      PlanProgress of(String name, String start, {int created = 1}) => progress(
        plan(
          planOnMac(name: name, start: start, weeks: 4, created: created),
          name,
        ),
        today,
      );
      final old = of('old', '2026-06-01');
      final older = of('older', '2026-03-02');
      final next = of('next', '2027-02-01');
      final later = of('later', '2027-05-03');
      final active = of('active', '2026-12-07');
      final again = of('again', '2026-12-07', created: 2);
      List<String> names(List<PlanProgress> plans) => [
        for (final plan in inRow(plans)) plan.plan.name,
      ];
      expect(names([older, later, active, old, next, again]), [
        'again',
        'active',
        'next',
        'later',
        'old',
        'older',
      ]);
      expect(firstPlan([older, later, old, next]), next);
      expect(firstPlan([older, old]), old);
      expect(firstPlan([]), null);
    });

    test('every fourth week before the race is easier if less is planned', () {
      final today = DateTime(2026, 12, 24);
      List<int> easier(String target, num fourth) => [
        for (final week in progress(
          plan(planOnMac(start: '2026-11-30', target: target)),
          today,
          [
            for (var week = 0; week < 8; week++)
              sessionOnMac(
                'p',
                '2026-12-01',
                week: week,
                phase: week == 7 ? 'taper' : 'build',
                distance: week % 4 == 3 ? fourth : 10,
              ),
          ],
        ).weeks)
          if (week.isEasier) week.number,
      ];
      expect(easier('race', 7), [3]);
      expect(easier('race', 10), isEmpty);
      expect(easier('shape', 7), isEmpty);
    });

    test('one this version cannot use is left out', () {
      final good = planOnMac(start: '2026-11-30');
      for (final broken in [
        {...good, 'target': 'swim'},
        {...good, 'start': '2026-02-30'},
        {...good, 'start': 'soon'},
        {...good, 'weeks': 0},
        {...good}..remove('name'),
      ]) {
        expect(
          TrainingPlan.tryParse((id: 'p', changed: 0, value: broken)),
          null,
        );
      }
      final session = sessionOnMac('p', '2026-12-01');
      for (final broken in [
        {...session, 'kind': 'swim'},
        {...session, 'phase': 'other'},
        {...session, 'distance': 0},
        {...session, 'date': '2026-13-01'},
      ]) {
        expect(
          TrainingSession.tryParse((id: 's', changed: 0, value: broken)),
          null,
        );
      }
    });
  });
}
