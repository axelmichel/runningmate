import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/mac/mac_link.dart';
import 'package:runningmate_companion/mac/mac_sync.dart';
import 'package:runningmate_companion/mac/sync_report.dart';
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

  group('a sync asked for on the Mac', () {
    const pause = Duration(seconds: 3);

    testWidgets('begins as long as the app is shown', (tester) async {
      start();
      mac.pair();
      await controller.open();
      controller.heedWishes();
      await tester.pump();
      await tester.pump();
      // By this the Mac knows that the iPhone is there.
      expect(mac.questions, 1);
      expect(mac.requests, isEmpty);
      mac.wantsSync = true;
      await tester.pump(pause);
      await tester.pump();
      expect(controller.outcome, isA<SyncDone>());
      expect(mac.activities, hasLength(1));

      controller.ignoreWishes();
      final questions = mac.questions;
      mac.wantsSync = true;
      await tester.pump(pause * 3);
      expect(mac.questions, questions);
      expect((mac.searching, mac.openLinks), (0, 0));
    });

    testWidgets('begins, too, if the Mac comes later or again', (tester) async {
      start();
      mac
        ..pair()
        ..found = []
        ..wantsSync = true;
      await controller.open();
      controller.heedWishes();
      await tester.pump(const Duration(minutes: 1));
      expect(mac.questions, 0);
      mac
        ..found = [mac.address]
        ..announce(mac.address);
      await tester.pump();
      await tester.pump();
      expect(mac.activities, hasLength(1));

      mac.isReachable = false;
      await tester.pump(pause);
      final questions = mac.questions;
      mac
        ..isReachable = true
        ..wantsSync = true;
      await tester.pump(const Duration(seconds: 15));
      expect(mac.questions, greaterThan(questions));
      expect(mac.wantsSync, isFalse);
      controller.ignoreWishes();
    });

    testWidgets('is not asked for again if its app is too old', (tester) async {
      start();
      mac
        ..pair()
        ..knowsWishes = false;
      await controller.open();
      controller.heedWishes();
      await tester.pump();
      expect((mac.searching, mac.openLinks), (0, 0));
      expect(controller.isPaired, isTrue);
    });
  });

  test('tells a Mac that does not answer from one that is not there', () async {
    mac
      ..pair()
      ..isReachable = false;
    final silent = (await controller.readAndSync())! as MacNotReached;
    expect(silent.wasFound, isTrue);
    mac
      ..found = []
      ..searchError = const MacUnreachable('not allowed');
    final missing = (await controller.readAndSync())! as MacNotReached;
    expect(missing.wasFound, isFalse);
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
      SyncStep.captions: 'GET captions',
      SyncStep.gear: 'GET gear',
      SyncStep.goals: 'GET goals',
      SyncStep.training: 'GET entries/plans',
      SyncStep.segments: 'GET segments',
      SyncStep.dailyValues: 'PUT daily-values',
    };
    const says = {
      SyncStep.captions:
          'titles, descriptions and corrected effect scores were not updated',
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

  group('the progress', () {
    /// Holds the first [request] until the returned gate is opened.
    Future<Completer<void>> hold(String request) async {
      final reached = Completer<void>();
      final gate = Completer<void>();
      mac.onRequest = (asked) async {
        if (asked != request || reached.isCompleted) return;
        reached.complete();
        await gate.future;
      };
      unawaited(controller.readAndSync());
      await reached.future;
      return gate;
    }

    Future<void> untilDone() async {
      while (controller.isSyncing) {
        await pumpEventQueue();
      }
    }

    test('counts every activity and deletion of both sides', () async {
      mac
        ..pair()
        ..add(const Origin('file', '1'), DateTime(2030, 5, 18, 8))
        ..add(const Origin('file', '2'), DateTime(2030, 5, 19, 8))
        ..add(const Origin('file', 'gone'), DateTime(2030, 5, 17, 8))
        ..remove('file/gone');
      final gate = await hold('GET file/2');
      // Deleted there, sent from here and received so far.
      expect(controller.progress, (
        phase: SyncPhase.activities,
        done: 3,
        total: 4,
      ));
      var told = 0;
      controller.addListener(() => told++);
      gate.complete();
      await untilDone();
      expect(told, isPositive);
      expect(controller.progress, isNull);
    });

    for (final (request, progress) in [
      ('GET details', (phase: SyncPhase.details, done: 0, total: 0)),
      ('GET since 0', (phase: SyncPhase.activities, done: 0, total: 0)),
      ('GET entries/bikes', (phase: SyncPhase.gear, done: 1, total: 1)),
      ('GET goals', (phase: SyncPhase.goals, done: 2, total: 2)),
      ('GET entries/plans', (phase: SyncPhase.training, done: 0, total: 0)),
      ('GET segments', (phase: SyncPhase.segments, done: 0, total: 0)),
    ]) {
      test('names the phase at $request', () async {
        await EntryStore(testStore)
            .add(EntryKind.shoes, {'name': 'x', 'weight': null, 'inUse': true});
        await ownGoals(testStore, [
          goalOnMac(name: 'One'),
          goalOnMac(name: 'Two'),
        ]);
        mac.pair();
        if (progress.phase == SyncPhase.details) {
          await controller.profile.setMatches(true);
        }
        final gate = await hold(request);
        expect(controller.progress, progress);
        gate.complete();
        await untilDone();
      });
    }

    test('goes to the Mac with the result at the end', () async {
      mac
        ..pair()
        ..add(const Origin('file', '1'), DateTime(2030, 5, 18, 8));
      await controller.readAndSync();
      final (id, result) = mac.results.single;
      expect(mac.progress, isNotEmpty);
      expect({for (final (id, _) in mac.progress) id}, {id});
      expect(result, (
        finishedAt: now,
        outcome: SyncEnd.complete,
        counts: (sent: 1, received: 1, deleted: 0, failed: 0),
        dailyValues: DailyValuesState.off,
        days: 0,
      ));
      await controller.readAndSync();
      expect(mac.results.last.$1, isNot(id));
    });

    test('of a match alone is none, also while an exchange runs', () async {
      mac.pair();
      await controller.setMatches(true);
      expect(mac.progress, isEmpty);
      expect(mac.results, isEmpty);
      final gate = await hold('GET segments');
      await controller.matchDetails();
      expect(controller.progress?.phase, SyncPhase.segments);
      gate.complete();
      await untilDone();
    });

    test('names no daily values as long as they are turned off', () async {
      mac.pair();
      final last = <SyncPhase?>[];
      mac.onReport = () => last.add(controller.progress?.phase);
      await controller.readAndSync();
      expect(last.last, SyncPhase.segments);
      await controller.setSendsDailyValues(true);
      await untilDone();
      await pumpEventQueue();
      await untilDone();
      expect(last.last, SyncPhase.dailyValues);
    });

    test('is told before the end, never after it', () async {
      mac.pair();
      final gate = Completer<void>();
      final order = <String>[];
      mac.onReport = () async {
        order.add('begun');
        if (order.length == 1) await gate.future;
        order.add('done');
      };
      final link = mac.connect(mac.address);
      final report = SyncReport(link, id: 'a', startedAt: now, onChanged: () {})
        ..at(SyncPhase.details);
      final ending = report.finish((
        finishedAt: now,
        outcome: SyncEnd.complete,
        counts: nothingExchanged,
        dailyValues: DailyValuesState.off,
        days: 0,
      ));
      await pumpEventQueue();
      gate.complete();
      await ending;
      expect(order, ['begun', 'done', 'begun', 'done']);
    });

    test('tells that something is left', () async {
      mac
        ..pair()
        ..refuses['a'] = 500;
      await controller.readAndSync();
      expect(mac.results.single.$2.outcome, SyncEnd.incomplete);
      expect(mac.results.single.$2.counts.failed, 1);
    });

    test('tells that the details are not matched', () async {
      mac
        ..pair()
        ..knowsDetails = false;
      await controller.profile.setMatches(true);
      await controller.readAndSync();
      expect(mac.results.single.$2.outcome, SyncEnd.incomplete);
    });

    for (final error in [
      const MacRefusal(500),
      const HealthLocked(),
      StateError('not expected'),
    ]) {
      test('tells that it was interrupted: $error', () async {
        mac
          ..pair()
          ..onRequest = (request) {
            if (request.startsWith('GET since')) throw error;
          };
        await controller.readAndSync();
        expect(mac.results.single.$2.outcome, SyncEnd.interrupted);
        expect(controller.progress, isNull);
      });
    }

    test('is not told to a Mac that is gone or not paired any more', () async {
      for (final error in [const MacUnreachable(), const MacRefusal(401)]) {
        start();
        mac
          ..pair()
          ..onRequest = (request) {
            if (request.startsWith('GET since')) throw error;
          };
        await controller.readAndSync();
        expect(mac.results, isEmpty);
      }
    });

    for (final (status, asked) in [(404, 1), (500, 2)]) {
      test('a Mac that refuses it ($status) is synced as ever', () async {
        var reports = 0;
        mac
          ..pair()
          ..refusesReports = status
          ..onReport = () => reports++;
        final done = (await controller.readAndSync())! as SyncDone;
        expect((done.exchanged.sent, done.isComplete), (1, true));
        // One that does not know it is not asked again.
        expect(reports, asked);
      });
    }

    testWidgets('comes at most ten times a second, and ends with the last', (
      tester,
    ) async {
      mac.pair();
      final link = mac.connect(mac.address);
      var shown = 0;
      final report = SyncReport(
        link,
        id: 'a',
        startedAt: now,
        onChanged: () => shown++,
      );
      for (var i = 0; i <= 100; i++) {
        report.at(SyncPhase.activities, i, 100);
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(shown, inInclusiveRange(10, 11));
      await tester.pump(const Duration(milliseconds: 100));
      expect(shown, inInclusiveRange(11, 12));
      expect(mac.progress, hasLength(shown));
      expect(mac.progress.last.$2.done, 100);
      // Nothing is left to wait for, and the next one is shown at once.
      await tester.pump(const Duration(milliseconds: 200));
      final before = shown;
      report.at(SyncPhase.gear);
      expect(shown, before + 1);
      report.close();
    });

    testWidgets('a Mac that does not answer it holds up the end only shortly', (
      tester,
    ) async {
      start();
      mac
        ..pair()
        ..onReport = () => Completer<void>().future;
      SyncOutcome? outcome;
      unawaited(controller.readAndSync().then((value) => outcome = value));
      await tester.pump(const Duration(seconds: 4));
      expect(mac.activities, hasLength(1));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(outcome, isA<SyncDone>());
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
