import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/training/matching.dart';
import 'package:runningmate_companion/training/plan.dart';
import 'package:runningmate_companion/training/session_form.dart';
import 'package:runningmate_companion/training/training.dart';

import 'made_up_plans.dart';

/// What a session becomes when it is changed or added.
void main() {
  /// Four weeks from Monday, December 14, 2026, over the turn of the year. The ID of a session is its
  /// day.
  PlanProgress plan(
    List<Map<String, Object?>> sessions, {
    List<MatchedRun> runs = const [],
    Map<String, String> linked = const {},
    DateTime? today,
  }) => PlanProgress.of(
    TrainingPlan.tryParse((
      id: 'plan',
      changed: 1,
      value: planOnMac(start: '2026-12-14', weeks: 4),
    ))!,
    [
      for (final value in sessions)
        TrainingSession.tryParse((
          id: value['date']! as String,
          changed: 1,
          value: value,
        ))!,
    ],
    runs,
    readAt: DateTime(2027, 2),
    linked: linked,
    today: today ?? DateTime(2026, 12, 24),
    zoneTwo: null,
  );

  Map<String, Object?> session(
    String date, {
    int week = 0,
    String phase = 'base',
    String kind = 'easy',
    num distance = 5,
    (num, num)? pace = (300, 360),
    Map<String, Object?>? structure,
  }) => sessionOnMac(
    'plan',
    date,
    week: week,
    phase: phase,
    kind: kind,
    distance: distance,
    pace: pace,
    structure: structure,
  );

  SessionForm first(PlanProgress progress) =>
      SessionForm.of(progress, progress.sessions.first);

  const work = {'reps': 3, 'seconds': 600, 'rest': 90};

  group('a change', () {
    test('that is none stores nothing', () {
      for (final value in [
        session('2026-12-15'),
        session('2026-12-15', pace: null),
        session('2026-12-15', kind: 'tempo', structure: work),
        session('2026-12-15')..['note'] = 'Park',
        session('2026-12-15')..['unlinked'] = true,
      ]) {
        final form = first(plan([value]));
        expect(form.gap, null);
        expect(form.changes, isEmpty);
        form.note += ' ';
        expect(form.changes, isEmpty, reason: 'spaces are no note');
      }
    });

    test('marks the session, with all it asks for', () {
      final form = first(plan([session('2026-12-15')]))
        ..kind = SessionKind.tempo
        ..day = DateTime(2027, 1, 7)
        ..kilometers = 9
        ..note = ' Park ';
      expect(form.changes, {
        'date': '2027-01-07',
        'week': 3,
        'kind': 'tempo',
        'distance': 9.0,
        'pace': {'fast': 300.0, 'slow': 360.0},
        // As in the desktop app.
        'structure': {'reps': 4, 'seconds': 600, 'rest': 120},
        'note': 'Park',
        'edited': true,
      });
    });

    test('begins intervals with a distance, and keeps what is there', () {
      final fresh = first(plan([session('2026-12-15')]))
        ..kind = SessionKind.intervals;
      expect(fresh.changes['structure'], {
        'reps': 4,
        'metres': 1000,
        'rest': 120,
      });
      final timed = first(
        plan([session('2026-12-15', kind: 'tempo', structure: work)]),
      )..kind = SessionKind.intervals;
      expect(timed.changes['structure'], work);
    });

    test('to an easy kind drops the fast parts', () {
      final form = first(
        plan([session('2026-12-15', kind: 'tempo', structure: work)]),
      )..kind = SessionKind.easy;
      expect(form.changes['structure'], null);
      // Also if they are not complete.
      form.reps = null;
      expect(form.gap, null);
    });

    test('of the pace puts the faster end first, or has none', () {
      final form = first(plan([session('2026-12-15')]))..fast = 400;
      expect(form.changes['pace'], {'fast': 360.0, 'slow': 400.0});
      form
        ..fast = null
        ..slow = null;
      expect(form.gap, null);
      expect(form.changes, containsPair('pace', null));
    });

    test('needs all that a session has to have', () {
      void expectGap(SessionGap? gap, void Function(SessionForm form) change) {
        final form = first(
          plan([session('2026-12-15', kind: 'tempo', structure: work)]),
        );
        change(form);
        expect(form.gap, gap);
      }

      expectGap(SessionGap.distance, (form) => form.kilometers = null);
      expectGap(null, (form) => form.kilometers = 200);
      expectGap(SessionGap.distance, (form) => form.kilometers = 200.1);
      expectGap(SessionGap.pace, (form) => form.fast = null);
      expectGap(SessionGap.pace, (form) => form.slow = null);
      expectGap(SessionGap.repetitions, (form) => form.reps = null);
      expectGap(SessionGap.each, (form) => form.each = null);
      // Less than a second.
      expectGap(SessionGap.each, (form) => form.each = 0.001);
      expectGap(null, (form) => form.rest = null);
    });

    test('of nothing but the run does not mark the session', () {
      final form = first(plan([session('2026-12-15')]))
        ..run = (run: 'a', isNone: false);
      expect(form.changes, {
        'activity': {'source': Origin.health, 'id': 'a'},
        'unlinked': false,
        'skipped': false,
      });
      form.run = (run: null, isNone: true);
      expect(form.changes, {
        'activity': null,
        'unlinked': true,
        'skipped': false,
      });
    });

    test('goes along when it is skipped, which takes the run away', () {
      final form = first(
        plan(
          [
            session('2026-12-15')
              ..['activity'] = {'source': Origin.health, 'id': 'a'},
          ],
          linked: {'a': 'a'},
        ),
      );
      expect(form.skipping(true), {'skipped': true, 'activity': null});
      form.kilometers = 7;
      expect(form.skipping(true), containsPair('distance', 7.0));
      expect(form.skipping(true), containsPair('edited', true));
      expect(form.skipping(false), isNot(contains('activity')));
    });

    test('goes on when the runs are read, with what was picked', () {
      final value = session('2026-12-15')
        ..['activity'] = {'source': Origin.health, 'id': 'a'};
      final form = first(plan([value]));
      expect(form.run, (run: null, isNone: false));
      form.update(plan([value], linked: {'a': 'a'}));
      expect(form.run, (run: 'a', isNone: false));
      expect(form.changes, isEmpty);
      form.run = (run: null, isNone: false);
      form.update(plan([value], linked: {'a': 'a'}));
      expect(form.changes['activity'], null);
      expect(form.changes, contains('activity'));
      // Deleted on the Mac meanwhile.
      form.update(plan([]));
      expect(form.before, isNotNull);
    });
  });

  group('the day', () {
    (DateTime, DateTime) range(SessionForm form) =>
        (form.firstDay, form.lastDay);

    test('lies in the plan, of which a race is the end', () {
      final start = DateTime(2026, 12, 14);
      final easy = session('2026-12-15');
      final race = session('2027-01-08', week: 3, kind: 'race');
      expect(range(first(plan([easy]))), (start, DateTime(2027, 1, 10)));
      final progress = plan([easy, race]);
      expect(range(first(progress)), (start, DateTime(2027, 1, 8)));
      // The race itself can be later.
      final itself = SessionForm.of(progress, progress.sessions.last);
      expect(range(itself), (start, DateTime(2027, 1, 10)));
    });

    test('can be one outside of it that is there already', () {
      final before = first(plan([session('2026-12-12')]));
      expect(before.firstDay, DateTime(2026, 12, 12));
      expect(before.week, 0);
      final after = first(plan([session('2027-01-13', week: 3)]));
      expect(after.lastDay, DateTime(2027, 1, 13));
      expect(after.week, 3);
    });

    test('says the week, over the turn of the year', () {
      final form = first(plan([session('2026-12-15')]));
      for (final (day, week) in [
        (DateTime(2026, 12, 14), 0),
        (DateTime(2026, 12, 20), 0),
        (DateTime(2026, 12, 21), 1),
        (DateTime(2027, 1, 3), 2),
        (DateTime(2027, 1, 4), 3),
        (DateTime(2027, 1, 10), 3),
      ]) {
        form.day = day;
        expect(form.week, week, reason: '$day');
      }
    });
  });

  group('a new session', () {
    test('has the phase of its week, and is changed by hand', () {
      final form = SessionForm.add(
        plan([session('2026-12-29', week: 2, phase: 'peak')]),
        2,
      );
      expect(form.gap, SessionGap.distance);
      form.kilometers = 5;
      expect(form.gap, null);
      expect(form.added, {
        'plan': 'plan',
        'date': '2026-12-28',
        'week': 2,
        'phase': 'peak',
        'kind': 'easy',
        'distance': 5.0,
        'pace': null,
        'structure': null,
        'note': '',
        'edited': true,
        'skipped': false,
        'activity': null,
        'unlinked': false,
      });
      form.day = DateTime(2027, 1, 5);
      expect(form.added['phase'], 'build');
    });

    test('is on the first free day from today on', () {
      DateTime day(List<String> taken, int week, {String? race}) =>
          SessionForm.add(
            plan([
              for (final date in taken) session(date),
              if (race != null) session(race, kind: 'race'),
            ]),
            week,
          ).day;
      expect(day([], 0), DateTime(2026, 12, 20), reason: 'a week that is over');
      expect(day([], 1), DateTime(2026, 12, 24));
      expect(day(['2026-12-24', '2026-12-25'], 1), DateTime(2026, 12, 26));
      expect(
        day([for (var d = 24; d < 28; d++) '2026-12-$d'], 1),
        DateTime(2026, 12, 27),
      );
      expect(
        day([], 3, race: '2027-01-04'),
        DateTime(2027, 1, 4),
        reason: 'no day after the race',
      );
      expect(
        day([], 3, race: '2027-01-02'),
        DateTime(2027, 1, 2),
        reason: 'the race is before the week',
      );
    });
  });

  group('the runs to choose from', () {
    MatchedRun run(String id, int day, [double kilometers = 5]) => MatchedRun(
      id: id,
      day: DateTime(2026, 12, day),
      kilometers: kilometers,
      pace: 330,
      bpm: null,
      splits: const [],
    );

    /// The automatic one, and the others with the session each did.
    void expectChoices(
      SessionForm form,
      List<MatchedRun> runs,
      String? automatic,
      Map<String, String?> others, {
      Map<String, String> linked = const {},
    }) {
      final found = RunChoices.of(form, runs, linked);
      expect(found.automatic?.id, automatic);
      expect({
        for (final (run, other) in found.others) run.id: other?.id,
      }, others);
    }

    test('are three days around it, with the session they did', () {
      final runs = [
        run('far', 18),
        run('own', 19),
        run('other', 21),
        run('here', 22),
        run('edge', 25),
        run('late', 26),
      ];
      final progress = plan([
        session('2026-12-20'),
        session('2026-12-22', week: 1),
      ], runs: runs);
      final form = SessionForm.of(progress, progress.sessions.last);
      expectChoices(form, runs, 'here', {
        'own': '2026-12-20',
        'other': null,
        'edge': null,
      });
      // They go along with the day that is entered.
      form.day = DateTime(2026, 12, 26);
      expectChoices(form, runs, 'late', {'edge': null});
    });

    test('are none without any', () {
      final form = first(plan([session('2026-12-15')]));
      expectChoices(form, const [], null, {});
    });

    test(
      'have the chosen one, however far and also if it is the automatic',
      () {
        final runs = [run('here', 22), run('far', 30)];
        for (final chosen in ['here', 'far']) {
          final value = session('2026-12-22', week: 1)
            ..['activity'] = {'source': Origin.health, 'id': chosen};
          final linked = {chosen: chosen};
          final progress = plan([value], runs: runs, linked: linked);
          expectChoices(first(progress), runs, 'here', {
            chosen: null,
          }, linked: linked);
        }
      },
    );
  });
}
