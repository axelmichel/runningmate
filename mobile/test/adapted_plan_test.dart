import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/splits.dart';
import 'package:runningmate_companion/health/summary_reader.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/training/adapted_plan.dart';
import 'package:runningmate_companion/training/baseline.dart';
import 'package:runningmate_companion/training/generator.dart';
import 'package:runningmate_companion/training/new_plan.dart';
import 'package:runningmate_companion/training/plan.dart';
import 'package:runningmate_companion/training/training.dart';

import 'fake_health.dart' hide sample;
import 'made_up_plans.dart';
import 'provider_setup.dart';

/// Planning the rest of a plan again: the same plan as in the tests of `adapt_in` in
/// `app/src-tauri/src/db/training.rs`, with what the desktop app makes of it.
void main() {
  late ProviderSetup app;

  // Three runs of 8 km a week before Monday, November 2, 2026.
  const before = Baseline(
    weekly: 24,
    weeklyLong: 7.384615384615385,
    runsPerWeek: 3,
    longest: 8,
    runs: 24,
    vo2max: 24.26776807370424,
  );
  // None since then, or nine of 9 km.
  const few = Baseline(
    weekly: 18,
    weeklyLong: 7.384615384615385,
    runsPerWeek: 2.25,
    longest: 8,
    runs: 24,
    vo2max: 24.26776807370424,
  );
  const many = Baseline(
    weekly: 28.125,
    weeklyLong: 10.5,
    weeklyNow: 27,
    runsPerWeek: 3.375,
    longest: 9,
    runs: 33,
    vo2max: 28.241546652893625,
  );

  setUp(() {
    app = ProviderSetup()..now = DateTime(2026, 11, 20, 12);
  });

  EntryStore entries() => EntryStore(app.store);

  Map<String, Object?> tenKilometers({String start = '2026-11-02'}) =>
      planOnMac(start: start, targetTime: null)..['baseline'] = before.toJson();

  /// The plan with its sessions as they were made.
  Future<String> store({String start = '2026-11-02'}) {
    final value = tenKilometers(start: start);
    final plan = TrainingPlan.tryParse((id: '', changed: 0, value: value))!;
    return storePlan(
      entries(),
      value,
      (id) => [
        for (final session in generate(before, inputOf(plan)!).sessions)
          newSession(session, plan: id),
      ],
    );
  }

  Future<PlanProgress> progress() async {
    await app.macController.open();
    await app.macController.training.load();
    return app.macController.training.plans(app.now).single;
  }

  Future<void> adapt(Baseline baseline) async =>
      app.macController.training.adapt((await progress()).plan, baseline);

  Future<List<TrainingSession>> sessions() async => [
    for (final entry in await entries().all(EntryKind.sessions))
      ?TrainingSession.tryParse(entry),
  ]..sort(TrainingSession.inOrder);

  /// Day, week, phase, kind, km, seconds per km and what the fast part is.
  String inWords(TrainingSession session) {
    final TrainingSession(:pace!, :structure) = session;
    final each = structure?.metres == null
        ? '${structure?.seconds}s'
        : '${structure?.metres}m';
    return [
      storedDay(session.day),
      session.week,
      session.phase.name,
      session.kind.name,
      session.kilometers.toStringAsFixed(1),
      '${pace.fast.toStringAsFixed(1)}-${pace.slow.toStringAsFixed(1)}',
      if (structure != null) '${structure.reps}x$each/${structure.rest}',
    ].join(' ');
  }

  Future<List<String>> ahead() async => [
    for (final session in await sessions())
      if (!session.day.isBefore(DateTime(2026, 11, 20))) inWords(session),
  ];

  group('goes on as the desktop app', () {
    test('gently after three weeks without a run', () async {
      await store();
      final past = [
        for (final session in await sessions())
          if (session.day.isBefore(app.now)) session.id,
      ];
      await adapt(few);
      expect(await ahead(), [
        '2026-11-22 2 base long 4.0 538.8-589.0',
        '2026-11-26 3 build tempo 3.0 449.2-461.2 1x420s/120',
        '2026-11-29 3 build long 3.5 538.8-589.0',
        '2026-12-01 4 build easy 3.0 538.8-589.0',
        '2026-12-03 4 build tempo 4.0 449.2-461.2 1x480s/120',
        '2026-12-06 4 build long 4.5 538.8-589.0',
        '2026-12-08 5 build easy 3.0 538.8-589.0',
        '2026-12-10 5 build tempo 4.0 449.2-461.2 1x540s/120',
        '2026-12-13 5 build long 4.5 538.8-589.0',
        '2026-12-15 6 peak easy 3.0 538.8-589.0',
        '2026-12-17 6 peak intervals 5.0 453.5-459.5 1x1600m/180',
        '2026-12-20 6 peak long 5.5 538.8-589.0',
        '2026-12-22 7 taper recovery 3.0 579.0-609.0',
        '2026-12-24 7 taper recovery 3.0 579.0-609.0',
        '2026-12-27 7 taper race 10.0 453.5-459.5',
      ]);
      // What is over stays the same.
      expect(
        [for (final session in await sessions()) session.id].take(past.length),
        past,
      );
    });

    test('with no more than it had for the week after many', () async {
      await store();
      await adapt(many);
      expect((await ahead()).take(6), [
        '2026-11-22 2 base long 11.5 480.7-526.7',
        '2026-11-24 3 build easy 7.0 480.7-526.7',
        '2026-11-26 3 build tempo 6.5 399.3-410.2 2x600s/120',
        '2026-11-29 3 build long 8.0 480.7-526.7',
        '2026-12-01 4 build easy 10.5 480.7-526.7',
        '2026-12-03 4 build tempo 9.5 399.3-410.2 4x600s/120',
      ]);
    });

    test('with a tenth more than of late in between', () async {
      final id = await store();
      final now = await progress();
      Baseline of(double weekly) => Baseline(
        weekly: weekly,
        weeklyNow: weekly,
        longest: 8,
        vo2max: before.vo2max,
      );
      expect(now.plan.id, id);
      expect(
        [for (final session in adapted(now, of(20))) session.kilometers],
        [
          for (final session in generate(
            of(20),
            inputOf(now.plan)!,
            resume: (week: 2, kilometers: 22, longest: 8),
          ).sessions)
            if (session.day.isAfter(app.now)) session.kilometers,
        ],
      );
    });
  });

  test(
    'keeps what the user decided something about, alone on its day',
    () async {
      await store();
      app.addRun('a', DateTime(2026, 11, 19, 8), hasRoute: false);
      final all = await sessions();
      TrainingSession on(String day) =>
          all.singleWhere((session) => storedDay(session.day) == day);
      final kept = {
        '2026-11-22': {'edited': true, 'distance': 4.0, 'note': 'Knee'},
        '2026-11-24': {'skipped': true},
        '2026-11-26': {
          'activity': {'source': Origin.health, 'id': 'a'},
        },
        '2026-11-29': {'unlinked': true},
        // Of a later version of the app.
        '2026-12-01': {'kind': 'swim'},
      };
      for (final MapEntry(key: day, value: fields) in kept.entries) {
        await entries().changeFields(EntryKind.sessions, on(day).id, fields);
      }
      final before = {
        for (final entry in await entries().all(EntryKind.sessions))
          entry.id: entry.value,
      };
      await adapt(few);
      final after = await entries().all(EntryKind.sessions);
      for (final MapEntry(key: day, value: fields) in kept.entries) {
        final entry = after.singleWhere((entry) => entry.value['date'] == day);
        expect(entry.id, on(day).id, reason: day);
        expect(entry.value, {...before[entry.id]!, ...fields});
      }
      // The next one is new.
      final next = after.singleWhere(
        (entry) => entry.value['date'] == '2026-12-03',
      );
      expect(next.id, isNot(on('2026-12-03').id));
    },
  );

  test('leaves another plan as it is', () async {
    final other = await store();
    final kept = [for (final one in await sessions()) one.id];
    await entries().changeFields(EntryKind.plans, other, {'archived': true});
    await store();
    await adapt(few);
    expect([for (final one in await sessions()) one.id], containsAll(kept));
  });

  test('makes all anew before the plan has begun', () async {
    await store(start: '2026-11-23');
    final old = {for (final session in await sessions()) session.id};
    await adapt(few);
    final now = await sessions();
    expect(now.first.day, DateTime(2026, 11, 24));
    expect(old.intersection({for (final session in now) session.id}), isEmpty);
    // Over the turn of the year.
    expect(now.last.day, DateTime(2027, 1, 17));
    expect(now.last.kind.name, 'race');
  });

  test('is not there for a plan that is over, or cannot be read', () async {
    final id = await store();
    app.now = DateTime(2026, 12, 27, 23);
    expect(canAdapt(await progress()), isTrue);
    app.now = DateTime(2026, 12, 28);
    expect(canAdapt(await progress()), isFalse);
    final before = [for (final session in await sessions()) session.id];
    await adapt(few);
    expect([for (final session in await sessions()) session.id], before);

    app.now = DateTime(2026, 11, 20);
    for (final fields in [
      {'days': null},
      {'longDay': 2},
      {'days': <int>[]},
    ]) {
      await entries().changeFields(EntryKind.plans, id, {
        ...tenKilometers(),
        ...fields,
      });
      expect(canAdapt(await progress()), isFalse, reason: '$fields');
      await adapt(few);
      expect([for (final session in await sessions()) session.id], before);
    }
  });

  test('takes the runs of the last three weeks', () {
    final now = DateTime(2026, 11, 20, 12);
    PastActivity run(DateTime start, int meters) => (
      activity: workout('$start', start, distanceMeters: meters),
      summary: const Summary(),
    );
    expect(
      Baseline.of(
        [
          run(DateTime(2026, 10, 30, 11), 1000),
          run(DateTime(2026, 10, 30, 12), 3000),
          run(DateTime(2026, 11, 19), 6000),
          // By a watch with a wrong clock.
          run(DateTime(2026, 11, 20, 13), 9000),
        ],
        now: now,
        measured: null,
      ).weeklyNow,
      3,
    );
  });

  test('goes on from what is stored of the runs before', () {
    final stored = Baseline.fromJson(before.toJson());
    expect(stored.toJson(), before.toJson());
    // As the desktop app reads one of an older version.
    expect(Baseline.fromJson(null).toJson(), const Baseline().toJson());
  });
}
