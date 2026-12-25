import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/goals/goals.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/mac/mac_link.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_store.dart';

/// The goals as they come from the Mac and stay on the iPhone, with both in memory.
void main() {
  late DateTime now;
  late FakeHealth health;
  late FakeMac mac;
  late HealthStore store;
  late MacController controller;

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

  Future<void> expectNothingStored() async {
    await expectStored({});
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
    expect(mac.requests.last, 'GET goals');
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

  test('are gone once disconnected here', () async {
    await sync();
    expect(standing(), hasLength(1));
    await controller.disconnect();
    await expectNothingStored();
  });

  test('are gone once disconnected on the Mac', () async {
    await sync();
    mac.token = null;
    expect(await controller.readAndSync(), isA<DisconnectedByMac>());
    await expectNothingStored();
  });

  test('disconnecting while they are asked for stores none', () async {
    late Future<void> ending;
    mac.onRequest = (request) {
      if (request == 'GET goals') ending = controller.disconnect();
    };
    expect(await controller.readAndSync(), isNull);
    await ending;
    await expectNothingStored();
  });

  test('those of an old Mac do not show with another one', () async {
    await sync();
    // Restored on a new iPhone, whose keychain is empty.
    final other = FakeMac(now: () => now, seed: 9)
      ..pair()
      ..goals = [goalOnMac(name: 'Other')];
    final paired = other.stored!;
    mac = other..stored = null;
    start();
    await controller.open();
    expect(standing(), isEmpty);
    other.isReachable = false;
    await controller.pair(paired);
    expect(standing(), isEmpty);
    while (controller.isSyncing) {
      await Future<void>.delayed(Duration.zero);
    }
    await expectNothingStored();
    other.isReachable = true;
    await sync();
    await expectStored({'Other': 0});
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

  test('there are none if the app of the Mac is older', () async {
    await sync();
    mac.refusesGoals = 404;
    expect((await sync()).hasGoals, isTrue);
    await expectStored({});
  });

  test('a disconnection noticed only then counts', () async {
    await sync();
    mac.refusesGoals = 401;
    expect(await controller.readAndSync(), isA<DisconnectedByMac>());
    expect(controller.isPaired, isFalse);
    await expectNothingStored();
  });

  test('a match of the details alone does not ask for them', () async {
    await sync();
    mac.requests.clear();
    await controller.setMatches(true);
    expect(mac.requests, contains('GET details'));
    expect(mac.requests, isNot(contains('GET goals')));
    expect(standing(), {'Goal': 0});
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
