import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/splits.dart';
import 'package:runningmate_companion/health/summary_reader.dart';
import 'package:runningmate_companion/training/baseline.dart';
import 'package:runningmate_companion/training/generator.dart';
import 'package:runningmate_companion/training/matching.dart';
import 'package:runningmate_companion/training/plan.dart';
import 'package:runningmate_companion/training/plan_draft.dart';

import 'fake_health.dart';
import 'made_up_training.dart';
import 'plans_on_desktop.dart';
import 'time_zone.dart';

/// The cases of `generator.rs` and `baseline.rs` in `app/src-tauri/src/training` with the same results,
/// and what the desktop app itself makes of the same runs and inputs.
void main() {
  String dateOf(DateTime day) => day.toIso8601String().substring(0, 10);

  Baseline baseline(double weekly, double longest, double? vo2max) => Baseline(
    weekly: weekly,
    weeklyLong: weekly,
    runsPerWeek: 3,
    longest: longest,
    runs: 60,
    vo2max: vo2max,
  );

  PlanInput input({
    TrainingTarget target = TrainingTarget.race,
    double? kilometers = 10,
    int? seconds,
    int weeks = 8,
    List<int> days = const [1, 3, 6],
    int longDay = 6,
  }) => PlanInput(
    target: target,
    kilometers: kilometers,
    targetSeconds: seconds,
    // A Monday.
    start: DateTime(2026, 11, 16),
    weeks: weeks,
    days: days,
    longDay: longDay,
  );

  PlanInput without(TrainingTarget target, {int weeks = 8}) =>
      input(target: target, kilometers: null, weeks: weeks);

  List<SessionDraft> ofWeek(PlanPreview preview, int week) => [
    for (final session in preview.sessions)
      if (session.week == week) session,
  ];

  List<double> weekly(PlanPreview preview, int weeks) => [
    for (var week = 0; week < weeks; week++)
      ofWeek(preview, week).fold(0, (sum, one) => sum + one.kilometers),
  ];

  String warningOf(PlanWarning warning) => switch (warning) {
    TooShort(:final weeks) => 'tooShort ${weeks.toStringAsFixed(2)}',
    LowVolume(:final kilometers) =>
      'lowVolume ${kilometers.toStringAsFixed(2)}',
    NoPaces() => 'noPaces',
    Ambitious(:final vo2max) => 'ambitious ${vo2max.toStringAsFixed(2)}',
  };
  List<String> warningsOf(PlanPreview preview) => [
    for (final warning in preview.warnings) warningOf(warning),
  ];

  group('a plan is the one of the desktop app', () {
    String inWords(SessionDraft session) => [
      dateOf(session.day),
      '${session.week}',
      session.phase.name,
      session.kind.name,
      session.kilometers.toString().replaceFirst(RegExp(r'\.0$'), ''),
      if (session.pace case (:final fast, :final slow))
        '${fast.toStringAsFixed(1)}-${slow.toStringAsFixed(1)}',
      if (session.structure case (
        :final reps,
        :final metres,
        :final seconds,
        :final rest,
      ))
        '${reps}x${metres == null ? '${seconds}s' : '${metres}m'}/$rest',
    ].join(' ');

    for (final (index, plan) in plansOnDesktop.indexed) {
      test('number $index, ${plan.input.target.name}', () async {
        await inTimeZone('Europe/Berlin', () async {
          final made = generate(
            plan.baseline,
            // The days are made in this time zone.
            PlanInput(
              target: plan.input.target,
              kilometers: plan.input.kilometers,
              targetSeconds: plan.input.targetSeconds,
              start: DateTime.parse(dateOf(plan.input.start)),
              weeks: plan.input.weeks,
              days: plan.input.days,
              longDay: plan.input.longDay,
            ),
            resume: plan.resume,
          );
          expect([
            for (final one in made.sessions) inWords(one),
          ], plan.sessions);
          expect(warningsOf(made), plan.warnings);
          expect(dateOf(made.end), plan.end);
          expect(
            made.racePace,
            plan.racePace == null ? null : closeTo(plan.racePace!, 1e-9),
          );
        });
      });
    }
  });

  test('races go from base to taper', () {
    List<String> phases(double kilometers, int weeks) => [
      for (final phase in phasesOf(
        TrainingTarget.race,
        weeks,
        rulesOf(TrainingTarget.race, kilometers),
      ))
        phase.name,
    ];
    expect(phases(10, 10), [
      'base', 'base', 'base', 'build', 'build', 'build', 'build', //
      'peak', 'peak', 'taper',
    ]);
    final half = phases(21.1, 16);
    expect(half.where((phase) => phase == 'taper'), hasLength(2));
    expect(half.last, 'taper');
    // The week of the race alone.
    expect(phases(42.195, 1), ['taper']);
  });

  test('the volume grows by at most ten percent, with easier weeks', () {
    final phases = phasesOf(
      TrainingTarget.race,
      16,
      rulesOf(TrainingTarget.race, 21.1),
    );
    final volumes = volumesOf(
      phases,
      TrainingTarget.race,
      start: 25,
      peak: 55,
    ).nonNulls.toList();
    expect(volumes, hasLength(16));
    expect(volumes.first, 25);
    var highest = 0.0;
    for (final (week, km) in volumes.indexed) {
      expect(
        km,
        lessThanOrEqualTo(max(highest, 25) * planGrowth + 1e-9),
        reason: 'week $week',
      );
      highest = max(highest, km);
    }
    // Week 4 is easier than week 3, week 5 picks up where week 3 was.
    expect(volumes[3], lessThan(volumes[2]));
    expect(volumes[4], greaterThan(volumes[2]));
    expect(volumes[15], lessThan(volumes[14]));
    expect(volumes[14], lessThan(highest));
  });

  test('it ends with the race on the day of the long run', () {
    final plan = generate(
      baseline(30, 14, 45),
      input(days: const [1, 3, 5, 6]),
    );
    final last = plan.sessions.last;
    expect(last.kind, SessionKind.race);
    expect(last.kilometers, 10);
    expect(dateOf(last.day), '2027-01-10');
    expect(dateOf(plan.end), '2027-01-10');
    expect(last.pace, isNotNull);
    // No run on the day before.
    expect(
      plan.sessions.map((session) => dateOf(session.day)),
      isNot(contains('2027-01-09')),
    );
    expect(plan.warnings, isEmpty);
  });

  test('sessions are on the chosen days, hard ones never on two in a row', () {
    for (final days in const [
      [0, 1, 2, 3, 4, 5, 6],
      [0, 1, 2, 6],
      [1, 3, 6],
      [5, 6],
      [6],
    ]) {
      final plan = generate(baseline(25, 12, 45), input(weeks: 10, days: days));
      DateTime? before;
      for (final session in plan.sessions) {
        expect(days, contains(session.day.weekday - 1));
        if (!const {
          SessionKind.long,
          SessionKind.tempo,
          SessionKind.intervals,
          SessionKind.race,
        }.contains(session.kind)) {
          continue;
        }
        if (before != null) {
          expect(
            daysBetween(session.day, before),
            greaterThanOrEqualTo(2),
            reason: '$days: $before',
          );
        }
        before = session.day;
      }
    }
  });

  test('long runs grow slowly, and only so far', () {
    final plan = generate(
      baseline(50, 16, 48),
      input(kilometers: 42.195, weeks: 18, days: const [1, 2, 4, 6]),
    );
    final longs = [
      for (final session in plan.sessions)
        if (session.kind == SessionKind.long) session.kilometers,
    ];
    expect(longs.first, lessThanOrEqualTo(18));
    var longest = 16.0;
    for (final km in longs) {
      expect(km, lessThanOrEqualTo(min(32, longest + longStep + 0.5)));
      longest = max(longest, km);
    }
    expect(longest, greaterThanOrEqualTo(28));
  });

  test('hard sessions fit a small week', () {
    final plan = generate(baseline(12, 13, 38), input());
    for (var week = 0; week < 7; week++) {
      final sessions = ofWeek(plan, week);
      final long = sessions.singleWhere((one) => one.kind == SessionKind.long);
      for (final session in sessions) {
        expect(session.kilometers, lessThanOrEqualTo(long.kilometers));
      }
    }
  });

  test('the long run is the longest of every week', () {
    for (final wanted in [
      without(TrainingTarget.shape),
      without(TrainingTarget.fitness),
      for (final kilometers in [5.0, 10.0, 21.0975, 42.195])
        for (final days in const [
          [1, 3, 6],
          [0, 2, 4, 6],
          [0, 1, 2, 3, 4, 5, 6],
          [3, 6],
        ])
          input(kilometers: kilometers, weeks: 12, days: days),
    ]) {
      for (final km in [0.0, 7.0, 12.0, 20.0, 35.0, 60.0]) {
        final plan = generate(baseline(km, km / 3, 40), wanted);
        for (var week = 0; week < wanted.weeks; week++) {
          final sessions = ofWeek(plan, week);
          final long = sessions
              .where((one) => one.kind == SessionKind.long)
              .firstOrNull;
          if (long == null) continue;
          for (final session in sessions) {
            if (session == long) continue;
            expect(
              session.kilometers,
              lessThan(long.kilometers),
              reason: '${wanted.target} ${wanted.days} $km km, week $week',
            );
          }
        }
      }
    }
  });

  test('the fast part is cut down to what fits', () {
    const reps = (reps: 6, metres: 1000, seconds: null, rest: 180);
    expect(fitted(reps, null, 3.5).reps, 3);
    expect(fitted(reps, null, 10), reps);
    const timed = (reps: 2, metres: null, seconds: 600, rest: 120);
    // 2 × 10 min at 5:00 per km are 4 km; 1.5 km leave one of 7 min.
    expect(fitted(timed, 300, 1.5), (
      reps: 1,
      metres: null,
      seconds: 420,
      rest: 120,
    ));
  });

  test('a target time sets the pace of the race, not that of the training', () {
    final plan = generate(baseline(30, 12, 40), input(seconds: 45 * 60));
    expect(plan.racePace, 270);
    expect(plan.warnings.single, isA<Ambitious>());
    expect(plan.vo2max, 40);
  });

  test('without a race there are easier weeks, and one tempo run', () {
    final plan = generate(baseline(15, 8, 38), without(TrainingTarget.shape));
    final km = weekly(plan, 8);
    expect(km[3], lessThan(km[2]));
    expect(km[7], lessThan(km[6]));
    for (var week = 0; week < 8; week++) {
      expect(
        ofWeek(plan, week).where((one) => one.kind == SessionKind.tempo),
        hasLength(week % 4 == 3 ? 0 : 1),
        reason: 'week $week',
      );
    }
    expect(dateOf(plan.end), '2027-01-10');
  });

  test('one that is adapted goes on in its week, with its volume', () {
    final plan = generate(
      baseline(40, 15, 45),
      input(weeks: 10),
      resume: (week: 5, kilometers: 20, longest: 10),
    );
    expect(
      plan.sessions.map((one) => one.week),
      everyElement(isIn([5, 6, 7, 8, 9])),
    );
    expect(weekly(plan, 10)[5], closeTo(20, 3));
  });

  group('it warns of', () {
    /// The kinds of warnings, in their order.
    List<String> warnings(
      Baseline baseline, {
      TrainingTarget target = TrainingTarget.race,
      double? kilometers = 10,
      int? seconds,
      int weeks = 8,
    }) => warningsOf(
      generate(
        baseline,
        input(
          target: target,
          kilometers: kilometers,
          seconds: seconds,
          weeks: weeks,
        ),
      ),
    );

    test('a short marathon, in the order of the steps', () {
      expect(warnings(baseline(8, 6, null), kilometers: 42.195, weeks: 4), [
        'tooShort 12.00',
        'lowVolume 30.00',
        'noPaces',
      ]);
      expect(
        warnings(
          baseline(8, 6, 30),
          kilometers: 42.195,
          weeks: 4,
          seconds: 3 * 3600,
        ),
        ['tooShort 12.00', 'lowVolume 30.00', startsWith('ambitious')],
      );
    });

    test('too few weeks and little running, by distance', () {
      for (final (kilometers, weeks, usual) in [
        (5.0, 4, 10.0),
        (6.0, 4, 10.0),
        (6.1, 6, 15.0),
        (12.0, 6, 15.0),
        (12.1, 8, 20.0),
        (25.0, 8, 20.0),
        (25.1, 12, 30.0),
      ]) {
        expect(
          warnings(
            baseline(usual / 2, 5, 40),
            kilometers: kilometers,
            weeks: weeks,
          ),
          isEmpty,
          reason: '$kilometers km at the bounds',
        );
        expect(
          warnings(
            baseline(usual / 2 - 0.01, 5, 40),
            kilometers: kilometers,
            weeks: weeks - 1,
          ),
          [
            'tooShort ${weeks.toStringAsFixed(2)}',
            'lowVolume ${usual.toStringAsFixed(2)}',
          ],
          reason: '$kilometers km',
        );
      }
    });

    test('no paces only if neither runs nor target time tell them', () {
      expect(warnings(baseline(30, 12, null)), ['noPaces']);
      expect(warnings(baseline(30, 12, null), seconds: 2700), isEmpty);
      // Nobody is that fast, so the time says nothing.
      expect(warnings(baseline(30, 12, null), seconds: 900), ['noPaces']);
      expect(warnings(baseline(30, 12, 40), seconds: 900), isEmpty);
    });

    test('a target time that asks for more than 5 above the VO2max', () {
      // It takes 45.3 or so.
      final wants = generate(
        baseline(30, 12, null),
        input(seconds: 2700),
      ).vo2max!;
      expect(warnings(baseline(30, 12, wants - 4.99), seconds: 2700), isEmpty);
      expect(warnings(baseline(30, 12, wants - 5.01), seconds: 2700), [
        'ambitious ${wants.toStringAsFixed(2)}',
      ]);
      expect(warnings(baseline(30, 12, wants + 10), seconds: 2700), isEmpty);
    });

    test('nothing but missing paces without a race', () {
      for (final target in [TrainingTarget.shape, TrainingTarget.fitness]) {
        List<String> of(double? vo2max) => warnings(
          baseline(0, 0, vo2max),
          target: target,
          kilometers: null,
          weeks: 1,
        );
        expect(of(null), ['noPaces']);
        expect(of(40), isEmpty);
      }
    });
  });

  test('what is entered has to be complete', () {
    expect(input().gaps, isEmpty);
    expect(input(longDay: 2).gaps, {PlanGap.longDay});
    expect(input(days: const []).gaps, containsAll([PlanGap.days]));
    for (final (weeks, isOne) in [
      (0, false),
      (1, true),
      (52, true),
      (53, false),
    ]) {
      expect(input(weeks: weeks).gaps, isOne ? isEmpty : {PlanGap.weeks});
    }
    for (final (kilometers, isOne) in [
      (null, false),
      (0.9, false),
      (1.0, true),
      (100.0, true),
      (100.1, false),
    ]) {
      expect(
        input(kilometers: kilometers).gaps,
        isOne ? isEmpty : {PlanGap.distance},
        reason: '$kilometers km',
      );
    }
    expect(
      () => generate(const Baseline(), input(weeks: 0)),
      throwsArgumentError,
    );
  });

  group('the runs of the last months', () {
    test('are those the desktop app counts', () {
      final now = DateTime.utc(2027, 1, 15, 8);
      PastActivity one(int weeks, int meters, [String sport = 'running']) => (
        activity: workout(
          '$weeks',
          now.subtract(Duration(days: 7 * weeks)),
          sport: sport,
          distanceMeters: meters,
        ),
        summary: const Summary(),
      );
      final found = Baseline.of([
        one(1, 8000),
        one(2, 10000),
        one(3, 6000),
        one(5, 12000),
        one(20, 16000),
        one(1, 60000, 'cycling'),
        one(30, 30000),
        // Not one that is still ahead, nor one just as old.
        one(-1, 40000),
        one(26, 40000),
      ], now: now);
      expect(found.weekly, 36 / 8);
      expect(found.weeklyLong, 52 / 26);
      expect(found.runsPerWeek, 0.5);
      expect(found.longest, 12);
      expect(found.runs, 5);
      expect(found.vo2max, null);
      // The longest of all if there was none lately.
      expect(Baseline.of([one(20, 16000)], now: now).longest, 16);
      expect(Baseline.of([one(8, 16000)], now: now).weekly, 0);
    });

    test('give the numbers of the desktop app', () {
      // `madeUpTraining` written with `writeTcx`, imported with `importer::import_file`: this is what
      // `baseline` in `baseline.rs` says of it, at these times.
      for (final (seconds, weekly, long, often, longest, runs) in [
        (1900800000, 5.83, 2.0534615384615384, 0.875, 9.32, 8),
        (1903000000, 5.83, 2.0534615384615384, 0.875, 9.32, 8),
        (1911000000, 0.0, 1.7938461538461539, 0.0, 9.32, 7),
      ]) {
        final found = Baseline.of(
          [
            for (final activity in madeUpTraining)
              (activity: activity, summary: summaryOf(activity)),
          ],
          now: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
          measured: 60,
        );
        expect(found.weekly, closeTo(weekly, 1e-9));
        expect(found.weeklyLong, closeTo(long, 1e-9));
        expect(found.runsPerWeek, often);
        expect(found.longest, closeTo(longest, 1e-9));
        expect(found.runs, runs);
        expect(found.vo2max, closeTo(36.65075096909379, 1e-9));
        expect(found.isMeasured, isFalse);
      }
    });

    test('without a VO2max of their own take the measured one', () {
      final now = DateTime(2030, 5, 20);
      expect(Baseline.of(const [], now: now).vo2max, null);
      final measured = Baseline.of(const [], now: now, measured: 44);
      expect(measured.vo2max, 44);
      expect(measured.toJson(), {
        'weeklyKm': 0.0,
        'weeklyKmLong': 0.0,
        'runsPerWeek': 0.0,
        'longestKm': 0.0,
        'runs': 0,
        'vdot': 44.0,
        'vdotFromProfile': true,
        'fitness': null,
        'form': null,
      });
    });

    test('have their fastest stretch', () {
      Split split(double kilometers, double pace) => Split(
        bpm: 0,
        pace: pace,
        speed: null,
        power: (perKg: 0, fixed: 0),
        seconds: 0,
        kilometers: kilometers,
      );
      expect(bestPace([split(1, 5), split(1, 4), split(1, 4)], 2), 4);
      expect(bestPace([split(1, 5), split(1, 4)], 3), null);
      // One without time ends a stretch.
      expect(
        bestPace([split(1, 4), split(1, 0), split(1, 5), split(1, 6)], 2),
        5.5,
      );
      expect(bestPace(const [], 5), null);
    });
  });

  group('a new plan', () {
    test('begins on the next Monday, or today if it is one', () {
      for (final (today, start) in [
        (DateTime(2026, 12, 24, 15), DateTime(2026, 12, 28)),
        (DateTime(2026, 12, 27, 23), DateTime(2026, 12, 28)),
        (DateTime(2026, 12, 28, 9), DateTime(2026, 12, 28)),
      ]) {
        expect(PlanDraft(today: today).start, start);
      }
    });

    test('has no target time and no goal at first', () {
      final draft = PlanDraft(today: DateTime(2026, 12, 24));
      expect(draft.targetSeconds, null);
      expect(draft.hasGoal, isFalse);
      expect(draft.input.gaps, isEmpty);
    });

    test('always has a day, and the long run on one of them', () {
      final draft = PlanDraft(today: DateTime(2026, 12, 24));
      void expectDays(List<int> days, int longDay) {
        expect(draft.days, days);
        expect(draft.longDay, longDay);
      }

      draft.toggle(0);
      expectDays([0, 1, 3, 6], 6);
      draft.toggle(6);
      expectDays([0, 1, 3], 3);
      draft.toggle(0);
      expectDays([1, 3], 3);
      draft
        ..toggle(3)
        ..toggle(1);
      expectDays([1], 1);
    });

    test('has distance and target time only for a race', () {
      final draft = PlanDraft(today: DateTime(2026, 12, 24))
        ..targetSeconds = 2700
        ..target = TrainingTarget.shape;
      expect(draft.input.kilometers, null);
      expect(draft.input.targetSeconds, null);
      draft.target = TrainingTarget.race;
      expect(draft.input.targetSeconds, 2700);
    });

    test('begins its target time with 6 minutes per km', () {
      final draft = PlanDraft(today: DateTime(2026, 12, 24));
      for (final (race, other, minutes) in [
        (PlanRace.five, null, 30),
        (PlanRace.ten, null, 60),
        (PlanRace.half, null, 125),
        (PlanRace.marathon, null, 255),
        (PlanRace.other, 0.1, 5),
        (PlanRace.other, null, null),
      ]) {
        draft
          ..race = race
          ..otherKilometers = other;
        expect(
          draft.firstTargetSeconds,
          minutes == null ? null : minutes * 60,
          reason: race.name,
        );
      }
    });
  });
}
