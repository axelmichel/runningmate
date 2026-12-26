import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/details_match.dart' show Choices;
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/profile/matching.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/profile_controller.dart';
import 'package:runningmate_companion/profile/profile_store.dart';
import 'package:runningmate_companion/profile/zones.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_store.dart';

/// The details on iPhone and Mac as the app matches them, with both in memory.
void main() {
  const own = [110, 128, 146, 164, 182];
  late DateTime now;
  late FakeHealth health;
  late FakeMac mac;
  late HealthStore store;
  late HealthController shown;
  late ProfileController profile;
  late MacController controller;

  /// Starts the app again; what is stored stays.
  void start() {
    shown = HealthController(health, store, now: () => now);
    profile = profileOf(shown, health, store);
    controller = MacController(
      health: shown,
      profile: profile,
      source: health,
      healthStore: store,
      access: mac.access,
      background: inTest,
    );
  }

  setUp(() {
    now = DateTime(2030, 5, 20, 15);
    health = FakeHealth();
    mac = FakeMac(now: () => now)..pair();
    store = memoryStore(now: () => now);
    start();
  });

  void later([Duration time = const Duration(minutes: 1)]) =>
      now = now.add(time);

  /// Later the app is opened, or the button tapped.
  Future<SyncOutcome?> sync() async {
    later();
    mac.requests.clear();
    return controller.readAndSync();
  }

  Future<void> expectMatched() async {
    expect((await sync())! as SyncDone, isDetails(DetailsMatch.done));
    expect(controller.details, DetailsMatch.done);
    expect(controller.comparison, isNull);
  }

  Future<void> turnOn() async {
    later();
    await controller.setMatches(true);
  }

  Object? here(Detail detail) => profile.profile[detail];
  Object? there(Matched matched) => mac.details[matched];

  /// Both have the same weight, and nothing is left to do.
  Future<void> expectBoth(double? weight) async {
    expect(here(Detail.weight), weight);
    expect(there(Matched.weight), weight);
    expect(mac.openLinks, 0);
    await sync();
    expect(mac.requests, isNot(contains('PUT details')));
    expect(here(Detail.weight), weight);
    expect(there(Matched.weight), weight);
  }

  /// Both have a weight of 70 kg since they were matched.
  Future<void> matched() async {
    await profile.enter(Detail.weight, 70.0);
    await turnOn();
    await expectBoth(70);
    later();
  }

  test('is off until it is turned on', () async {
    await profile.enter(Detail.weight, 70.0);
    mac.setDetail(Matched.sex, Sex.female);
    await sync();
    expect(mac.requests.where((request) => request.contains('details')), []);
    expect(here(Detail.sex), isNull);
    expect(there(Matched.weight), isNull);
  });

  test('the first time each side gets what only the other has', () async {
    await profile.enter(Detail.weight, 70.0);
    await profile.choose(ZoneMethod.karvonen);
    mac
      ..hadDetails({
        Matched.birthday: DateTime(1980, 6, 2),
        Matched.maximumHeartRate: 180,
      })
      ..setDetail(Matched.sex, Sex.female);
    await turnOn();
    expect(controller.details, DetailsMatch.done);
    expect(profile.profile.matching.at, now);
    final both = {
      Matched.birthday: DateTime(1980, 6, 2),
      Matched.sex: Sex.female,
      Matched.weight: 70.0,
      Matched.maximumHeartRate: 180,
      Matched.zones: const ZoneChoice(ZoneMethod.karvonen),
    };
    expect(mac.details, both);
    start();
    await expectMatched();
    expect(mac.requests, isNot(contains('PUT details')));
    expect({
      for (final matched in Matched.values)
        matched: ?profile.profile.said(matched).value,
    }, both);
  });

  test('an empty iPhone deletes nothing on the Mac, also not one that was '
      'emptied before', () async {
    await profile.enter(Detail.weight, 60.0);
    await profile.remove(Detail.weight);
    mac.hadDetails({Matched.weight: 70.0});
    await turnOn();
    await expectBoth(70);
  });

  test('a new installation gets the details from the Mac', () async {
    await matched();
    store = memoryStore(now: () => now);
    start();
    await turnOn();
    await expectBoth(70);
  });

  test('a Mac that lost its details gets them back', () async {
    await matched();
    mac = FakeMac(now: () => now)..pair();
    start();
    await sync();
    await expectBoth(70);
  });

  group('after the first time arrives', () {
    setUp(matched);

    test('a change of the iPhone', () async {
      await profile.enter(Detail.weight, 71.0);
      await expectMatched();
      await expectBoth(71);
    });

    test('a change of the Mac', () async {
      mac.setDetail(Matched.weight, 71.0);
      await expectMatched();
      await expectBoth(71);
    });

    test('a removal on the iPhone, also after it was started again', () async {
      await profile.remove(Detail.weight);
      start();
      await expectMatched();
      await expectBoth(null);
    });

    test('a removal on the Mac', () async {
      mac.setDetail(Matched.weight, null);
      await expectMatched();
      await expectBoth(null);
    });

    test('a value after a removal', () async {
      await profile.remove(Detail.weight);
      await expectMatched();
      later();
      await profile.enter(Detail.weight, 72.0);
      await expectMatched();
      await expectBoth(72);
    });

    test('the method and the own limits, in both directions', () async {
      await profile.choose(ZoneMethod.custom);
      final first = profile.profile.customBounds;
      await expectMatched();
      expect(there(Matched.zones), ZoneChoice(ZoneMethod.custom, first));
      later();
      mac.setDetail(Matched.zones, const ZoneChoice(ZoneMethod.custom, own));
      await expectMatched();
      expect(profile.profile.customBounds, own);
      later();
      await profile.moveBound(0, 1);
      await expectMatched();
      expect(
        there(Matched.zones),
        ZoneChoice(ZoneMethod.custom, [111, ...own.skip(1)]),
      );
    });

    test('of two changes of the limits the later one', () async {
      await profile.choose(ZoneMethod.custom);
      await expectMatched();
      later();
      mac.setDetail(Matched.zones, const ZoneChoice(ZoneMethod.custom, own));
      later();
      await profile.moveBound(0, 1);
      final moved = profile.profile.zoneChoice;
      await expectMatched();
      expect(there(Matched.zones), moved);
      expect(profile.profile.zoneChoice, moved);
    });

    test('of two changes the later one', () async {
      await profile.enter(Detail.weight, 71.0);
      later();
      mac.setDetail(Matched.weight, 72.0);
      await expectMatched();
      await expectBoth(72);
      mac.setDetail(Matched.weight, 73.0);
      later();
      await profile.enter(Detail.weight, 74.0);
      await expectMatched();
      await expectBoth(74);
    });
  });

  group('where both differ the first time', () {
    setUp(() async {
      await profile.enter(Detail.weight, 70.0);
      mac
        ..setDetail(Matched.weight, 74.0)
        ..setDetail(Matched.sex, Sex.female);
      await turnOn();
    });

    Choices choose(Side side) => {
      for (final MapEntry(key: matched, value: difference)
          in controller.comparison!.differences.entries)
        matched: (between: difference, side: side),
    };

    void expectNothingChanged() {
      expect((here(Detail.weight), here(Detail.sex)), (70.0, null));
      expect(there(Matched.weight), 74.0);
      expect(profile.profile.matching.at, isNull);
    }

    test('the screens hear of it', () async {
      await controller.setMatches(false);
      await profile.setMatches(true);
      Comparison? heard;
      controller.addListener(() => heard = controller.comparison);
      await controller.matchDetails();
      expect(heard, isNotNull);
    });

    test('nothing changes before the user chose', () async {
      expect(controller.details, DetailsMatch.differs);
      expectNothingChanged();
      expect((await sync())! as SyncDone, isDetails(DetailsMatch.differs));
      expect(mac.requests, isNot(contains('PUT details')));
      expectNothingChanged();
    });

    for (final (side, weight) in [(Side.iphone, 70.0), (Side.mac, 74.0)]) {
      test('that of the ${side.name} applies to both', () async {
        await controller.matchDetails(choose(side));
        expect(controller.details, DetailsMatch.done);
        expect(controller.comparison, isNull);
        expect(here(Detail.sex), Sex.female);
        await expectBoth(weight);
      });
    }

    test('a choice between other values than those there now does not '
        'count', () async {
      final choices = choose(Side.iphone);
      mac.setDetail(Matched.weight, 75.0);
      await controller.matchDetails(choices);
      expect(controller.details, DetailsMatch.differs);
      expect(there(Matched.weight), 75.0);
      expect(here(Detail.weight), 70.0);
      expect(controller.comparison!.differences[Matched.weight]!.mac, 75.0);
    });

    test('it is no longer a question once turned off', () async {
      await controller.setMatches(false);
      expect(controller.comparison, isNull);
      expect(controller.details, DetailsMatch.off);
      expectNothingChanged();
    });
  });

  group('a change during a match stays, and arrives the next time:', () {
    setUp(matched);

    test('on the iPhone, before the Mac answers', () async {
      mac.setDetail(Matched.weight, 71.0);
      mac.onRequest = (request) async {
        if (request == 'GET details') await profile.enter(Detail.weight, 73.0);
      };
      later();
      await expectMatched();
      mac.onRequest = null;
      await expectBoth(73);
    });

    test('on the iPhone, while its value is sent', () async {
      await profile.enter(Detail.weight, 71.0);
      mac.onRequest = (request) async {
        if (request == 'PUT details') await profile.enter(Detail.weight, 73.0);
      };
      await sync();
      mac.onRequest = null;
      expect(there(Matched.weight), 71.0);
      expect(here(Detail.weight), 73.0);
      await expectMatched();
      await expectBoth(73);
    });

    test('on the Mac, before the value of the iPhone arrives', () async {
      await profile.enter(Detail.weight, 71.0);
      mac.onRequest = (request) {
        if (request == 'PUT details') mac.setDetail(Matched.weight, 73.0);
      };
      await sync();
      mac.onRequest = null;
      expect(there(Matched.weight), 73.0);
      await expectMatched();
      await expectBoth(73);
    });
  });

  group('both keep what they have, and begin as the first time', () {
    setUp(matched);

    Future<void> expectBeginning(Future<void> Function() again) async {
      later();
      await profile.remove(Detail.weight);
      await profile.enter(Detail.maximumHeartRate, 180);
      mac.setDetail(Matched.sex, Sex.female);
      await sync();
      expect(there(Matched.weight), 70.0);
      expect(there(Matched.maximumHeartRate), isNull);
      expect(here(Detail.sex), isNull);
      await again();
      await sync();
      // Not removed there, as only the Mac has it.
      expect(here(Detail.sex), Sex.female);
      expect(there(Matched.maximumHeartRate), 180);
      await expectBoth(70);
    }

    test('turned off and on', () async {
      await controller.setMatches(false);
      expect(profile.profile.matching.isOn, isFalse);
      await expectBeginning(() => controller.setMatches(true));
    });

    test('disconnected and paired again', () async {
      await controller.disconnect();
      expect(profile.profile.matching.isOn, isFalse);
      await expectBeginning(() async {
        mac.pair();
        await controller.pair(mac.stored!);
      });
    });

    test('disconnected on the Mac and paired again', () async {
      mac.token = null;
      await sync();
      expect(controller.isPaired, isFalse);
      start();
      await profile.open();
      expect(profile.profile.matching.isOn, isFalse);
      await expectBeginning(() async {
        mac.pair();
        await controller.pair(mac.stored!);
      });
    });
  });

  test(
    'noticing while matching that the Mac disconnected forgets it',
    () async {
      mac.token = null;
      await turnOn();
      expect(controller.isPaired, isFalse);
      expect(controller.outcome, isA<DisconnectedByMac>());
      expect(profile.profile.matching.isOn, isFalse);
    },
  );

  for (final request in ['GET details', 'PUT details']) {
    test('disconnecting ends a running match, which stores nothing '
        '($request)', () async {
      await profile.enter(Detail.weight, 70.0);
      mac.hadDetails({Matched.sex: Sex.female});
      final gate = Completer<void>();
      final asked = Completer<void>();
      mac.onRequest = (now) {
        if (now != request) return null;
        if (!asked.isCompleted) asked.complete();
        return gate.future;
      };
      final running = controller.setMatches(true);
      await asked.future;
      final leaving = controller.disconnect();
      // Past the keychain, to where it waits for the match.
      await Future<void>.delayed(Duration.zero);
      gate.complete();
      await leaving;
      await running;
      expect(here(Detail.sex), isNull);
      expect(mac.details, {Matched.sex: Sex.female});
      expect(profile.profile.matching.isOn, isFalse);
      expect(controller.details, DetailsMatch.off);
      expect(mac.openLinks, 0);
    });
  }

  test('two matches at once go one after the other', () async {
    await profile.enter(Detail.weight, 70.0);
    await profile.setMatches(true);
    await shown.refresh();
    final gate = Completer<void>();
    mac.onRequest = (_) => gate.future;
    int asked() =>
        mac.requests.where((request) => request == 'GET details').length;
    final both = [controller.matchDetails(), controller.sync()];
    await pumpEventQueue();
    expect(asked(), 1);
    gate.complete();
    await Future.wait(both);
    expect(asked(), 2);
    await expectBoth(70);
  });

  for (final request in ['GET details', 'PUT details']) {
    test('turning it off during a match keeps it off ($request)', () async {
      await profile.enter(Detail.weight, 70.0);
      mac.setDetail(Matched.sex, Sex.female);
      mac.onRequest = (asked) async {
        if (asked == request) await controller.setMatches(false);
      };
      await turnOn();
      expect(mac.requests.last, request);
      expect(profile.profile.matching.isOn, isFalse);
      expect(profile.profile.matching.agreed, isNull);
      expect(here(Detail.sex), isNull);
      expect(controller.details, DetailsMatch.off);
    });
  }

  group('deleting all details', () {
    test('deletes them on the Mac, too, once they were matched', () async {
      await matched();
      await profile.choose(ZoneMethod.karvonen);
      await expectMatched();
      later();
      await profile.clear();
      expect(profile.profile.matching.isOn, isTrue);
      await expectMatched();
      expect(mac.details, isEmpty);
      expect(profile.profile.isEmpty, isTrue);
      await expectBoth(null);
    });

    test('gets those of the Mac if they never were', () async {
      await profile.enter(Detail.weight, 70.0);
      mac.setDetail(Matched.weight, 74.0);
      await turnOn();
      await profile.clear();
      await expectMatched();
      await expectBoth(74);
    });

    test('leaves the Mac alone while it is off', () async {
      await matched();
      await controller.setMatches(false);
      await profile.clear();
      await sync();
      expect(there(Matched.weight), 70.0);
      expect(here(Detail.weight), isNull);
    });
  });

  group('what Apple Health fills', () {
    setUp(() async {
      health.allSamples[HealthKind.weight] = [
        sample(DateTime(2030, 5, 18, 7), 72.1),
      ];
      health.user = (birthday: DateTime(1980, 6, 2), sex: null);
      await profile.setFillsFromHealth(true);
    });

    test('is sent, and goes on following it', () async {
      await turnOn();
      expect(there(Matched.weight), 72.1);
      expect(there(Matched.birthday), DateTime(1980, 6, 2));
      health.allSamples[HealthKind.weight]!.add(
        sample(DateTime(2030, 5, 20, 15), 71.5),
      );
      later(const Duration(hours: 1));
      await sync();
      await expectBoth(71.5);
      expect(profile.profile.filled(Detail.weight)?.value, 71.5);
    });

    test('comes back from the Mac when it no longer fills', () async {
      await turnOn();
      later();
      await profile.setFillsFromHealth(false);
      expect(here(Detail.weight), isNull);
      await expectMatched();
      await expectBoth(72.1);
    });

    test('comes back then also if it had been removed long before', () async {
      await turnOn();
      later();
      await profile.remove(Detail.weight);
      await expectMatched();
      await expectBoth(null);
      later();
      await profile.setFillsFromHealth(true);
      await expectMatched();
      await expectBoth(72.1);
      later();
      await profile.setFillsFromHealth(false);
      await expectMatched();
      await expectBoth(72.1);
    });

    test('comes back then also if it was removed and used again before the '
        'next match', () async {
      await turnOn();
      later();
      await profile.remove(Detail.weight);
      later();
      await profile.takeOffered(Detail.weight);
      later();
      await profile.setFillsFromHealth(false);
      await expectMatched();
      await expectBoth(72.1);
    });

    test('counts from when it was chosen, not only from its day', () async {
      await profile.enter(Detail.weight, 70.0);
      await turnOn();
      later();
      mac.setDetail(Matched.weight, 74.0);
      later();
      await profile.takeOffered(Detail.weight);
      await expectMatched();
      await expectBoth(72.1);
      expect(profile.profile.filled(Detail.weight)?.value, 72.1);
    });

    test('gives way to a later value of the Mac', () async {
      await turnOn();
      later();
      mac.setDetail(Matched.weight, 74.0);
      await expectMatched();
      await expectBoth(74);
      expect(profile.profile.entered[Detail.weight], 74.0);
    });

    test('still offers only the resting heart rate of the last days', () async {
      health.allSamples[HealthKind.restingHeartRate] = [
        sample(DateTime(2030, 5, 19, 7), 51),
      ];
      await turnOn();
      await sync();
      expect(profile.profile.offered(Detail.restingHeartRate)?.value, 51);
      // Not one that would be kept with what was matched.
      now = DateTime(2030, 6, 10);
      expect(profile.profile.offered(Detail.restingHeartRate), isNull);
    });

    test('is from the day it was measured, not from today', () async {
      await matched();
      mac.setDetail(Matched.weight, 75.0, at: DateTime(2030, 5, 19));
      // Entered again as the value of Apple Health.
      health.allSamples[HealthKind.weight] = [
        sample(DateTime(2030, 5, 18, 7), 72.1),
      ];
      expect(
        profile.profile
            .copyWith(entered: const {}, changed: const {})
            .said(Matched.weight),
        (
          value: 72.1,
          changed: DateTime(2030, 5, 18).millisecondsSinceEpoch ~/ 1000,
        ),
      );
    });
  });

  group('a Mac that', () {
    setUp(() async {
      await profile.enter(Detail.weight, 70.0);
      health.allWorkouts = [workout('a', DateTime(2030, 5, 20, 8))];
    });

    test('is older still gets the activities', () async {
      mac.knowsDetails = false;
      await turnOn();
      expect(controller.details, DetailsMatch.failed);
      expect((await sync())! as SyncDone, isDetails(DetailsMatch.failed));
      expect(mac.requests, contains('PUT healthkit/a'));
      expect(profile.profile.matching.at, isNull);
      mac.knowsDetails = true;
      await expectMatched();
      await expectBoth(70);
    });

    test('refuses them still gets the activities', () async {
      mac.refusesDetails = 422;
      await turnOn();
      expect((await sync())! as SyncDone, isDetails(DetailsMatch.failed));
      expect(mac.requests, contains('PUT healthkit/a'));
      expect(there(Matched.weight), isNull);
      expect(profile.profile.matching.at, isNull);
    });

    test('is not there gets them the next time', () async {
      mac.isReachable = false;
      later();
      expect(await controller.setMatches(true), isA<MacNotReached>());
      expect(profile.profile.matching.isOn, isTrue);
      mac.isReachable = true;
      await expectMatched();
      await expectBoth(70);
    });
  });

  test('without knowing Apple Health nothing is matched', () async {
    await profile.enter(Detail.weight, 70.0);
    health.accessError = const HealthLocked();
    later();
    expect(await controller.setMatches(true), isNull);
    expect(mac.requests, isEmpty);
    health.accessError = Exception('made up');
    expect(await controller.setMatches(true), isA<HealthNotRead>());
    expect(mac.requests, isEmpty);
    health.accessError = null;
    await expectMatched();
    await expectBoth(70);
  });

  test('keeps everything about it when the app is started again', () async {
    await matched();
    await profile.choose(ZoneMethod.custom);
    await profile.remove(Detail.weight);
    final before = profile.profile;
    final read = await ProfileStore(store).read(now);
    expect(read.changed, before.changed);
    expect(read.changed.keys, {Matched.weight, Matched.zones});
    expect(read.removed, {Matched.weight});
    expect(read.matching.isOn, isTrue);
    expect(read.matching.at, before.matching.at);
    expect(read.matching.agreed, before.matching.agreed);
    expect(read.matching.agreed![Matched.weight], 70.0);
  });
}

Matcher isDetails(DetailsMatch details) =>
    isA<SyncDone>().having((done) => done.details, 'details', details);
