import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/mac/mac_link.dart';
import 'package:runningmate_companion/mac/mac_sync.dart';
import 'package:runningmate_companion/texts.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_store.dart';

void main() {
  final morning = DateTime(2030, 5, 20, 8);
  final now = DateTime(2030, 5, 20, 15);
  late FakeHealth health;
  late FakeMac mac;
  late HealthController shown;
  late MacController controller;

  void start() {
    health = FakeHealth()
      ..allWorkouts = [workout('a', morning, distanceMeters: 5000)]
      ..allRoutes = [route(morning, const Duration(hours: 1))];
    mac = FakeMac(now: () => now);
    shown = HealthController(health, testStore, now: () => now);
    controller = MacController(
      health: shown,
      profile: profileOf(shown, health, testStore),
      source: health,
      healthStore: testStore,
      access: mac.access,
      background: inTest,
    );
  }

  setUp(start);

  test('without a paired Mac only Apple Health is read', () async {
    expect(await controller.readAndSync(), isNull);
    expect(shown.activities!.activities, hasLength(1));
    expect((controller.isPaired, controller.outcome), (false, null));
    expect(mac.searches, 0);
  });

  test('sends what Apple Health got just now', () async {
    mac.pair();
    final outcome = await controller.readAndSync();
    expect((outcome! as SyncDone).exchanged.sent, 1);
    expect(mac.openLinks, 0);
    expect(mac.searching, 0);
    expect(controller.syncedAt, now);
    expect(controller.isSyncing, isFalse);
  });

  testWidgets('gives up on a Mac that is not there, also if others are', (
    tester,
  ) async {
    // In the zone of this test, whose clock is a fake one.
    start();
    mac
      ..pair()
      ..found = [
        (id: 'other', hosts: const ['192.0.2.9'], port: 1),
      ];
    SyncOutcome? outcome;
    unawaited(controller.readAndSync().then((value) => outcome = value));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect((controller.isSyncing, outcome), (true, null));
    await tester.pump(const Duration(seconds: 2));
    expect(outcome, isA<MacNotReached>());
    expect(controller.isSyncing, isFalse);
    expect(controller.isPaired, isTrue);
    expect(mac.requests, isEmpty);
    expect(mac.searching, 0);
    // What is on the iPhone is there anyway.
    expect(shown.activities!.activities, hasLength(1));
  });

  test('talks to no Mac with another certificate', () async {
    mac.pair();
    final known = mac.id;
    mac
      ..certificate = [...mac.certificate.take(31), 0]
      ..activities.clear();
    expect(mac.id, known);
    expect(await controller.readAndSync(), isA<MacNotReached>());
    expect(mac.activities, isEmpty);
  });

  test('a search that fails means that the Mac was not reached', () async {
    mac
      ..pair()
      ..found = []
      ..searchError = const MacUnreachable('not allowed');
    expect(await controller.readAndSync(), isA<MacNotReached>());
  });

  test('forgets a Mac on which it was disconnected', () async {
    mac.pair();
    await controller.readAndSync();
    mac.token = null;
    expect(await controller.readAndSync(), isA<DisconnectedByMac>());
    expect(controller.isPaired, isFalse);
    expect(controller.outcome, isA<DisconnectedByMac>());
    expect(controller.syncedAt, isNull);
    expect(mac.stored, isNull);
    final activity = shown.activities!.activities.single;
    expect((activity.id, activity.mac), ('a', null));
  });

  test(
    'goes on if the keychain keeps a Mac on which it was disconnected',
    () async {
      mac.pair();
      await controller.readAndSync();
      mac
        ..token = null
        ..onRequest = (_) => mac.keychainError = Exception('locked');
      expect(await controller.readAndSync(), isA<DisconnectedByMac>());
      expect(controller.isPaired, isFalse);
      // Pairing again exchanges as ever.
      mac
        ..keychainError = null
        ..onRequest = null
        ..pair();
      await controller.pair(mac.stored!);
      expect(await controller.sync(), isA<SyncDone>());
    },
  );

  test('says nothing of the old Mac once another is paired', () async {
    mac.pair();
    await controller.readAndSync();
    mac.token = null;
    expect(await controller.readAndSync(), isA<DisconnectedByMac>());
    mac.pair();
    await controller.pair(mac.stored!);
    expect(controller.outcome, isNull);
    expect(await controller.sync(), isA<SyncDone>());
  });

  test('says that the Mac had an error', () async {
    mac
      ..pair()
      ..refuses.addAll({'a': 200})
      ..onRequest = (request) {
        if (request.startsWith('GET')) throw const MacRefusal(500);
      };
    expect(await controller.readAndSync(), isA<SyncFailed>());
    expect(controller.isPaired, isTrue);
  });

  test('exchanges nothing without knowing what Apple Health has', () async {
    mac.pair();
    health.accessError = Exception('no');
    expect(await controller.readAndSync(), isA<HealthNotRead>());
    expect(mac.requests, isEmpty);
  });

  test('waits with everything while the iPhone is locked', () async {
    mac.pair();
    health.accessError = const HealthLocked();
    expect(await controller.readAndSync(), isNull);
    expect(controller.outcome, isNull);
    expect(mac.requests, isEmpty);
    // It can also be locked while the details are read.
    health
      ..accessError = null
      ..routesError = const HealthLocked();
    expect(await controller.readAndSync(), isNull);
    expect(mac.activities, isEmpty);
    health.routesError = null;
    expect(await controller.readAndSync(), isA<SyncDone>());
    expect(mac.activities, hasLength(1));
  });

  test('asks a locked keychain again', () async {
    mac
      ..pair()
      ..keychainError = Exception('locked');
    await controller.open();
    expect(controller.isPaired, isFalse);
    mac.keychainError = null;
    await controller.open();
    expect(controller.isPaired, isTrue);
  });

  test('pairs: keeps the Mac and exchanges everything', () async {
    mac.pair();
    final paired = mac.stored!;
    mac.stored = null;
    await controller.open();
    await controller.pair(paired);
    expect(mac.stored, paired);
    expect(controller.isPaired, isTrue);
    while (controller.isSyncing) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(mac.activities, hasLength(1));
  });

  test('is not paired with a Mac it cannot keep', () async {
    mac.pair();
    final paired = mac.stored!;
    mac
      ..stored = null
      ..keychainError = Exception('full');
    await expectLater(controller.pair(paired), throwsException);
    expect(controller.isPaired, isFalse);
  });

  group('disconnecting', () {
    test('forgets the Mac but no activity', () async {
      mac
        ..pair()
        ..add(const Origin('garmin', '7'), DateTime(2030, 5, 19, 8));
      await controller.readAndSync();
      await controller.disconnect();
      expect((controller.isPaired, mac.stored), (false, null));
      expect((controller.outcome, controller.syncedAt), (null, null));
      expect(
        {for (final a in await testStore.activities()) (a.id, a.mac)},
        {('a', null), ('garmin/7', null)},
      );
      expect(await controller.readAndSync(), isNull);
    });

    test('ends a running exchange, which stores nothing more', () async {
      mac.pair();
      final reached = Completer<void>();
      final gate = Completer<void>();
      mac.onRequest = (request) async {
        if (!request.startsWith('PUT')) return;
        reached.complete();
        await gate.future;
      };
      final running = controller.readAndSync();
      await reached.future;
      final ending = controller.disconnect();
      gate.complete();
      await ending;
      expect(await running, isNull);
      expect(controller.outcome, isNull);
      expect(mac.activities, isEmpty);
      expect((await testStore.activities()).single.mac, isNull);
      expect(mac.stored, isNull);
    });

    test('during the search ends it, too', () async {
      mac
        ..pair()
        ..found = [];
      final running = controller.readAndSync();
      while (mac.searching == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      await controller.disconnect();
      mac.announce(mac.address);
      expect(await running, isNull);
      expect(mac.requests, isEmpty);
    });

    test('leaves nothing of an activity that was just received', () async {
      mac
        ..pair()
        ..add(const Origin('garmin', '7'), DateTime(2030, 5, 19, 8));
      final reached = Completer<void>();
      final gate = Completer<void>();
      controller = MacController(
        health: shown,
        profile: profileOf(shown, health, testStore),
        source: health,
        healthStore: testStore,
        access: mac.access,
        background: <T>(work) async {
          if (mac.requests.last.startsWith('GET garmin')) {
            reached.complete();
            await gate.future;
          }
          return await work();
        },
      );
      final running = controller.readAndSync();
      await reached.future;
      final ending = controller.disconnect();
      await pumpEventQueue();
      gate.complete();
      await ending;
      await running;
      expect(
        [for (final activity in await testStore.activities()) activity.mac],
        [null, null],
      );
    });

    test('says if the keychain does not let it', () async {
      mac.pair();
      await controller.open();
      mac.keychainError = Exception('locked');
      await expectLater(controller.disconnect(), throwsException);
      expect(controller.isPaired, isTrue);
    });
  });

  test('a second exchange waits for the first', () async {
    mac.pair();
    final results = await Future.wait([
      controller.readAndSync(),
      controller.readAndSync(),
    ]);
    expect(
      [for (final result in results) (result! as SyncDone).exchanged.sent],
      [1, 0],
    );
    // The second finds what the first did.
    expect(
      mac.requests.where((request) => request.startsWith('PUT')),
      hasLength(1),
    );
  });

  group('a file of the Mac with a number that is none', () {
    for (final (name, tag) in [
      ('altitude', 'AltitudeMeters'),
      ('latitude', 'LatitudeDegrees'),
      ('heart rate', 'Value'),
    ]) {
      for (final value in ['NaN', '1e999']) {
        test(
          '($name $value) is taken without it, and all else follows',
          () async {
            final start = DateTime(2030, 5, 19, 8);
            final tcx = trackOf(start, const Duration(hours: 1));
            final broken = tcx.replaceFirst(
              RegExp('<$tag>[^<]+</$tag>'),
              '<$tag>$value</$tag>',
            );
            expect(broken, isNot(tcx));
            mac
              ..pair()
              ..add(const Origin('file', 'old'), start, tcx: broken);
            await controller.setSendsDailyValues(true);
            final done = (await controller.readAndSync())! as SyncDone;
            expect(done.exchanged.failed, 0);
            expect(done.failed, isEmpty);
            expect(mac.requests, contains('PUT daily-values'));
            final route = await testStore.activities();
            expect({for (final a in route) a.id}, {'a', 'file/old'});
          },
        );
      }
    }
  });

  test('an unexpected error with one activity is one with that', () async {
    mac
      ..pair()
      // Changed before the first exchange: only one that is not complete asks for it again.
      ..add(
        const Origin('file', '1'),
        DateTime(2030, 5, 18, 8),
        changed: mac.seconds - 60,
      )
      ..add(const Origin('file', '2'), DateTime(2030, 5, 19, 8))
      ..onRequest = (request) {
        if (request == 'GET file/1') throw StateError('not expected');
      };
    Future<Exchanged> sync() async =>
        ((await controller.readAndSync())! as SyncDone).exchanged;
    expect(await sync(), (sent: 1, received: 1, deleted: 0, failed: 1));
    expect(mac.requests, contains('GET segments'));
    mac.onRequest = null;
    expect(await sync(), (sent: 0, received: 1, deleted: 0, failed: 0));
  });

  test('a Mac that is gone during an activity ends the exchange', () async {
    mac
      ..pair()
      ..onRequest = (request) {
        if (request == 'PUT healthkit/a') mac.isReachable = false;
      };
    expect(await controller.readAndSync(), isA<MacNotReached>());
    expect(mac.requests.last, 'PUT healthkit/a');
  });

  group('a failed step keeps none of the later ones from running:', () {
    const lastOf = {
      SyncStep.gear: 'GET gear',
      SyncStep.goals: 'GET goals',
      SyncStep.training: 'GET entries/plans',
      SyncStep.segments: 'GET segments',
      SyncStep.dailyValues: 'PUT daily-values',
    };
    const says = {
      SyncStep.gear: 'your shoes and bikes were not updated',
      SyncStep.goals: 'your goals were not updated',
      SyncStep.training: 'your training plans were not updated',
      SyncStep.segments: 'your segments were not updated',
      SyncStep.dailyValues: 'your daily values were not updated',
    };

    Future<SyncDone> sync() async =>
        (await controller.readAndSync())! as SyncDone;

    void isNamed(SyncDone done, SyncStep step) {
      expect(done.failed, {step});
      expect(done.isComplete, isFalse);
      expect(controller.syncedAt, now);
      expect(
        Texts(const Locale('en')).syncOutcome(done).toLowerCase(),
        contains(says[step]),
      );
    }

    setUp(() async {
      mac.pair();
      await controller.open();
      await controller.setSendsDailyValues(true);
      // That begins an exchange of its own.
      do {
        await pumpEventQueue();
      } while (controller.isSyncing);
      mac.requests.clear();
    });

    for (final step in SyncStep.values) {
      for (final error in [
        const MacRefusal(500),
        const MacUnreachable('interrupted'),
        StateError('not expected'),
      ]) {
        test('${step.name}, $error', () async {
          // So that there are some to send.
          health.stepsFrom[morning] = 4000;
          mac.onRequest = (request) {
            if (request == lastOf[step]) throw error;
          };
          isNamed(await sync(), step);
          expect(mac.requests, containsAllInOrder(lastOf.values));
          mac.onRequest = null;
          expect((await sync()).failed, isEmpty);
        });
      }
    }

    test('also if only what was stored cannot be shown', () async {
      health.stepsFrom[morning] = 4000;
      mac.segments.add(SegmentOnMac(1, 'Hill', []));
      final database = await testStore.database;
      await database.execute('''
        CREATE TRIGGER broken AFTER INSERT ON segments
        BEGIN UPDATE segments SET value = 'no json'; END''');
      isNamed(await sync(), SyncStep.segments);
      expect(mac.requests.last, 'PUT daily-values');
    });

    test('disconnected on the Mac meanwhile, it ends', () async {
      mac.onRequest = (request) {
        if (request == 'GET goals') mac.token = null;
      };
      expect(await controller.readAndSync(), isA<DisconnectedByMac>());
      expect(mac.requests.last, 'GET goals');
    });

    test('locked meanwhile, the iPhone tries again later', () async {
      mac.onRequest = (request) {
        if (request == 'GET goals') throw const HealthLocked();
      };
      expect(await controller.readAndSync(), isNull);
      expect(mac.requests.last, 'GET goals');
    });
  });

  test('an unexpected error is an outcome, and the next one works', () async {
    mac
      ..pair()
      ..onRequest = (_) => throw StateError('not expected');
    expect(await controller.readAndSync(), isA<SyncFailed>());
    expect(controller.outcome, isA<SyncFailed>());
    mac.onRequest = null;
    expect(await controller.readAndSync(), isA<SyncDone>());
  });
}
