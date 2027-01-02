import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/period.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/mac/mac_link.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/training/baseline.dart';
import 'package:runningmate_companion/training/matching.dart';
import 'package:runningmate_companion/training/new_plan.dart';
import 'package:runningmate_companion/training/plan.dart';
import 'package:runningmate_companion/training/plan_draft.dart';
import 'package:runningmate_companion/training/session_form.dart';
import 'package:runningmate_companion/training/training.dart';
import 'package:runningmate_companion/training/training_controller.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'made_up_plans.dart';
import 'provider_setup.dart';

/// Training plans and their sessions as iPhone and Mac exchange them, and how the runs of this iPhone
/// rate them, with both in memory.
void main() {
  late ProviderSetup app;
  late FakeMac mac;

  setUp(() {
    // Monday, May 20, 2030, 3 pm.
    app = ProviderSetup()..mac.pair();
    mac = app.mac;
  });

  MacController controller() => app.macController;
  EntryStore entries() => EntryStore(app.store);

  Future<SyncDone> sync() async {
    app.now = app.now.add(const Duration(minutes: 1));
    final done = await controller().readAndSync();
    // Until the runs were read.
    await pumpEventQueue();
    return done! as SyncDone;
  }

  String plan({String name = 'Ten', String? id, String? goal}) => mac.setEntry(
    EntryKind.plans,
    planOnMac(name: name, start: '2030-05-13', goal: goal),
    id: id,
  );

  String session(
    String plan,
    String date, {
    String? id,
    num distance = 5,
    String kind = 'easy',
    Map<String, Object?>? activity,
    bool skipped = false,
    bool unlinked = false,
  }) => mac.setEntry(
    EntryKind.sessions,
    sessionOnMac(
      plan,
      date,
      kind: kind,
      distance: distance,
      activity: activity,
      skipped: skipped,
      unlinked: unlinked,
    ),
    id: id,
  );

  /// A run without a route, so that it has just this length.
  void run(String id, DateTime day, {int meters = 5000}) =>
      app.addRun(id, day.add(hour * 8), meters: meters, hasRoute: false);

  PlanProgress shown([String name = 'Ten']) => controller().training
      .plans(app.now)
      .singleWhere((progress) => progress.plan.name == name);

  /// How the sessions stand, by day: the id of the run and the rating.
  List<(int day, String? run, Verdict?)> standing([String name = 'Ten']) => [
    for (final status in shown(name).sessions)
      (status.session.day.day, status.run?.id, status.verdict),
  ];

  /// Both have the same, and nothing is left to say.
  Future<void> expectSettled({
    required int plans,
    required int sessions,
  }) async {
    mac.requests.clear();
    expect((await sync()).hasTraining, isTrue);
    expect(
      mac.requests.where((request) => !request.startsWith('GET')),
      isEmpty,
    );
    for (final (kind, count) in [
      (EntryKind.plans, plans),
      (EntryKind.sessions, sessions),
    ]) {
      final here = {
        for (final entry in await entries().all(kind)) entry.id: entry.value,
      };
      expect(here, hasLength(count), reason: kind.name);
      expect(here, {
        for (final MapEntry(:key, :value) in mac.entriesOf(kind).entries)
          key: value.value,
      });
    }
    expect(controller().hasSyncedTraining, isTrue);
  }

  test('nobody listens to them after the app is closed', () {
    final training = controller().training;
    controller().dispose();
    expect(() => training.addListener(() {}), throwsFlutterError);
  });

  group('in both directions', () {
    test('a plan of the Mac arrives with its sessions', () async {
      final id = plan();
      session(id, '2030-05-14');
      session(id, '2030-05-21');
      await sync();
      expect(standing(), [
        (14, null, Verdict.missed),
        (21, null, Verdict.planned),
      ]);
      await expectSettled(plans: 1, sessions: 2);
    });

    test('one of the iPhone arrives on the Mac, the plan first', () async {
      await sync();
      await storePlan(
        entries(),
        planOnMac(start: '2030-05-13'),
        (plan) => [sessionOnMac(plan, '2030-05-14')],
      );
      mac.requests.clear();
      await sync();
      expect(
        [
          for (final request in mac.requests)
            if (request.startsWith('PUT')) request.split('/')[1],
        ],
        ['plans', 'sessions'],
      );
      await expectSettled(plans: 1, sessions: 1);
    });

    test('of two changes of a session the later one wins', () async {
      final id = plan();
      final one = session(id, '2030-05-21');
      await sync();
      for (final hereFirst in [true, false]) {
        Future<void> here() => entries().change(
          EntryKind.sessions,
          one,
          sessionOnMac(id, '2030-05-22'),
        );
        void there() => session(id, '2030-05-23', id: one);
        app.now = app.now.add(hour);
        hereFirst ? await here() : there();
        app.now = app.now.add(hour);
        hereFirst ? there() : await here();
        await sync();
        expect(standing().single.$1, hereFirst ? 23 : 22);
        await expectSettled(plans: 1, sessions: 1);
      }
      // At the same time that of the Mac.
      app.now = app.now.add(hour);
      await entries().change(
        EntryKind.sessions,
        one,
        sessionOnMac(id, '2030-05-22'),
      );
      session(id, '2030-05-24', id: one);
      await sync();
      expect(standing().single.$1, 24);
      await expectSettled(plans: 1, sessions: 1);
    });

    test('a plan deleted here takes its sessions along on both', () async {
      final id = plan();
      session(id, '2030-05-21');
      session(plan(name: 'Other'), '2030-05-22');
      await sync();
      await controller().training.delete(shown().plan);
      await pumpEventQueue();
      expect(mac.entriesOf(EntryKind.plans), hasLength(1));
      await expectSettled(plans: 1, sessions: 1);
      expect(shown('Other').sessions, hasLength(1));
    });

    test(
      'a plan deleted there takes along sessions only this iPhone has',
      () async {
        final id = plan();
        session(id, '2030-05-21');
        await sync();
        mac.deleteEntry(EntryKind.plans, id);
        await entries().add(EntryKind.sessions, sessionOnMac(id, '2030-05-22'));
        await sync();
        expect(controller().training.plans(app.now), isEmpty);
        await expectSettled(plans: 0, sessions: 0);
      },
    );

    test(
      'the same plan on both is there once, with goal and sessions',
      () async {
        final spec = goalOnMac()..remove('id');
        final goal = await entries().add(EntryKind.goals, spec);
        await storePlan(
          entries(),
          planOnMac(name: 'Ten', start: '2030-05-13', goal: goal),
          (plan) => [
            sessionOnMac(plan, '2030-05-14'),
            sessionOnMac(plan, '2030-05-16'),
          ],
        );
        final theirs = plan(goal: mac.setEntry(EntryKind.goals, spec));
        final onMac = session(theirs, '2030-05-14');
        await sync();
        await sync();
        expect(shown().plan.id, theirs);
        expect(shown().sessions, hasLength(2));
        expect(shown().sessions.first.session.id, onMac);
        expect(
          shown().plan.value['goal'],
          mac.entriesOf(EntryKind.goals).keys.single,
        );
        await expectSettled(plans: 1, sessions: 2);
      },
    );

    test('a session waits for its plan, unseen', () async {
      session('later', '2030-05-21');
      expect((await sync()).hasTraining, isTrue);
      expect(controller().training.plans(app.now), isEmpty);
      plan(id: 'later');
      await sync();
      expect(standing(), [(21, null, Verdict.planned)]);
      await expectSettled(plans: 1, sessions: 1);
    });

    test('one linked to a run the Mac lacks waits without an error', () async {
      app.addRun('a', DateTime(2030, 5, 20, 8), hasRoute: false);
      final id = plan();
      await sync();
      final linked = sessionOnMac(
        id,
        '2030-05-14',
        activity: {'source': Origin.health, 'id': 'a'},
      );
      await entries().add(EntryKind.sessions, linked);
      expect((await sync()).hasTraining, isTrue);
      expect(standing(), [(14, 'a', Verdict.done)]);
      expect(mac.entriesOf(EntryKind.sessions), isEmpty);
      expect(controller().hasSyncedTraining, isFalse);
      final start = DateTime(2030, 5, 20, 8);
      // The route is drawn there.
      mac.find('a')!.tcx = trackOf(start, hour);
      await sync();
      await expectSettled(plans: 1, sessions: 1);
    });

    test('another Mac gets them all, and has them at once', () async {
      session(plan(), '2030-05-14');
      await sync();
      await controller().disconnect();
      mac = app.mac = FakeMac(now: () => app.now)..pair();
      app.start();
      expect((await sync()).isComplete, isTrue);
      expect(controller().hasSyncedTraining, isTrue);
      await expectSettled(plans: 1, sessions: 1);
    });

    test(
      'one another Mac lacks the run of waits, also after a start',
      () async {
        final id = plan();
        final linked = session(
          id,
          '2030-05-14',
          activity: {'source': 'garmin', 'id': '7'},
        );
        await sync();
        await expectSettled(plans: 1, sessions: 1);
        // Nothing was changed here, but another Mac has none of it.
        await controller().disconnect();
        mac = app.mac = FakeMac(now: () => app.now)..pair();
        app.start();
        final done = await sync();
        expect((done.hasTraining, done.isComplete), (true, false));
        expect(mac.entriesOf(EntryKind.plans), hasLength(1));
        expect(mac.entriesOf(EntryKind.sessions), isEmpty);
        expect(controller().hasSyncedTraining, isFalse);
        // Nor one it refuses.
        mac.refusesEntry[linked] = 422;
        expect((await sync()).hasTraining, isFalse);
        app.start();
        await controller().open();
        expect(controller().training.isShared, isTrue);
        expect(controller().hasSyncedTraining, isFalse);
        // Until it is gone, too.
        mac.refusesEntry.clear();
        await controller().training.delete(shown().plan);
        await pumpEventQueue();
        expect((await sync()).isComplete, isTrue);
        await expectSettled(plans: 0, sessions: 0);
      },
    );

    test('one the Mac refuses keeps none of the others', () async {
      await sync();
      final id = await storePlan(
        entries(),
        planOnMac(start: '2030-05-13'),
        (plan) => [sessionOnMac(plan, '2030-05-14')],
      );
      final other = await entries().add(
        EntryKind.sessions,
        sessionOnMac(id, '2030-05-16'),
      );
      mac.refusesEntry[other] = 422;
      expect((await sync()).hasTraining, isFalse);
      expect(controller().hasSyncedTraining, isFalse);
      expect(mac.entriesOf(EntryKind.sessions), hasLength(1));
      // Nor is a refused plan forgotten when all the sessions are told.
      mac.refusesEntry
        ..clear()
        ..[await entries().add(
              EntryKind.plans,
              planOnMac(name: 'Refused', start: '2030-05-13'),
            )] =
            422;
      expect((await sync()).hasTraining, isFalse);
      expect(mac.entriesOf(EntryKind.sessions), hasLength(2));
      mac.refusesEntry.clear();
      await sync();
      await expectSettled(plans: 2, sessions: 2);
    });

    test('a Mac with an older app is no error, but has nothing', () async {
      mac.knowsEntries = false;
      await storePlan(
        entries(),
        planOnMac(name: 'Ten', start: '2030-05-13'),
        (plan) => [sessionOnMac(plan, '2030-05-14')],
      );
      expect((await sync()).hasTraining, isTrue);
      expect(shown().sessions, hasLength(1));
      expect(controller().hasSyncedTraining, isFalse);
      expect(controller().training.isShared, isFalse);
      // Nor is an empty list that of the Mac.
      await controller().training.delete(shown().plan);
      await sync();
      expect(controller().hasSyncedTraining, isFalse);
    });

    test('a connection lost on the way keeps what was exchanged', () async {
      plan();
      mac.onRequest = (request) {
        if (request == 'GET entries/sessions') throw const MacUnreachable();
      };
      expect((await sync()).hasTraining, isFalse);
      expect(shown().sessions, isEmpty);
      expect(controller().hasSyncedTraining, isFalse);
      mac.onRequest = null;
      await sync();
      expect(controller().hasSyncedTraining, isTrue);
      // The Mac may have changed something since.
      mac.onRequest = (request) {
        if (request == 'GET entries/plans') throw const MacRefusal(500);
      };
      expect((await sync()).hasTraining, isFalse);
      expect(controller().hasSyncedTraining, isFalse);
    });

    test(
      'a plan made here follows a goal that is there under another ID',
      () async {
        final spec = goalOnMac()..remove('id');
        final goal = await entries().add(EntryKind.goals, spec);
        await storePlan(
          entries(),
          planOnMac(name: 'Ten', start: '2030-05-13', goal: goal),
          (plan) => const [],
        );
        final theirs = mac.setEntry(EntryKind.goals, spec);
        expect(theirs, isNot(goal));
        await sync();
        expect(shown().plan.value['goal'], theirs);
        await expectSettled(plans: 1, sessions: 0);
      },
    );

    test('another Mac has nothing of them until it was asked', () async {
      plan();
      await sync();
      expect(controller().training.isShared, isTrue);
      final training = controller().training;
      await controller().disconnect();
      mac
        ..isReachable = false
        ..pair();
      app.start();
      await controller().open();
      expect(controller().isPaired, isTrue);
      expect(controller().training.isShared, isFalse);
      expect(training.isShared, isFalse);
    });

    test('nor one paired without leaving the one before', () async {
      plan();
      await sync();
      expect(controller().training.isShared, isTrue);
      mac.isReachable = false;
      await controller().pair(mac.stored!);
      await pumpEventQueue();
      expect(controller().training.plans(app.now), hasLength(1));
      expect(controller().training.isShared, isFalse);
    });

    test(
      'without the Mac they are there at once, also after a start',
      () async {
        final id = plan();
        session(id, '2030-05-21');
        await sync();
        mac.isReachable = false;
        app.start();
        await controller().open();
        expect(standing(), [(21, null, Verdict.planned)]);
        await controller().disconnect();
        expect(standing(), hasLength(1));
        expect(controller().training.isShared, isFalse);
        expect(controller().hasSyncedTraining, isFalse);
      },
    );

    test('an archived one taken back is so on the Mac', () async {
      final id = plan();
      mac.setEntry(EntryKind.plans, {
        ...mac.entriesOf(EntryKind.plans)[id]!.value,
        'archived': true,
      }, id: id);
      session(id, '2030-05-20');
      await sync();
      final training = controller().training;
      expect(training.plans(app.now), isEmpty);
      final day = Period.day(DateTime(2030, 5, 20));
      expect(training.sessionsIn(day, app.now), isEmpty);
      app.now = app.now.add(const Duration(minutes: 1));
      await training.restore(training.archived(app.now).single.plan);
      await pumpEventQueue();
      expect(training.archived(app.now), isEmpty);
      expect(training.sessionsIn(day, app.now), hasLength(1));
      expect(mac.entriesOf(EntryKind.plans)[id]!.value['archived'], isFalse);
      await expectSettled(plans: 1, sessions: 1);
    });
  });

  group('changed here', () {
    TrainingController training() => controller().training;

    SessionForm form([int index = 0]) =>
        SessionForm.of(shown(), shown().sessions[index]);

    /// What the Mac has of the only session.
    Map<String, dynamic> onMac() =>
        mac.entriesOf(EntryKind.sessions).values.single.value;

    /// The exchange that a change begins at once.
    Future<void> done() async {
      app.now = app.now.add(const Duration(minutes: 1));
      await pumpEventQueue(times: 60);
    }

    test('a session is changed on the Mac at once', () async {
      final id = plan();
      session(id, '2030-05-21');
      await sync();
      final changed = form()
        ..day = DateTime(2030, 6, 1)
        ..kilometers = 8
        ..kind = SessionKind.intervals
        ..note = 'Track';
      await training().saveSession(changed);
      await done();
      expect(onMac(), {
        ...sessionOnMac(
          id,
          '2030-06-01',
          week: 2,
          kind: 'intervals',
          distance: 8.0,
          structure: {'reps': 4, 'metres': 1000, 'rest': 120},
        ),
        'note': 'Track',
        'edited': true,
      });
      await expectSettled(plans: 1, sessions: 1);
    });

    test(
      'a session has only what was changed, the rest as on the Mac',
      () async {
        final id = plan();
        final one = session(id, '2030-05-14');
        run('a', DateTime(2030, 5, 14));
        await sync();
        final open = form()..run = (run: null, isNone: true);
        session(id, '2030-05-14', id: one, distance: 9);
        await sync();
        await training().saveSession(open);
        await done();
        expect(
          (onMac()['distance'], onMac()['unlinked'], onMac()['edited']),
          (9, true, false),
        );
      },
    );

    test('without a change nothing is stored or told', () async {
      session(plan(), '2030-05-21');
      await sync();
      mac.requests.clear();
      await training().saveSession(form());
      await done();
      expect(mac.requests, isEmpty);
    });

    test('a session is skipped and back, added and deleted', () async {
      final id = plan();
      session(id, '2030-05-14');
      await sync();
      await training().skipSession(form(), isSkipped: true);
      await done();
      expect((onMac()['skipped'], onMac()['edited']), (true, false));
      expect(shown().sessions.single.verdict, Verdict.skipped);
      await training().skipSession(form(), isSkipped: false);
      await done();
      expect(onMac()['skipped'], false);

      await training().saveSession(SessionForm.add(shown(), 1)..kilometers = 3);
      await done();
      expect(standing().map((session) => session.$1), [14, 20]);
      await expectSettled(plans: 1, sessions: 2);
      await training().deleteSession(shown().sessions.first.session);
      await done();
      expect(onMac()['date'], '2030-05-20');
      await expectSettled(plans: 1, sessions: 1);
    });

    test('a plan is renamed and archived on the Mac', () async {
      plan();
      await sync();
      await training().rename(shown().plan, ' Spring ');
      await done();
      await training().archive(shown('Spring').plan);
      await done();
      final value = mac.entriesOf(EntryKind.plans).values.single.value;
      expect((value['name'], value['archived']), ('Spring', true));
      expect(value['days'], [1, 3, 6]);
    });

    test(
      'an adapted plan is so on the Mac, without the old sessions',
      () async {
        final id = plan();
        session(id, '2030-05-14');
        final old = session(id, '2030-05-21');
        final kept = session(id, '2030-05-23', skipped: true);
        await sync();
        await training().adapt(shown().plan, const Baseline(vo2max: 46));
        await done();
        await done();
        final sessions = mac.entriesOf(EntryKind.sessions);
        expect(sessions, isNot(contains(old)));
        expect(sessions, contains(kept));
        expect(sessions.length, greaterThan(10));
        await expectSettled(plans: 1, sessions: sessions.length);
      },
    );

    test('a run is linked by the name the Mac has it under', () async {
      final start = DateTime(2030, 5, 14, 8);
      mac.add(const Origin('garmin', '7'), start, distanceMeters: 5000);
      app.addRun('a', start);
      session(plan(), '2030-05-16');
      await sync();
      await sync();
      expect(standing().single.$2, null);
      await training().saveSession(form()..run = (run: 'a', isNone: false));
      await done();
      expect(onMac()['activity'], {'source': 'garmin', 'id': '7'});
      expect(onMac()['edited'], false);
      expect(standing().single.$2, 'a');
      await sync();
      expect(standing().single.$2, 'a');
      expect(training().isTold, isTrue);
    });

    test('the runs to choose from are around all days of the plan', () async {
      app.now = DateTime(2030, 7, 12, 15);
      final id = plan();
      final first = session(id, '2030-05-13');
      final last = session(id, '2030-07-07');
      run('before', DateTime(2030, 5, 10));
      run('inside', DateTime(2030, 6, 10));
      run('after', DateTime(2030, 7, 10));
      await sync();
      for (final (index, day, expected) in [
        (0, DateTime(2030, 5, 13), 'before'),
        (0, DateTime(2030, 6, 12), 'inside'),
        (1, DateTime(2030, 7, 7), 'after'),
      ]) {
        final runs = training().runsFor(form(index)..day = day)!;
        expect([for (final (run, _) in runs.others) run.id], [expected]);
      }
      // Also on days that have no session around them yet.
      mac.deleteEntry(EntryKind.sessions, last);
      await sync();
      final moved = form()..day = DateTime(2030, 6, 12);
      expect(training().runsFor(moved)!.others.single.$1.id, 'inside');
      session(id, '2030-06-20');
      mac.deleteEntry(EntryKind.sessions, first);
      await sync();
      final earlier = form()..day = DateTime(2030, 5, 13);
      expect(training().runsFor(earlier)!.others.single.$1.id, 'before');
    });

    test(
      'a link the Mac made goes with the run that is deleted here',
      () async {
        final start = DateTime(2030, 5, 14, 8);
        mac.add(const Origin('garmin', '7'), start, distanceMeters: 5000);
        app.addRun('a', start);
        app.addRun('b', DateTime(2030, 5, 19, 8));
        final id = plan();
        await sync();
        // Under its own name, which is another one here.
        session(id, '2030-05-16', activity: {'source': 'garmin', 'id': '7'});
        await sync();
        expect(standing().single.$2, 'a');
        app.lose('a');
        await sync();
        await sync();
        expect(onMac()['activity'], null);
        expect(controller().hasSyncedTraining, isTrue);
      },
    );

    test('a link stays while its run is here, deleted once or not', () async {
      app.addRun('a', DateTime(2030, 5, 14, 8));
      session(plan(), '2030-05-16');
      await sync();
      await training().saveSession(form()..run = (run: 'a', isNone: false));
      await done();
      await (await app.store.database).insert('deleted', {
        'source': Origin.health,
        'id': 'a',
        'recorded_ms': 0,
        'mac_key': null,
        'by_mac': 0,
        'was_there': 1,
        'told': 1,
      });
      await training().rename(shown().plan, 'Ten');
      await done();
      expect(onMac()['activity'], {'source': Origin.health, 'id': 'a'});
    });

    for (final here in [true, false]) {
      test(
        'a link goes with its run, deleted ${here ? 'here' : 'on the Mac'}',
        () async {
          app.addRun('a', DateTime(2030, 5, 14, 8));
          app.addRun('b', DateTime(2030, 5, 19, 8));
          session(plan(), '2030-05-16');
          await sync();
          await training().saveSession(form()..run = (run: 'a', isNone: false));
          await done();
          expect(onMac()['activity'], {'source': Origin.health, 'id': 'a'});
          here ? app.lose('a') : mac.remove('a');
          await sync();
          await sync();
          final stored = (await entries().all(EntryKind.sessions)).single.value;
          expect(stored['activity'], null);
          expect(onMac()['activity'], null);
          expect(controller().hasSyncedTraining, isTrue);
        },
      );

      for (final changedHere in [true, false]) {
        test('a session whose run was deleted ${here ? 'here' : 'on the Mac'} '
            'keeps what was changed ${changedHere ? 'here' : 'there'} '
            'afterwards', () async {
          app.addRun('a', DateTime(2030, 5, 14, 8));
          app.addRun('b', DateTime(2030, 5, 19, 8));
          final id = plan();
          final one = session(id, '2030-05-16');
          await sync();
          await training().saveSession(form()..run = (run: 'a', isNone: false));
          await done();
          await expectSettled(plans: 1, sessions: 1);

          mac.isReachable = false;
          app.now = app.now.add(hour);
          here ? app.lose('a') : mac.remove('a');
          // Finds out what was deleted here, but not the Mac.
          await controller().readAndSync();
          app.now = app.now.add(hour);
          const other = {'source': Origin.health, 'id': 'b'};
          if (changedHere) {
            await training().saveSession(form()..note = 'Later');
          } else {
            mac.setEntry(EntryKind.sessions, {
              ...sessionOnMac(id, '2030-05-17', distance: 9, activity: other),
              'note': 'Later',
            }, id: one);
          }
          await done();
          app.now = app.now.add(hour);
          mac.isReachable = true;
          await sync();
          final stored = (await entries().all(EntryKind.sessions)).single.value;
          expect(stored['note'], 'Later');
          expect(stored['activity'], changedHere ? null : other);
          expect(stored['distance'], changedHere ? 5 : 9);
          await expectSettled(plans: 1, sessions: 1);
        });
      }
    }

    test('a plan keeps its goal if a run was deleted meanwhile', () async {
      app.addRun('a', DateTime(2030, 5, 14, 8));
      app.addRun('b', DateTime(2030, 5, 19, 8));
      session(plan(), '2030-05-16');
      await sync();
      await training().saveSession(form()..run = (run: 'a', isNone: false));
      await done();
      mac.isReachable = false;
      app.lose('a');
      await controller().readAndSync();
      final id = await training().create(
        NewPlan(
          const Baseline(weekly: 24, longest: 9),
          (PlanDraft(today: app.now)..targetSeconds = 2700).input,
        ),
        withGoal: true,
        language: 'en',
      );
      await done();
      mac.isReachable = true;
      await sync();
      final goal = mac.entriesOf(EntryKind.goals).keys.single;
      expect(mac.entriesOf(EntryKind.plans)[id]!.value['goal'], goal);
      expect(shown().sessions.single.session.activityKey, null);
    });
  });

  group('one made here', () {
    /// 10 km in 45 minutes from the next Monday on, with a goal if [withGoal].
    Future<String> make({
      bool withGoal = true,
      TrainingTarget target = TrainingTarget.race,
    }) async {
      final draft = PlanDraft(today: app.now)
        ..target = target
        ..targetSeconds = 2700;
      return controller().training.create(
        NewPlan(const Baseline(weekly: 24, longest: 9), draft.input),
        withGoal: withGoal,
        language: 'en',
      );
    }

    String? goalOf(Map<String, dynamic> plan) => plan['goal'] as String?;
    Map<String, dynamic> planThere() =>
        mac.entriesOf(EntryKind.plans).values.single.value;

    test('arrives on the Mac with goal and sessions, that at once', () async {
      await sync();
      mac.requests.clear();
      final id = await make();
      expect(controller().goals.goals.single.name, '10 km in 0:45:00');
      await pumpEventQueue();
      expect(mac.entriesOf(EntryKind.plans).keys, [id]);
      expect(mac.entriesOf(EntryKind.goals).keys, [goalOf(planThere())]);
      await expectSettled(plans: 1, sessions: 24);
    });

    test('waits for the Mac with all of it', () async {
      await sync();
      expect(controller().hasSyncedTraining, isTrue);
      mac.isReachable = false;
      await make();
      await pumpEventQueue();
      expect(controller().hasSyncedTraining, isFalse);
      for (final kind in [
        EntryKind.goals,
        EntryKind.plans,
        EntryKind.sessions,
      ]) {
        expect(await entries().untold(kind), isNot(0), reason: kind.name);
      }
      mac.isReachable = true;
      await sync();
      await expectSettled(plans: 1, sessions: 24);
    });

    test('is rated by the runs like any other', () async {
      app.now = DateTime(2030, 5, 20, 15);
      await make(withGoal: false);
      app.now = DateTime(2030, 5, 21, 15);
      run('a', DateTime(2030, 5, 21), meters: 9000);
      await sync();
      final first = shown('10 km in 0:45:00').sessions.first;
      expect(first.session.day, DateTime(2030, 5, 21));
      expect(first.run?.id, 'a');
      expect(first.verdict, isNotNull);
    });

    test('is the same as one made on the Mac', () async {
      final id = await make();
      final here = (await entries().all(EntryKind.plans)).single.value;
      final goal = (await entries().all(EntryKind.goals)).single;
      // The Mac made the goal and the plan itself, with one of the sessions.
      final there = mac.setEntry(EntryKind.goals, goal.value);
      final planId = mac.setEntry(EntryKind.plans, {...here, 'goal': there});
      final first = (await entries().all(EntryKind.sessions)).first;
      mac.setEntry(EntryKind.sessions, {...first.value, 'plan': planId});
      await sync();
      expect(planId, isNot(id));
      expect(controller().goals.goals, hasLength(1));
      final plan = (await entries().all(EntryKind.plans)).single;
      expect((plan.id, goalOf(plan.value)), (planId, there));
      expect(shown('10 km in 0:45:00').sessions, hasLength(24));
      await expectSettled(plans: 1, sessions: 24);
    });

    test('stays without its goal, and the goal without it', () async {
      await sync();
      await make();
      await pumpEventQueue();
      await controller().goals.delete(controller().goals.goals.single);
      await pumpEventQueue();
      expect(shown('10 km in 0:45:00').sessions, hasLength(24));
      expect(mac.entriesOf(EntryKind.plans), hasLength(1));
      expect((await sync()).isComplete, isTrue);

      app.now = app.now.add(const Duration(days: 7));
      await make();
      await pumpEventQueue();
      await controller().training.delete(
        controller().training.plans(app.now).first.plan,
      );
      await pumpEventQueue();
      expect(controller().goals.goals, hasLength(1));
      expect(mac.entriesOf(EntryKind.goals), hasLength(1));
      await expectSettled(plans: 1, sessions: 24);
    });

    test('stays if the goal is deleted on the Mac', () async {
      await sync();
      await make();
      await pumpEventQueue();
      mac.deleteEntry(
        EntryKind.goals,
        mac.entriesOf(EntryKind.goals).keys.single,
      );
      await sync();
      expect(controller().goals.goals, isEmpty);
      expect(shown('10 km in 0:45:00').sessions, hasLength(24));
      await expectSettled(plans: 1, sessions: 24);
    });

    test('is all there after a start, without a Mac, too', () async {
      mac.stored = null;
      app.start();
      await controller().open();
      await make(target: TrainingTarget.shape);
      app.start();
      await controller().open();
      expect(shown('Get in shape').sessions, isNotEmpty);
      expect(controller().goals.goals, hasLength(1));
    });
  });

  group('the runs rate the sessions', () {
    /// A run along the equator, each kilometre in so many seconds.
    void runOf(String id, DateTime start, List<int> seconds) {
      final points = <RoutePoint>[];
      var time = start;
      for (final (kilometer, pace) in seconds.indexed) {
        for (var part = 0; part < 10; part++) {
          points.add(
            RoutePoint(
              time: time,
              latitude: 0,
              longitude: (kilometer + part / 10) / 111.195,
              // Without one the Mac does not count it.
              altitude: 200,
            ),
          );
          time = time.add(Duration(seconds: pace ~/ 10));
        }
      }
      points.add(
        RoutePoint(
          time: time,
          latitude: 0,
          longitude: (seconds.length + 0.001) / 111.195,
          altitude: 200,
        ),
      );
      app.health.allWorkouts.add(
        // Its own distance is not that of the route.
        workout(
          id,
          start,
          length: time.difference(start),
          distanceMeters: 9000,
        ),
      );
      app.health.allRoutes.add(
        HealthRoute(
          start: start,
          end: time,
          sourceId: watch,
          sourceName: 'Watch',
          points: points,
        ),
      );
    }

    test(
      'by the route: its length, its splits and the heart rate on it',
      () async {
        final start = DateTime(2030, 5, 14, 8);
        runOf('a', start, const [400, 300, 320, 340, 400]);
        (app.health.allSamples[HealthKind.heartRate] ??= []).addAll([
          for (var minute = 0; minute < 29; minute++)
            sample(start.add(Duration(minutes: minute)), 150),
        ]);
        final id = plan();
        Map<String, Object?> intervals(int reps) => sessionOnMac(
          id,
          '2030-05-14',
          kind: 'intervals',
          distance: 5,
          pace: (280, 290),
          structure: {'reps': reps, 'metres': 1000, 'rest': 90},
        );
        final one = mac.setEntry(EntryKind.sessions, intervals(3));
        await sync();
        void expectIt(double pace, Verdict verdict) {
          final MapEntry(value: status) = shown().sessions
              .asMap()
              .entries
              .single;
          expect(status.check!.workPace, closeTo(pace, 1));
          expect(status.run!.kilometers, closeTo(5, 0.02));
          expect(status.run!.bpm, 150);
          expect(status.verdict, verdict);
        }

        // The three fastest, by more than 15 s slower than planned.
        expectIt(320, Verdict.tooEasy);
        // From what was stored.
        app.start();
        await controller().open();
        await sync();
        expectIt(320, Verdict.tooEasy);
        app.now = app.now.add(const Duration(minutes: 1));
        mac.setEntry(EntryKind.sessions, intervals(1), id: one);
        await sync();
        expectIt(300, Verdict.done);
      },
    );

    test(
      'one a day before the first session, and one after the last',
      () async {
        run('before', DateTime(2030, 5, 13));
        run('after', DateTime(2030, 5, 17));
        final id = plan();
        session(id, '2030-05-14');
        session(id, '2030-05-16');
        await sync();
        expect(standing(), [
          (14, 'before', Verdict.done),
          (16, 'after', Verdict.done),
        ]);
      },
    );

    test('of two runs as close the earlier one', () async {
      run('second', DateTime(2030, 5, 14, 5));
      run('first', DateTime(2030, 5, 14));
      session(plan(), '2030-05-14');
      await sync();
      expect(standing(), [(14, 'first', Verdict.done)]);
    });

    test(
      'of two sessions of a day that with the first ID, as on the Mac',
      () async {
        run('a', DateTime(2030, 5, 14));
        final id = plan();
        for (final known in ['b', 'a', 'c']) {
          session(id, '2030-05-14', id: known);
        }
        await sync();
        expect(
          [
            for (final status in shown().sessions)
              (status.session.id, status.run?.id),
          ],
          [('a', 'a'), ('b', null), ('c', null)],
        );
      },
    );

    test('not one that was skipped, or that is to have none', () async {
      run('a', DateTime(2030, 5, 14));
      run('b', DateTime(2030, 5, 17));
      final id = plan();
      session(id, '2030-05-14', skipped: true);
      session(id, '2030-05-17', unlinked: true);
      await sync();
      expect(standing(), [
        (14, null, Verdict.skipped),
        (17, null, Verdict.missed),
      ]);
    });

    test('anew with the next day', () async {
      session(plan(), '2030-05-20');
      await sync();
      expect(standing(), [(20, null, Verdict.planned)]);
      app.now = app.now.add(hour * 24);
      // It may have been done since the last read.
      expect(standing(), [(20, null, null)]);
      await sync();
      expect(standing(), [(20, null, Verdict.missed)]);
    });

    test('of days since the last read only with the next one', () async {
      final id = plan();
      for (final day in ['17', '18', '19', '21', '23']) {
        session(id, '2030-05-$day');
      }
      await sync();
      expect(standing().take(3), [
        (17, null, Verdict.missed),
        (18, null, Verdict.missed),
        (19, null, Verdict.missed),
      ]);
      run('a', DateTime(2030, 5, 21));
      app.now = DateTime(2030, 5, 23, 9);
      // Read on Monday, the 20th, on which a run for the 19th was still possible.
      final before = [
        (17, null, Verdict.missed),
        (18, null, Verdict.missed),
        (19, null, null),
        (21, null, null),
        (23, null, Verdict.planned),
      ];
      expect(standing(), before);
      // Nor after a start, as long as Apple Health cannot be read.
      app.start();
      app.health.accessError = const FormatException('broken');
      await controller().open();
      await app.shown.comeBack();
      await pumpEventQueue();
      expect(standing(), before);
      expect((shown().isRated, shown().kilometers), (false, null));
      app.health.accessError = null;
      await sync();
      expect(standing(), [
        (17, null, Verdict.missed),
        (18, null, Verdict.missed),
        (19, null, Verdict.missed),
        (21, 'a', Verdict.done),
        (23, null, Verdict.planned),
      ]);
    });

    test('two on one day, one a day late, and one that is deleted', () async {
      run('short', DateTime(2030, 5, 14), meters: 2000);
      run('long', DateTime(2030, 5, 14), meters: 5000);
      run('late', DateTime(2030, 5, 17), meters: 5000);
      // No run, so it does no session.
      app.addRun(
        'ride',
        DateTime(2030, 5, 18, 8),
        sport: 'biking',
        hasRoute: false,
      );
      final id = plan();
      for (final day in ['14', '16', '18']) {
        session(id, '2030-05-$day');
      }
      await sync();
      expect(standing(), [
        (14, 'long', Verdict.done),
        (16, 'late', Verdict.done),
        (18, null, Verdict.missed),
      ]);
      // It stands on the day of the run.
      final training = controller().training;
      List<String?> on(int day) => [
        for (final status in training.sessionsIn(
          Period.day(DateTime(2030, 5, day)),
          app.now,
        ))
          status.run?.id,
      ];
      expect(
        [on(16), on(17), on(18)],
        [
          isEmpty,
          ['late'],
          [null],
        ],
      );
      expect(training.sessionOf('late', app.now)!.session.day.day, 16);
      expect(training.sessionOf('short', app.now), null);

      app
        ..lose('long')
        ..lose('late');
      await sync();
      await sync();
      expect(standing(), [
        (14, 'short', Verdict.partial),
        (16, null, Verdict.missed),
        (18, null, Verdict.missed),
      ]);
    });

    test(
      'a link by hand counts on any day, one to a run that is gone not',
      () async {
        app.addRun('a', DateTime(2030, 5, 20, 8));
        final id = plan();
        session(
          id,
          '2030-05-14',
          activity: {'source': Origin.health, 'id': 'a'},
        );
        session(id, '2030-05-20');
        final gone = session(
          id,
          '2030-05-16',
          activity: {'source': 'garmin', 'id': '7'},
        );
        run('b', DateTime(2030, 5, 16));
        await sync();
        expect(
          [for (final (day, run, _) in standing()) (day, run)],
          // As on the Mac, that has no link then.
          [(14, 'a'), (16, 'b'), (20, null)],
        );
        expect(await entries().all(EntryKind.sessions), hasLength(3));
        expect(gone, isNotEmpty);
      },
    );

    test(
      'a run before the last read of Apple Health is not missing yet',
      () async {
        final id = plan();
        session(id, '2030-05-14');
        session(id, '2030-05-21');
        await controller().sync();
        await pumpEventQueue();
        // The activities were never read.
        expect(standing(), [(14, null, null), (21, null, Verdict.planned)]);
        expect((shown().isRated, shown().kilometers), (false, null));
        await sync();
        expect((shown().isRated, shown().kilometers), (true, 0));
      },
    );

    test('after an error they are read again with the next read', () async {
      session(plan(), '2030-05-14');
      await sync();
      run('a', DateTime(2030, 5, 14));
      run('b', DateTime(2030, 5, 15));
      // On the way, after the first of the two.
      final first = Completer<void>();
      var reads = 0;
      app.health.onRoutes = () async {
        if (++reads > 1) throw const FormatException('broken');
        await first.future;
      };
      await app.shown.refresh();
      final read = controller().training.runsRead;
      final shares = <double?>[];
      read.addListener(() => shares.add(read.value?.share));
      first.complete();
      await pumpEventQueue();
      expect(shares, [0.5, null]);
      // What was found before stays.
      expect(standing(), [(14, null, Verdict.missed)]);
      app.health.onRoutes = null;
      await sync();
      expect(standing(), [(14, 'a', Verdict.done)]);
    });

    test(
      'heart rate above zone 2 is too hard once the zones are known',
      () async {
        run('a', DateTime(2030, 5, 14));
        session(plan(), '2030-05-14');
        await sync();
        expect(standing(), [(14, 'a', Verdict.done)]);
        var told = 0;
        controller().training.addListener(() => told++);
        await controller().profile.enter(Detail.maximumHeartRate, 150);
        expect(controller().training.zoneTwo, lessThan(125));
        expect(standing(), [(14, 'a', Verdict.tooHard)]);
        expect(told, greaterThan(0));
      },
    );
  });
}
