import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/period.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/mac/mac_link.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'provider_setup.dart';
import 'time_zone.dart';

/// The daily values the iPhone sends to the Mac, with both in memory.
void main() {
  late ProviderSetup app;
  late FakeMac mac;
  late DateTime today;

  /// The day [days] before today.
  DateTime before(int days) => daysAfter(today, -days);

  setUp(() {
    app = ProviderSetup()..mac.pair();
    mac = app.mac;
    today = dayOf(app.now);
    app.addRun('a', app.morning);
    for (var i = 0; i < 800; i++) {
      final day = before(i);
      app.health.stepsFrom[day.add(const Duration(hours: 9))] = 5000 + i;
      app.health.stepsFrom[day.add(const Duration(hours: 12))] = 300;
    }
  });

  MacController controller() => app.macController;

  Future<SyncDone> sync() async {
    app.now = app.now.add(const Duration(minutes: 1));
    final done = await controller().readAndSync();
    await pumpEventQueue();
    return done! as SyncDone;
  }

  /// Turns it on, which begins at once.
  Future<void> turnOn() async {
    await controller().open();
    await controller().setSendsDailyValues(true);
    do {
      await pumpEventQueue();
    } while (controller().isSyncing);
  }

  Iterable<String> asked() =>
      mac.requests.where((request) => request.endsWith('daily-values'));

  /// The days that were sent since the last call.
  Set<DateTime> sent() {
    final days = {for (final days in mac.sentDays) ...days};
    mac.sentDays.clear();
    return days;
  }

  /// How many days there are from [first] to today.
  int daysSince(DateTime first) =>
      [for (var day = first; !day.isAfter(today); day = daysAfter(day, 1)) day]
          .length;

  WholeDay onMac(DateTime day) => mac.dailyValues[day]!.$2;

  test('nothing is sent as long as it is not turned on', () async {
    final done = await sync();
    expect(done.hasDailyValues, isTrue);
    expect(controller().sendsDailyValues, isFalse);
    expect(asked(), isEmpty);
    // Nor is anything read for it.
    expect(app.health.hourRanges, isEmpty);
  });

  test('at first those of the last year are sent, as they are here', () async {
    final night = DateTime(today.year, today.month, today.day - 1, 23);
    app.health
      ..sleep = [
        entry(night, length: const Duration(hours: 3)),
        // Awake for a while.
        entry(
          night.add(const Duration(hours: 3, minutes: 30)),
          length: const Duration(hours: 4),
        ),
      ]
      ..allSamples[HealthKind.restingHeartRate] = [sample(app.morning, 48)]
      ..allSamples[HealthKind.hrv] = [
        sample(app.morning, 60),
        sample(app.morning.add(hour), 63),
      ]
      ..allSamples[HealthKind.weight] = [sample(before(2), 70.4)]
      ..allSamples[HealthKind.vo2max] = [sample(before(3), 51.3)];
    // Without any value.
    app.health.stepsFrom
      ..remove(before(40).add(const Duration(hours: 9)))
      ..remove(before(40).add(const Duration(hours: 12)));
    await sync();
    await turnOn();

    final first = DateTime(today.year - 1, today.month, today.day);
    expect(mac.dailyValues.keys.toSet(), {
      for (var day = first; !day.isAfter(today); day = daysAfter(day, 1)) day,
    });
    // The newest ones first.
    expect(mac.sentDays.first, contains(today));
    expect(mac.sentDays.last, contains(first));
    for (final MapEntry(key: day, value: (readAt, whole))
        in mac.dailyValues.entries) {
      expect(readAt, app.shown.history.readAt);
      final own = app.shown.history.valuesOf(day);
      expect(whole.values.steps, own.steps);
      expect(whole.hours.values.fold(0, (a, b) => a + b), own.steps ?? 0);
      expect(whole.values.isEmpty, day == before(40));
    }
    final (:values, :hours, training: _, :asleep) = onMac(today);
    expect(values.sleep, const Duration(hours: 7));
    expect(asleep, [
      (from: night, to: night.add(const Duration(hours: 7, minutes: 30))),
    ]);
    expect((values.restingHeartRate, values.hrvMs), (48, 61.5));
    expect(onMac(before(2)).values.weightKg, 70.4);
    expect(onMac(before(3)).values.vo2max, 51.3);
    expect(hours, {
      today.add(const Duration(hours: 9)): 5000,
      today.add(const Duration(hours: 12)): 300,
    });
    // As the last thing of the exchange.
    expect(
      mac.requests.lastIndexOf('GET segments'),
      lessThan(mac.requests.indexOf('PUT daily-values')),
    );
  });

  test('those since the oldest goal for steps began are sent, too', () async {
    Map<String, Object?> goal(String metric, String start) => goalOnMac(
      name: '$metric $start',
      sport: 'All',
      metric: metric,
      start: start,
    );
    // A Wednesday; the week counts from its Monday on. Older ones for something else don't matter.
    mac.goals = [
      goal('steps', '2030-02-01'),
      goal('distance', '2028-06-01'),
      {...goal('steps', '2029-02-14'), 'archived': true},
    ];
    await sync();
    await turnOn();
    DateTime first() =>
        mac.dailyValues.keys.reduce((a, b) => a.isBefore(b) ? a : b);
    expect(first(), DateTime(2029, 2, 12));
    expect(mac.dailyValues, hasLength(daysSince(DateTime(2029, 2, 12))));
    expect(mac.sentDays.first, contains(today));
    sent();

    // An older one that comes later brings the days it lacks.
    mac.goals = [...mac.goals, goal('steps', '2028-12-04')];
    await sync();
    expect(first(), DateTime(2028, 12, 4));
    expect(mac.dailyValues, hasLength(daysSince(DateTime(2028, 12, 4))));
    expect(sent(), isNot(contains(DateTime(2029, 2, 12))));
  });

  test('then the last seven days are, and those with a late value', () async {
    app.health
      ..allSamples[HealthKind.weight] = [sample(before(35), 72)]
      ..allSamples[HealthKind.vo2max] = [sample(before(362), 50)];
    await sync();
    await turnOn();
    sent();
    final lastSeven = {for (var i = 0; i < 7; i++) before(i)};
    await sync();
    expect(sent(), lastSeven);

    // Scales that were not connected for a while.
    app.health.allSamples[HealthKind.weight]!.add(sample(before(30), 71));
    await sync();
    expect(sent(), {...lastSeven, before(30)});
    expect(onMac(before(30)).values.weightKg, 71);
    expect(onMac(before(30)).values.steps, 5330);
    await sync();
    expect(sent(), lastSeven);

    // Of a day that is more than a year ago by then.
    app.health.allSamples[HealthKind.vo2max]!.add(sample(before(360), 51));
    // After a while without the Mac: also the rest of the day of the last exchange.
    app.health.stepsFrom[today.add(const Duration(hours: 18))] = 100;
    app.now = app.now.add(const Duration(days: 20));
    await sync();
    expect(sent(), {for (var i = -20; i <= 0; i++) before(i), before(360)});
    expect(onMac(before(360)).values.vo2max, 51);
    expect(onMac(today).values.steps, 5400);
  });

  test('a kind without access is none on the Mac, and follows', () async {
    await sync();
    await turnOn();
    expect(onMac(before(20)).values.restingHeartRate, isNull);
    expect(onMac(before(20)).values.steps, 5320);
    sent();
    app.health.allSamples[HealthKind.restingHeartRate] = [
      for (final days in [20, 1]) sample(before(days), 50),
    ];
    await sync();
    expect(sent(), contains(before(20)));
    expect(onMac(before(20)).values.restingHeartRate, 50);
  });

  test(
    'steps in training are sent, also those of an activity that comes late',
    () async {
      DateTime nineOn(int days) => before(days).add(const Duration(hours: 9));
      app.addRun('b', nineOn(20));
      await sync();
      await turnOn();
      expect(onMac(before(20)).training, {nineOn(20): 5020});
      // None is not the same as not known.
      expect(onMac(before(21)).training, isEmpty);
      sent();
      await sync();
      expect(sent(), isNot(contains(before(20))));

      // From a watch that was not connected for a while: the steps of the day stay the same.
      app.addRun('c', nineOn(25));
      app.health.allWorkouts.removeWhere((run) => run.id == 'b');
      await sync();
      expect(sent(), containsAll([before(20), before(25)]));
      expect(onMac(before(25)).training, {nineOn(25): 5025});
      expect(onMac(before(20)).training, isEmpty);
      expect(sent(), isEmpty);
    },
  );

  test('steps in training that cannot be told yet follow', () async {
    app.health.historyGate = Completer();
    final reading = app.shown.refresh();
    // The daily values are read by quarters, the activities by months.
    for (var i = 0; i < 2; i++) {
      await pumpEventQueue();
      final read = app.health.historyGate!;
      app.health.historyGate = Completer();
      read.complete();
    }
    await pumpEventQueue();
    await controller().open();
    await controller().setSendsDailyValues(true);
    // The exchange ends with the read.
    for (var i = 0; i < 20; i++) {
      await pumpEventQueue();
    }
    final early = mac.dailyValues.keys.reduce((a, b) => a.isBefore(b) ? a : b);
    // The activities of that day are not read yet, which is not the same as none.
    expect(onMac(early).values.steps, isNotNull);
    expect(onMac(early).training, isNull);
    expect(app.shown.trainingOn(early), isNull);
    app.health.historyGate!.complete();
    await reading;
    await sync();
    expect(onMac(early).training, isEmpty);
  });

  test('steps in training that could not be read follow', () async {
    await sync();
    await turnOn();
    // As without access to steps.
    final steps = app.health.stepsFrom;
    app.health.stepsFrom = {};
    final nine = before(20).add(const Duration(hours: 9));
    app.addRun('b', nine);
    await sync();
    expect(onMac(before(20)).values.steps, 5320);
    expect(onMac(before(20)).training, isNull);
    app.health.stepsFrom = steps;
    await sync();
    expect(onMac(before(20)).training, {nine: 5020});
  });

  test('days with a clock change have their hours', () async {
    await inTimeZone('Europe/Berlin', () async {
      // The clocks were changed on 31 March and 27 October 2030.
      app.now = DateTime(2030, 11, 2, 15);
      final spring = DateTime(2030, 3, 31);
      final autumn = DateTime(2030, 10, 27);
      app.health.stepsFrom = {
        for (final day in [spring, autumn, daysAfter(autumn, 1)])
          for (final hour in hourStarts(day)) hour: 10,
      };
      await sync();
      await turnOn();
      expect(onMac(spring).hours, hasLength(23));
      expect(onMac(spring).values.steps, 230);
      expect(onMac(autumn).hours, hasLength(25));
      expect(onMac(autumn).values.steps, 250);
      expect(onMac(autumn).hours.keys, hourStarts(autumn));
      expect(
        onMac(daysAfter(autumn, 1)).hours.keys,
        hourStarts(daysAfter(autumn, 1)),
      );
      expect(mac.dailyValues.keys.where((day) => day.hour != 0), isEmpty);
    });
  });

  test('turned off, nothing more is sent, also of a running one', () async {
    await sync();
    mac.onRequest = (request) async {
      if (request != 'PUT daily-values') return;
      mac.onRequest = null;
      await controller().setSendsDailyValues(false);
    };
    await turnOn();
    expect(mac.sentDays, hasLength(1));
    expect(controller().sendsDailyValues, isFalse);
    expect(controller().mayHaveDailyValues, isTrue);
    await sync();
    expect(mac.sentDays, hasLength(1));
    // It stays off, and so does what the Mac has.
    app.start();
    await sync();
    expect(mac.sentDays, hasLength(1));
    expect(mac.dailyValues, isNotEmpty);

    // Those that were missing follow.
    await turnOn();
    expect(mac.dailyValues, hasLength(366));
  });

  test('turned off while they are read, they are not sent', () async {
    await sync();
    app.health.hoursGate = Completer();
    await controller().setSendsDailyValues(true);
    await pumpEventQueue();
    expect(app.health.hourRanges, hasLength(1));
    await controller().setSendsDailyValues(false);
    app.health.hoursGate!.complete();
    await pumpEventQueue();
    expect(controller().isSyncing, isFalse);
    expect(asked(), isEmpty);
  });

  test('days that are not read yet are not sent as empty ones', () async {
    app.health.daysGate = Completer();
    final reading = app.shown.refresh();
    await pumpEventQueue();
    await controller().open();
    await controller().setSendsDailyValues(true);
    await pumpEventQueue();
    expect(sent(), {for (var i = 0; i < 14; i++) before(i)});
    app.health.daysGate!.complete();
    await reading;
    await sync();
    expect(mac.dailyValues, hasLength(366));
    expect(onMac(before(300)).values.steps, 5600);
  });

  test('turned on again, all are sent again', () async {
    await sync();
    await turnOn();
    await controller().setSendsDailyValues(false);
    // Deleted there meanwhile.
    mac.dailyValues.clear();
    await turnOn();
    expect(mac.dailyValues, hasLength(366));
  });

  test('those on the Mac are deleted when it is reached', () async {
    await sync();
    await turnOn();
    await controller().setSendsDailyValues(false);
    mac.isReachable = false;
    await controller().deleteDailyValues();
    await controller().sync();
    expect(mac.dailyValues, isNotEmpty);
    app.start();
    await controller().open();
    expect(controller().isToDeleteDailyValues, isTrue);

    mac.isReachable = true;
    await sync();
    expect(mac.dailyValues, isEmpty);
    expect(controller().isToDeleteDailyValues, isFalse);
    expect(controller().mayHaveDailyValues, isFalse);
    mac.requests.clear();
    await sync();
    expect(asked(), isEmpty);
  });

  test('they are deleted at once if it is within reach', () async {
    await sync();
    await turnOn();
    await controller().setSendsDailyValues(false);
    await controller().deleteDailyValues();
    await pumpEventQueue();
    expect(mac.dailyValues, isEmpty);
    expect(controller().isToDeleteDailyValues, isFalse);
    expect(controller().dailyValues.lastSentAt, isNull);
  });

  test('the Mac can disconnect the iPhone meanwhile', () async {
    await sync();
    mac.onRequest = (request) {
      if (request == 'PUT daily-values') mac.token = null;
    };
    await turnOn();
    expect(controller().outcome, isA<DisconnectedByMac>());
    expect(controller().isPaired, isFalse);
    expect(controller().sendsDailyValues, isFalse);
  });

  test('how many the Mac was sent is known, also after a restart', () async {
    await sync();
    expect(controller().dailyValues, (
      state: DailyValuesState.off,
      days: 0,
      lastSentAt: null,
    ));
    await turnOn();
    final at = app.now;
    // All of them, not only those of the last exchange.
    final done = await sync();
    expect(done.dailyValues, controller().dailyValues);
    expect(mac.results.last.$2.dailyValues, DailyValuesState.sent);
    expect(mac.results.last.$2.days, 366);
    app.start();
    await controller().open();
    expect(controller().dailyValues, (
      state: DailyValuesState.sent,
      days: 366,
      lastSentAt: at.add(const Duration(minutes: 1)),
    ));
  });

  test('the days are counted while they are sent', () async {
    await sync();
    final reached = Completer<void>();
    final gate = Completer<void>();
    var requests = 0;
    mac.onRequest = (request) async {
      if (request != 'PUT daily-values' || ++requests != 3) return;
      reached.complete();
      await gate.future;
    };
    final turning = turnOn();
    await reached.future;
    expect(controller().progress, (
      phase: SyncPhase.dailyValues,
      done: 62,
      total: 366,
    ));
    gate.complete();
    await turning;
    expect(controller().progress, isNull);
  });

  test(
    'a Mac that is too old for them is known, also after a restart',
    () async {
      mac.refusesDailyValues = 404;
      await sync();
      await turnOn();
      final done = await sync();
      expect(done.failed, isEmpty);
      expect((done.hasDailyValues, done.isComplete), (false, false));
      expect(mac.results.last.$2.outcome, SyncEnd.incomplete);
      expect(mac.results.last.$2.dailyValues, DailyValuesState.tooOld);
      expect(controller().mayHaveDailyValues, isFalse);
      app.start();
      await controller().open();
      expect(controller().dailyValues.state, DailyValuesState.tooOld);

      // Its app was updated.
      mac.refusesDailyValues = null;
      await sync();
      expect(controller().dailyValues.state, DailyValuesState.sent);
      expect(mac.dailyValues, hasLength(366));
    },
  );

  test('after an interruption those that are missing follow', () async {
    await sync();
    var requests = 0;
    int? fails = 1;
    mac.onRequest = (request) {
      if (request == 'PUT daily-values' && ++requests == fails) {
        throw const MacUnreachable();
      }
    };
    await turnOn();
    expect(mac.sentDays, isEmpty);
    // Only the answer can have been lost.
    expect(controller().mayHaveDailyValues, isTrue);
    fails = 4;
    await sync();
    expect((controller().outcome! as SyncDone).hasDailyValues, isFalse);
    expect(mac.sentDays, hasLength(2));
    expect(mac.sentDays.expand((days) => days), contains(before(61)));
    mac.onRequest = null;
    sent();
    expect((await sync()).hasDailyValues, isTrue);
    expect(sent(), isNot(contains(before(30))));
    expect(mac.dailyValues, hasLength(366));
  });

  test('an error of the Mac is one of them only', () async {
    mac.refusesDailyValues = 500;
    await sync();
    await turnOn();
    final done = await sync();
    expect(done.hasDailyValues, isFalse);
    expect(done.hasSegments, isTrue);
    expect(controller().dailyValues.state, DailyValuesState.failed);
    expect(mac.results.last.$2.dailyValues, DailyValuesState.failed);
  });

  test('that one was too old says nothing of another', () async {
    mac.refusesDailyValues = 404;
    await sync();
    await turnOn();
    await controller().disconnect();
    mac.pair();
    await controller().pair(mac.stored!);
    // Before it was asked.
    mac.isReachable = false;
    await controller().setSendsDailyValues(true);
    expect(controller().dailyValues.state, DailyValuesState.sent);
    expect(controller().dailyValues.days, 0);
  });

  test('another Mac gets none until the user wants that', () async {
    await sync();
    await turnOn();
    mac.isReachable = false;
    await controller().deleteDailyValues();
    await controller().disconnect();
    expect(controller().sendsDailyValues, isFalse);
    expect(controller().mayHaveDailyValues, isFalse);
    expect(controller().isToDeleteDailyValues, isFalse);
    expect(controller().dailyValues.lastSentAt, isNull);
    mac
      ..isReachable = true
      ..sentDays.clear();
    mac.pair();
    await controller().pair(mac.stored!);
    await sync();
    expect(mac.sentDays, isEmpty);
    expect(mac.requests, isNot(contains('DELETE daily-values')));
    await turnOn();
    expect(sent(), hasLength(366));
  });

  test('a consent that came with a backup is not one for a new Mac', () async {
    await sync();
    await turnOn();
    // The keychain does not move to another iPhone, the database does.
    mac
      ..stored = null
      ..sentDays.clear();
    app.start();
    await controller().open();
    mac.pair();
    await controller().pair(mac.stored!);
    expect(controller().sendsDailyValues, isFalse);
    do {
      await pumpEventQueue();
    } while (controller().isSyncing);
    expect(controller().outcome, isA<SyncDone>());
    expect(mac.sentDays, isEmpty);
  });
}
