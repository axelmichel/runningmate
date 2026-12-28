import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/goals/goals.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/period.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/mac/mac_link.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_store.dart';

/// The goals as iPhone and Mac exchange them, with both in memory.
void main() {
  late DateTime now;
  late FakeHealth health;
  late FakeMac mac;
  late HealthStore store;
  late MacController controller;
  late EntryStore entries;

  /// Starts the app again; what is stored stays.
  void start() {
    final shown = HealthController(health, store, now: () => now);
    controller = MacController(
      health: shown,
      profile: profileOf(shown, health, store),
      source: health,
      healthStore: store,
      access: mac.access,
      background: inTest,
    );
  }

  setUp(() {
    // A Thursday; its week began on May 20.
    now = DateTime(2030, 5, 23, 15);
    health = FakeHealth();
    mac = FakeMac(now: () => now)
      ..pair()
      ..goals = [goalOnMac()];
    store = memoryStore(now: () => now);
    entries = EntryStore(store);
    start();
  });

  Future<SyncDone> sync() async {
    now = now.add(const Duration(minutes: 1));
    return (await controller.readAndSync())! as SyncDone;
  }

  /// What was done in the running period, by the name of the goal.
  Map<String, double> standing() => {
    for (final progress in controller.goals.progress(now))
      progress.goal.name: progress.current.value,
  };

  /// It is that, also after the app is started again without the Mac.
  Future<void> expectStored(Map<String, double> expected) async {
    expect(standing(), expected);
    start();
    await controller.open();
    expect(standing(), expected);
  }

  /// Nothing the Mac counted is left; [own] goals stay with the numbers of the iPhone.
  Future<void> expectNothingStored([Map<String, double> own = const {}]) async {
    await expectStored(own);
    expect(await (await store.database).query('mac_goals'), isEmpty);
  }

  test('there are none without a Mac', () async {
    mac.stored = null;
    await controller.readAndSync();
    await expectNothingStored();
    expect(mac.requests, isEmpty);
  });

  test('come with the activities that were just exchanged', () async {
    final run = DateTime(2030, 5, 21, 8);
    health
      ..allWorkouts = [workout('a', run, distanceMeters: 5000)]
      ..allRoutes = [route(run, const Duration(hours: 1))];
    mac.add(
      const Origin('garmin', '7'),
      DateTime(2030, 5, 20, 8),
      distanceMeters: 7000,
    );
    expect((await sync()).hasGoals, isTrue);
    expect(
      mac.requests.indexOf('GET goals'),
      greaterThan(mac.requests.lastIndexOf('PUT healthkit/a')),
    );
    // Only what the Mac finds by itself comes later.
    expect(mac.requests.last, 'GET segments');
    await expectStored({'Goal': 2});
  });

  test('count what the Mac counts, with its numbers', () async {
    // Without a route it waits there for one.
    health.allWorkouts = [
      workout('indoors', DateTime(2030, 5, 21, 8), distanceMeters: 5000),
    ];
    mac.goals = [goalOnMac(metric: 'distance', target: 30)];
    mac.add(
      const Origin('garmin', '7'),
      DateTime(2030, 5, 20, 8),
      distanceMeters: 5120,
    );
    await sync();
    await expectStored({'Goal': 5.12});
  });

  test('go on without the Mac when the next week begins', () async {
    mac.add(const Origin('garmin', '7'), DateTime(2030, 5, 20, 8));
    await sync();
    now = DateTime(2030, 5, 27);
    await expectStored({'Goal': 0});
    expect(controller.goals.progress(now).single.history.last.value, 1);
  });

  test('follow what is changed on the Mac', () async {
    mac
      ..add(const Origin('garmin', '7'), DateTime(2030, 5, 20, 8))
      ..add(const Origin('garmin', '8'), DateTime(2030, 5, 22, 8));
    await sync();
    await expectStored({'Goal': 2});
    // An activity is deleted.
    mac.remove('garmin/7');
    await sync();
    await expectStored({'Goal': 1});
    // The goal is changed, and another one set.
    mac.goals = [
      goalOnMac(name: 'Changed'),
      goalOnMac(name: 'Far', metric: 'distance', target: 100),
    ];
    await sync();
    await expectStored({'Changed': 1, 'Far': 5});
    // One is deleted or archived, then the other.
    mac.goals = [mac.goals.last];
    await sync();
    await expectStored({'Far': 5});
    mac.goals = [];
    await sync();
    await expectStored({});
  });

  test('an activity deleted on the iPhone does not count any more', () async {
    final runs = [DateTime(2030, 5, 21, 8), DateTime(2030, 5, 22, 8)];
    health
      ..allWorkouts = [
        for (final (index, run) in runs.indexed)
          workout('$index', run, distanceMeters: 5000 + 1000 * index),
      ]
      ..allRoutes = [
        for (final run in runs) route(run, const Duration(hours: 1)),
      ];
    await sync();
    await expectStored({'Goal': 2});
    health.allWorkouts.removeLast();
    await sync();
    await expectStored({'Goal': 1});
  });

  test('stay once disconnected here, with the numbers of the iPhone', () async {
    await sync();
    expect(standing(), hasLength(1));
    await controller.disconnect();
    await expectNothingStored({'Goal': 0});
  });

  test('stay once disconnected on the Mac', () async {
    await sync();
    mac.token = null;
    expect(await controller.readAndSync(), isA<DisconnectedByMac>());
    await expectNothingStored({'Goal': 0});
  });

  test('disconnecting while they are asked for stores no numbers', () async {
    late Future<void> ending;
    mac.onRequest = (request) {
      if (request == 'GET goals') ending = controller.disconnect();
    };
    expect(await controller.readAndSync(), isNull);
    await ending;
    await expectNothingStored({'Goal': 0});
  });

  test('those of an old Mac show with another one once it counted', () async {
    await sync();
    // Restored on a new iPhone, whose keychain is empty.
    final other = FakeMac(now: () => now, seed: 9)
      ..pair()
      ..goals = [goalOnMac(name: 'Other')];
    final paired = other.stored!;
    mac = other..stored = null;
    start();
    await controller.open();
    expect(standing(), {'Goal': 0});
    other.isReachable = false;
    await controller.pair(paired);
    expect(standing(), {'Goal': 0});
    while (controller.isSyncing) {
      await Future<void>.delayed(Duration.zero);
    }
    await expectNothingStored({'Goal': 0});
    other.isReachable = true;
    await sync();
    // They are the user's, so the new Mac has them, too.
    await expectStored({'Goal': 0, 'Other': 0});
    expect(other.goals, hasLength(2));
  });

  test('stay as they were if the Mac has an error', () async {
    await sync();
    mac
      ..goals = [goalOnMac(name: 'Changed')]
      ..refusesGoals = 500;
    final outcome = await sync();
    // The activities are exchanged all the same.
    expect((outcome.hasGoals, outcome.exchanged.failed), (false, 0));
    expect(controller.syncedAt, now);
    await expectStored({'Goal': 0});
    mac.refusesGoals = null;
    expect((await sync()).hasGoals, isTrue);
    await expectStored({'Changed': 0});
  });

  test('stay as they were if the connection breaks', () async {
    await sync();
    mac.onRequest = (request) {
      if (request == 'GET goals') throw const MacUnreachable();
    };
    expect((await sync()).hasGoals, isFalse);
    await expectStored({'Goal': 0});
  });

  test('the iPhone counts if the app of the Mac is older', () async {
    await sync();
    mac.refusesGoals = 404;
    expect((await sync()).hasGoals, isTrue);
    await expectNothingStored({'Goal': 0});
  });

  test('a disconnection noticed only then counts', () async {
    await sync();
    mac.refusesGoals = 401;
    expect(await controller.readAndSync(), isA<DisconnectedByMac>());
    expect(controller.isPaired, isFalse);
    await expectNothingStored({'Goal': 0});
  });

  test('a match of the details alone does not ask for them', () async {
    await sync();
    mac.requests.clear();
    await controller.setMatches(true);
    expect(mac.requests, contains('GET details'));
    expect(mac.requests, isNot(contains('GET goals')));
    expect(standing(), {'Goal': 0});
  });

  group('without a Mac', () {
    final run = DateTime(2030, 5, 21, 8);

    setUp(() => mac.stored = null);

    Future<void> counting(List<Map<String, Object?>> goals) async {
      await ownGoals(store, goals);
      start();
      await controller.open();
      await controller.health.refresh();
      await controller.goals.load();
    }

    test('the iPhone counts its own activities', () async {
      health.allWorkouts = [
        workout('a', run, distanceMeters: 5000),
        workout(
          'b',
          run.add(const Duration(days: 1)),
          sport: 'swimming',
          distanceMeters: 1000,
        ),
      ];
      await counting([
        goalOnMac(name: 'runs'),
        goalOnMac(name: 'all', sport: 'All', metric: 'distance'),
        goalOnMac(name: 'time', metric: 'duration'),
      ]);
      expect(standing(), {'runs': 1, 'all': 6, 'time': 3600});
    });

    test('a climb is read from the route', () async {
      health
        ..allWorkouts = [workout('a', run)]
        ..allRoutes = [route(run, const Duration(hours: 1), climb: 200)];
      await counting([goalOnMac(metric: 'elevation', target: 100)]);
      await pumpEventQueue();
      expect(standing()['Goal'], greaterThan(100));
      expect(controller.goals.stars(now).keys, ['a']);
    });

    test('a climb is read for a new goal and for a new activity', () async {
      health
        ..allWorkouts = [workout('a', run)]
        ..allRoutes = [route(run, const Duration(hours: 1), climb: 200)];
      await counting([]);
      await controller.goals.save({
        ...goalOnMac(metric: 'elevation', target: 1000),
      });
      await pumpEventQueue();
      final before = standing()['Goal']!;
      expect(before, greaterThan(100));
      final next = run.add(const Duration(days: 1));
      health
        ..allWorkouts.add(workout('b', next))
        ..allRoutes.add(route(next, const Duration(hours: 1), climb: 200));
      now = now.add(const Duration(minutes: 1));
      await controller.health.refresh();
      await pumpEventQueue();
      expect(standing()['Goal'], closeTo(2 * before, 0.01));
    });

    test('a climb that could not be read is tried again', () async {
      health
        ..allWorkouts = [workout('a', run)]
        ..allRoutes = [route(run, const Duration(hours: 1), climb: 200)]
        ..routesError = const HealthLocked();
      await counting([goalOnMac(metric: 'elevation', target: 100)]);
      await pumpEventQueue();
      expect(standing(), {'Goal': 0});
      health.routesError = null;
      now = now.add(const Duration(minutes: 1));
      await controller.goals.load();
      await pumpEventQueue();
      expect(standing()['Goal'], greaterThan(100));
    });

    group('while the routes for a climb are read', () {
      final week = Period.week(run);

      /// Two runs, of which the route of the older one is not there before [gate] opens.
      late Completer<void> gate;

      setUp(() async {
        gate = Completer();
        final next = run.add(const Duration(days: 1));
        health
          ..allWorkouts = [workout('a', run), workout('b', next)]
          ..allRoutes = [
            for (final start in [run, next])
              route(start, const Duration(hours: 1), climb: 200),
          ]
          ..onRoutes = () async {
            if (health.routeReads > 1) await gate.future;
          };
        await counting([]);
        // Does not wait for them.
        await controller.goals.save({
          ...goalOnMac(metric: 'elevation', target: 300),
        });
        await pumpEventQueue();
      });

      test('it is known how far that is, and nothing missed', () async {
        final goals = controller.goals;
        expect(goals.climbsRead.value?.share, 0.5);
        expect(goals.isKnown(goals.goals.single, week), isFalse);
        // Nothing there has to be read.
        final before = Period.week(DateTime(2030, 5, 14));
        expect(goals.isKnown(goals.goals.single, before), isTrue);
        gate.complete();
        await pumpEventQueue();
        expect(goals.climbsRead.value, isNull);
        expect(goals.isKnown(goals.goals.single, week), isTrue);
        expect(standing()['Goal'], greaterThan(300));
      });

      test('runs before the goal began do not matter', () async {
        final goals = controller.goals;
        await goals.save({
          ...goalOnMac(
            metric: 'elevation',
            period: 'days',
            days: 1,
            start: '2030-05-23',
          ),
        }, goal: goals.goals.single);
        expect(goals.isKnown(goals.goals.single, week), isTrue);
      });

      test('deleting the goal ends that', () async {
        final third = run.subtract(const Duration(hours: 20));
        health.allWorkouts.add(workout('c', third));
        now = now.add(const Duration(minutes: 1));
        await controller.health.refresh();
        await pumpEventQueue();
        final goals = controller.goals;
        await goals.delete(goals.goals.single);
        expect(goals.climbsRead.value, isNull);
        gate.complete();
        await pumpEventQueue();
        expect(goals.climbsRead.value, isNull);
        // The one that was being read is finished, the next one is not begun.
        expect(health.routeReads, 2);
      });

      test('an error ends that, and it is still not known', () async {
        health.routesError = const HealthLocked();
        gate.complete();
        await pumpEventQueue();
        final goals = controller.goals;
        expect(goals.climbsRead.value, isNull);
        expect(goals.isKnown(goals.goals.single, week), isFalse);
      });

      test('the app can be closed', () async {
        controller.dispose();
        gate.complete();
        await pumpEventQueue();
        expect(health.routeReads, 2);
      });

      test('the app can be closed before an error', () async {
        controller.dispose();
        health.routesError = const HealthLocked();
        gate.complete();
        await pumpEventQueue();
        expect(health.routeReads, 2);
      });
    });

    test('made, changed and deleted, they stay as they are', () async {
      await counting([]);
      final goals = controller.goals;
      await goals.save({...goalOnMac(name: 'Own')});
      await expectStored({'Own': 0});
      await controller.goals.save({
        ...goalOnMac(name: 'Other'),
      }, goal: controller.goals.goals.single);
      await expectStored({'Other': 0});
      expect(controller.goals.isShared, isFalse);
      await controller.goals.delete(controller.goals.goals.single);
      await expectStored({});
      expect(mac.requests, isEmpty);
    });
  });

  test('the iPhone counts until the Mac did, and once it is gone', () async {
    final run = DateTime(2030, 5, 21, 8);
    health.allWorkouts = [workout('a', run)];
    mac
      ..goals = []
      ..counted = [for (var i = 0; i < 2; i++) countedOnMac(run)];
    await sync();
    // Made while the Mac is away: it said that it counts nothing.
    mac.isReachable = false;
    await controller.goals.save({...goalOnMac()});
    expect(standing(), {'Goal': 1});
    mac.isReachable = true;
    await sync();
    expect(standing(), {'Goal': 2});
    // A new iPhone with this backup has no key for the Mac.
    mac.stored = null;
    start();
    await controller.open();
    await controller.health.refresh();
    expect(standing(), {'Goal': 1});
    expect(controller.goals.isShared, isFalse);
  });

  test('a change here goes to the Mac at once', () async {
    await sync();
    Future<void> synced() async {
      await pumpEventQueue();
      while (controller.isSyncing) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    final goals = controller.goals;
    expect(goals.isShared, isTrue);
    now = now.add(const Duration(minutes: 1));
    await goals.save({...goalOnMac(name: 'New')});
    await synced();
    expect([for (final goal in mac.goals) goal['name']], ['Goal', 'New']);
    now = now.add(const Duration(minutes: 1));
    await goals.save({...goalOnMac(name: 'Changed')}, goal: goals.goals.first);
    await synced();
    expect([for (final goal in mac.goals) goal['name']], ['Changed', 'New']);
    await goals.delete(goals.goals.first);
    await synced();
    expect([for (final goal in mac.goals) goal['name']], ['New']);
  });

  test('goals only an older Mac has are not there without it', () async {
    mac.knowsEntries = false;
    await sync();
    await expectStored({'Goal': 0});
    mac.stored = null;
    start();
    await controller.open();
    expect(standing(), isEmpty);
  });

  test('it is known whether the Mac was told of all changes', () async {
    await sync();
    expect(controller.hasSyncedGoals, isTrue);
    final id = mac.goalEntries.keys.single;
    now = now.add(const Duration(minutes: 1));
    mac.isReachable = false;
    await controller.goals.save({
      ...goalOnMac(name: 'Changed'),
    }, goal: controller.goals.goals.single);
    mac
      ..isReachable = true
      ..refusesEntry[id] = 500;
    await sync();
    expect(controller.goals.isTold, isFalse);
    mac.refusesEntry.clear();
    await sync();
    expect(controller.goals.isTold, isTrue);
    // Changed again while it is told.
    late Future<void> change;
    mac.onRequest = (request) {
      if (request != 'GET entries/goals') return;
      change = entries.change(EntryKind.goals, id, {...goalOnMac()});
    };
    await sync();
    await change;
    mac.onRequest = null;
    await controller.goals.load();
    expect(controller.goals.isTold, isFalse);
    expect(controller.hasSyncedGoals, isFalse);
    await sync();
    expect(controller.hasSyncedGoals, isTrue);
  });

  test('climbs are those of the Mac, and not read here', () async {
    final run = DateTime(2030, 1, 8, 8);
    health
      ..allWorkouts = [workout('a', run)]
      ..allRoutes = [route(run, const Duration(hours: 1), climb: 200)];
    mac
      ..goals = [goalOnMac(metric: 'elevation', target: 100, period: 'year')]
      ..counted = [countedOnMac(run, climbed: 123)];
    await sync();
    await pumpEventQueue();
    await controller.goals.load();
    now = now.add(const Duration(minutes: 1));
    await controller.health.refresh();
    await pumpEventQueue();
    expect(standing(), {'Goal': 123});
    expect(await store.summaries(), isEmpty);
  });

  test('steps count from the iPhone, also with a Mac', () async {
    health.stepsFrom = {DateTime(2030, 5, 23, 9): 7000};
    mac.goals = [
      goalOnMac(name: 'Runs'),
      goalOnMac(name: 'Steps', metric: 'steps', sport: 'All', target: 8000),
    ];
    await sync();
    expect(standing(), {'Runs': 0, 'Steps': 7000});
    // The day goes on.
    health.stepsFrom[DateTime(2030, 5, 23, 14)] = 500;
    await sync();
    expect(standing(), {'Runs': 0, 'Steps': 7500});
    // Without another goal the Mac counts nothing, and the steps go on.
    mac.goals = [mac.goals.last];
    await sync();
    expect(standing(), {'Steps': 7500});
  });

  group('in both directions:', () {
    const kind = EntryKind.goals;

    Map<String, dynamic> named(String name) => {...goalOnMac(name: name)};

    /// The names on both, which are the same.
    Future<List<Object?>> onBoth() async {
      final here = {
        for (final entry in await entries.all(kind))
          entry.id: (entry.changed, entry.value['name']),
      };
      expect(here, {
        for (final MapEntry(:key, :value) in mac.goalEntries.entries)
          key: (value.changed, value.value['name']),
      });
      return [for (final (_, name) in here.values) name];
    }

    /// Nothing is left to say, and nothing appears twice.
    Future<void> expectSettled(List<String> names) async {
      expect(await onBoth(), names);
      mac.requests.clear();
      expect((await sync()).hasGoals, isTrue);
      expect(mac.requests, [
        startsWith('GET since'),
        'GET captions',
        'GET entries/shoes',
        'GET entries/bikes',
        'GET gear',
        'GET entries/goals',
        'GET goals',
        'GET entries/plans',
        'GET entries/sessions',
        'GET segments',
      ]);
      expect(await onBoth(), names);
    }

    /// The ID of a goal both have.
    Future<String> shared() async {
      await sync();
      expect(await onBoth(), ['Goal']);
      return mac.goalEntries.keys.single;
    }

    test('one made on the iPhone arrives on the Mac', () async {
      mac.goals = [];
      final id = await entries.add(kind, named('Own'));
      expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect((await sync()).hasGoals, isTrue);
      expect(mac.goalEntries.keys, [id]);
      await expectSettled(['Own']);
      // The Mac counts for it at once.
      expect(standing(), {'Own': 0});
    });

    test('a change on one arrives on the other', () async {
      final id = await shared();
      now = now.add(const Duration(hours: 1));
      await entries.change(kind, id, named('Here'));
      await sync();
      await expectSettled(['Here']);
      mac.setGoal(named('There'), id: id);
      await sync();
      await expectSettled(['There']);
    });

    test('of two changes the later one wins', () async {
      for (final (hereFirst, name) in [(true, 'There'), (false, 'Here')]) {
        final id = await shared();
        void changeThere() => mac.setGoal(named('There'), id: id);
        now = now.add(const Duration(hours: 1));
        if (!hereFirst) changeThere();
        now = now.add(Duration(minutes: hereFirst ? 0 : 1));
        await entries.change(kind, id, named('Here'));
        now = now.add(Duration(minutes: hereFirst ? 1 : 0));
        if (hereFirst) changeThere();
        await sync();
        await expectSettled([name]);
        mac.setGoal(goalOnMac(), id: id);
      }
    });

    test('of two changes at the same time that of the Mac wins', () async {
      final id = await shared();
      now = now.add(const Duration(hours: 1));
      await entries.change(kind, id, named('Here'));
      mac.setGoal(named('There'), id: id);
      await sync();
      await expectSettled(['There']);
    });

    test('a change counts though the clock of the Mac is ahead', () async {
      mac.goals = [];
      final id = mac.setGoal(goalOnMac(), changed: mac.seconds + 5000);
      await sync();
      await entries.change(kind, id, named('Here'));
      await sync();
      await expectSettled(['Here']);
      // Saving it as it is says nothing.
      final changed = mac.goalEntries[id]!.changed;
      await entries.change(kind, id, named('Here'));
      await expectSettled(['Here']);
      expect(mac.goalEntries[id]!.changed, changed);
    });

    test('one deleted here is deleted there, though changed later', () async {
      final id = await shared();
      await entries.delete(kind, id);
      now = now.add(const Duration(hours: 1));
      mac.setGoal(named('There'), id: id);
      await sync();
      expect(mac.deletedGoals, {id});
      await expectSettled([]);
    });

    test('one deleted there is deleted here, though changed later', () async {
      final id = await shared();
      mac.deleteGoal(id);
      now = now.add(const Duration(hours: 1));
      await entries.change(kind, id, named('Here'));
      mac.requests.clear();
      await sync();
      expect(mac.requests, isNot(contains('PUT entries/goals/$id')));
      await expectSettled([]);
      // Nor does it come back by a change on a screen that still shows it.
      await entries.change(kind, id, named('Here'));
      await expectSettled([]);
    });

    test('one deleted on both stays deleted', () async {
      final id = await shared();
      mac.deleteGoal(id);
      await entries.delete(kind, id);
      await sync();
      await expectSettled([]);
    });

    test('the same one set on both is there once', () async {
      mac.goals = [];
      final own = await entries.add(kind, {
        ...goalOnMac(),
        'spec': {...goalOnMac()['spec']! as Map, 'maxDuration': null},
      });
      await entries.add(kind, named('Another'));
      final id = mac.setGoal(goalOnMac());
      await sync();
      expect(mac.goalEntries, hasLength(2));
      expect(mac.goalEntries, isNot(contains(own)));
      expect(mac.goalEntries, contains(id));
      await expectSettled(['Goal', 'Another']);
      // A second one set on purpose is another one.
      await entries.add(kind, named('Goal'));
      await sync();
      await expectSettled(['Goal', 'Another', 'Goal']);
    });

    test('a second one like a synced one is another one', () async {
      final id = await shared();
      await entries.change(kind, id, {...goalOnMac(), 'archived': true});
      mac.setGoal(goalOnMac());
      await sync();
      await expectSettled(['Goal', 'Goal']);
      // The change is still that of the first.
      expect(mac.goalEntries[id]!.value['archived'], isTrue);
    });

    test('one deleted and set again the same is there again', () async {
      final id = await shared();
      await entries.delete(kind, id);
      final again = await entries.add(kind, named('Goal'));
      await sync();
      expect(mac.goalEntries.keys, [again]);
      expect(mac.deletedGoals, {id});
      await expectSettled(['Goal']);
    });

    test('one entry stands for one only', () async {
      mac.goals = [goalOnMac(), goalOnMac()];
      await entries.add(kind, named('Goal'));
      await sync();
      await expectSettled(['Goal', 'Goal']);
    });

    test('the same one keeps the later state of both', () async {
      mac.goals = [];
      mac.setGoal(goalOnMac(), changed: 5);
      await entries.add(kind, {...goalOnMac(), 'archived': true});
      await sync();
      await expectSettled(['Goal']);
      expect(mac.goalEntries.values.single.value['archived'], isTrue);
      expect(standing(), isEmpty);
    });

    test('goals with other targets are not the same', () async {
      mac.goals = [];
      for (final other in [
        goalOnMac(target: 4),
        goalOnMac(sport: 'All'),
        goalOnMac(start: '2030-01-02'),
        goalOnMac(end: '2030-12-31'),
      ]) {
        await entries.add(kind, {...other});
      }
      mac.setGoal(goalOnMac());
      await sync();
      await expectSettled(List.filled(5, 'Goal'));
    });

    test('a Mac from a backup without the IDs gets nothing twice', () async {
      await shared();
      mac.goalEntries.clear();
      mac.setGoal(goalOnMac(), changed: 0);
      await sync();
      await expectSettled(['Goal']);
    });

    test('one of a kind the app does not know is kept and skipped', () async {
      final newer = goalOnMac(name: 'Newer', metric: 'steps');
      mac.goals = [newer, goalOnMac()];
      expect((await sync()).hasGoals, isTrue);
      await expectStored({'Goal': 0});
      final kept = (await entries.all(kind)).first;
      expect(kept.value, newer);
      await expectSettled(['Newer', 'Goal']);
      // Another Mac gets it as it is.
      await controller.disconnect();
      mac
        ..goalEntries.clear()
        ..pair();
      start();
      await sync();
      expect(mac.goalEntries[kept.id]!.value, newer);
    });

    test('they stay stored without the Mac, and so do deletions', () async {
      final id = await shared();
      await controller.disconnect();
      expect(await entries.all(kind), hasLength(1));
      await entries.delete(kind, id);
      mac.pair();
      start();
      await sync();
      expect(mac.deletedGoals, {id});
      await expectSettled([]);
    });

    test('an error with one does not keep back the others', () async {
      final id = await shared();
      now = now.add(const Duration(hours: 1));
      final gone = mac.setGoal(named('Gone'));
      await sync();
      await entries.change(kind, id, named('Changed'));
      await entries.delete(kind, gone);
      await entries.add(kind, named('New'));
      mac.refusesEntry.addAll({id: 500, gone: 500});
      expect((await sync()).hasGoals, isFalse);
      expect(
        [for (final goal in mac.goals) goal['name']],
        ['Goal', 'Gone', 'New'],
      );
      expect(standing().keys, ['Changed', 'New']);
      mac.refusesEntry.clear();
      expect((await sync()).hasGoals, isTrue);
      await expectSettled(['Changed', 'New']);
    });

    test('an error of the Mac is not an older app', () async {
      await shared();
      mac.onRequest = (request) {
        if (request == 'GET entries/goals') throw const MacRefusal(500);
      };
      expect((await sync()).hasGoals, isFalse);
      expect(await entries.isMatched(kind), isTrue);
      await expectStored({'Goal': 0});
    });

    test('a disconnection noticed while telling counts', () async {
      final id = await shared();
      await entries.delete(kind, id);
      mac.refusesEntry[id] = 401;
      expect(await controller.readAndSync(), isA<DisconnectedByMac>());
    });

    test('an older app on the Mac hands over its goals as before', () async {
      mac.knowsEntries = false;
      final own = await entries.add(kind, named('Own'));
      expect((await sync()).hasGoals, isTrue);
      await expectStored({'Goal': 0, 'Own': 0});
      expect(mac.goalEntries, hasLength(1));
      // After its update nothing is there twice, even if the numbers are missing.
      mac
        ..knowsEntries = true
        ..onRequest = (request) {
          if (request == 'GET goals') throw const MacUnreachable();
        };
      expect((await sync()).hasGoals, isFalse);
      await expectStored({'Own': 0, 'Goal': 0});
      mac.onRequest = null;
      expect(mac.goalEntries, contains(own));
      await sync();
      await expectStored({'Own': 0, 'Goal': 0});
      // Nor with an older app again, whose other goals are shown.
      mac.knowsEntries = false;
      mac.goals = [...mac.goals, goalOnMac(name: 'There')];
      await sync();
      await expectStored({'There': 0, 'Own': 0, 'Goal': 0});
      expect(controller.goals.goals, hasLength(3));
    });
  });

  test('every goal of the Mac is there, in its order', () async {
    mac.goals = [
      for (final period in GoalPeriod.values)
        goalOnMac(
          name: period.name,
          period: period.name,
          days: period == GoalPeriod.days ? 10 : null,
          repeats: period != GoalPeriod.open,
        ),
    ];
    await sync();
    expect(standing().keys, [
      for (final period in GoalPeriod.values) period.name,
    ]);
  });
}
