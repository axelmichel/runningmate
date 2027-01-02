import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:runningmate_companion/health/health_kit_source.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/sport_names.dart';

import 'time_zone.dart';

/// Runs the real plugin against a native side that answers like HealthKit's.
void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('flutter_health');
  final start = DateTime(2030, 5, 20, 8);
  final end = DateTime(2030, 5, 20, 9);

  final source = HealthKitSource();
  late List<MethodCall> calls;
  late Object? Function(MethodCall call) answer;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer(call);
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Map<String, Object?> point([Map<String, Object?> more = const {}]) => {
    'uuid': 'id-1',
    'date_from': start.millisecondsSinceEpoch,
    'date_to': end.millisecondsSinceEpoch,
    'source_id': 'com.example.watch',
    'source_name': 'Watch',
    'recording_method': 2,
    ...more,
  };

  /// Answers reads of [type] with [points], those of other types with nothing.
  void answerWith(String type, List<Object?> points) {
    answer = (call) => {
      'data': (call.arguments as Map)['dataTypeKey'] == type
          ? points
          : <Object?>[],
      'nextPageToken': null,
    };
  }

  List<Object?> readTypes() => [
    for (final call in calls)
      if (call.method == 'getDataPage') (call.arguments as Map)['dataTypeKey'],
  ];

  group('access', () {
    test('asks to read exactly the needed kinds and to write none', () async {
      answer = (_) => true;
      await source.requestAccess();
      final arguments = calls.single.arguments as Map;
      expect(calls.single.method, 'requestAuthorization');
      expect((arguments['types'] as List).toSet(), {
        'WORKOUT',
        'WORKOUT_ROUTE',
        'HEART_RATE',
        'RESTING_HEART_RATE',
        'HEART_RATE_VARIABILITY_SDNN',
        // All one kind, sleep, in HealthKit.
        'SLEEP_ASLEEP',
        'SLEEP_LIGHT',
        'SLEEP_DEEP',
        'SLEEP_REM',
        'SLEEP_AWAKE',
        'SLEEP_IN_BED',
        'WEIGHT',
        'VO2_MAX',
        'STEPS',
      });
      // 0 is read only.
      expect(arguments['permissions'], everyElement(0));
      expect(
        arguments['permissions'],
        hasLength((arguments['types'] as List).length),
      );
    });

    test('asks for birthday and sex only by themselves', () async {
      answer = (_) => true;
      await source.requestAccessToCharacteristics();
      final arguments = calls.single.arguments as Map;
      expect(calls.single.method, 'requestAuthorization');
      expect(arguments['types'], ['BIRTH_DATE', 'GENDER']);
      expect(arguments['permissions'], [0, 0]);
    });

    test('reports a request that HealthKit could not complete', () {
      answer = (_) => false;
      expect(source.requestAccess(), throwsA(isA<HealthRequestFailed>()));
    });

    test('passes on why HealthKit could not complete the request', () async {
      // The plugin asks HealthKit for the request status only on iOS.
      final source = HealthKitSource(_OnIos());
      answer = (call) => call.method == 'requestAuthorization'
          ? false
          : throw PlatformException(
              code: 'PERMISSION_ERROR',
              message: 'Missing com.apple.developer.healthkit entitlement.',
            );
      await expectLater(
        source.requestAccess(),
        throwsA(
          isA<HealthRequestFailed>().having(
            (failure) => failure.reason,
            'reason',
            'Missing com.apple.developer.healthkit entitlement.',
          ),
        ),
      );
    });

    test('reports missing access in every kind of read', () async {
      answer = (_) => throw PlatformException(code: 'PERMISSION_DENIED');
      final denied = throwsA(isA<HealthAccessDenied>());
      await expectLater(source.workouts(start, end), denied);
      await expectLater(source.steps(start, end), denied);
    });

    test('reports a locked iPhone, also when asking for access', () async {
      answer = (_) => throw PlatformException(code: 'DEVICE_LOCKED');
      final locked = throwsA(isA<HealthLocked>());
      await expectLater(source.workouts(start, end), locked);
      await expectLater(source.routes(start, end), locked);
      await expectLater(source.samples(HealthKind.hrv, start, end), locked);
      await expectLater(source.asleep(start, end), locked);
      await expectLater(source.steps(start, end), locked);
      await expectLater(source.stepsPerHour(start, end), locked);
      answer = (call) => call.method == 'requestAuthorization'
          ? false
          : throw PlatformException(code: 'DEVICE_LOCKED');
      await expectLater(HealthKitSource(_OnIos()).requestAccess(), locked);
    });

    test('passes other errors on', () async {
      answer = (_) => throw PlatformException(code: 'UNAVAILABLE');
      final passedOn = throwsA(
        isNot(anyOf(isA<HealthAccessDenied>(), isA<HealthLocked>())),
      );
      await expectLater(source.workouts(start, end), passedOn);
    });
  });

  group('birthday and sex', () {
    /// The plugin answers with one point each, whose value is null without one.
    void answerWithUser(Object? birthday, Object? sex) => answer = (call) => {
      'data': [
        {
          for (final MapEntry(:key, :value) in point().entries)
            if (key != 'uuid') key: value,
          'value': (call.arguments as Map)['dataTypeKey'] == 'BIRTH_DATE'
              ? birthday
              : sex,
        },
      ],
      'nextPageToken': null,
    };

    test('are read', () async {
      final day = DateTime(1984, 2, 29);
      answerWithUser(day.millisecondsSinceEpoch / 1000, 1);
      expect(await source.characteristics(), (birthday: day, sex: Sex.female));
      expect(readTypes(), ['BIRTH_DATE', 'GENDER']);
      answerWithUser(DateTime(1950, 7).millisecondsSinceEpoch / 1000, 2);
      expect(await source.characteristics(), (
        birthday: DateTime(1950, 7),
        sex: Sex.male,
      ));
    });

    test('can be missing', () async {
      answerWithUser(null, null);
      expect(await source.characteristics(), (birthday: null, sex: null));
      // Not set, and neither female nor male.
      answerWithUser(null, 0);
      expect((await source.characteristics()).sex, isNull);
      answerWithUser(null, 3);
      expect((await source.characteristics()).sex, Sex.other);
    });
  });

  test('reads a workout', () async {
    answerWith('WORKOUT', [
      point({
        'workoutActivityType': 'RUNNING_TREADMILL',
        'totalDistance': 10000.4,
        'totalDistanceUnit': 'METER',
        'totalEnergyBurned': 600.0,
        'totalEnergyBurnedUnit': 'KILOCALORIE',
        'duration': 3000.5,
      }),
    ]);
    final workout = (await source.workouts(start, end)).single;
    expect(workout.id, 'id-1');
    expect(workout.sport, 'running_treadmill');
    expect((workout.start, workout.end), (start, end));
    expect(workout.duration, const Duration(milliseconds: 3000500));
    expect(
      (workout.sourceId, workout.sourceName),
      ('com.example.watch', 'Watch'),
    );
    expect((workout.distanceMeters, workout.energyKcal), (10000, 600));
  });

  test('reads all workouts of a range', () async {
    answerWith('WORKOUT', [
      point({'workoutActivityType': 'RUNNING'}),
      point({'uuid': 'id-2', 'workoutActivityType': 'YOGA'}),
    ]);
    final workouts = await source.workouts(start, end);
    expect(workouts.map((workout) => (workout.id, workout.sport)), [
      ('id-1', 'running'),
      ('id-2', 'yoga'),
    ]);
    final arguments = calls.single.arguments as Map;
    expect(arguments['startTime'], start.millisecondsSinceEpoch);
    expect(arguments['endTime'], end.millisecondsSinceEpoch);
    expect(arguments['limit'], isNull);
    expect(readTypes(), ['WORKOUT']);
  });

  test('a workout without distance, energy and duration', () async {
    answerWith('WORKOUT', [
      point({'workoutActivityType': 'YOGA', 'totalDistance': 0.0}),
    ]);
    final workout = (await source.workouts(start, end)).single;
    expect((workout.distanceMeters, workout.energyKcal), (null, null));
    expect(workout.duration, const Duration(hours: 1));
  });

  test('tells indoor rides and walks from those outdoors', () async {
    for (final (type, indoor, sport) in [
      ('BIKING', true, 'biking_stationary'),
      ('BIKING', false, 'biking'),
      ('BIKING', null, 'biking'),
      ('WALKING', true, 'walking_treadmill'),
      ('WALKING', null, 'walking'),
      ('YOGA', true, 'yoga'),
    ]) {
      answerWith('WORKOUT', [
        point({'workoutActivityType': type, 'indoorWorkout': indoor}),
      ]);
      expect((await source.workouts(start, end)).single.sport, sport);
      expect(sportNames, contains(sport));
    }
  });

  test('reads routes with their points', () async {
    answerWith('WORKOUT_ROUTE', [
      point({
        'route': [
          {
            'latitude': 1.5,
            'longitude': 2.5,
            'altitude': 3.5,
            'timestamp': start.millisecondsSinceEpoch,
          },
          {
            'latitude': 1.6,
            'longitude': 2.6,
            'timestamp': end.millisecondsSinceEpoch,
          },
        ],
      }),
    ]);
    final route = (await source.routes(start, end)).single;
    expect(
      (route.start, route.end, route.sourceId),
      (start, end, 'com.example.watch'),
    );
    expect(
      [
        for (final point in route.points)
          (point.time, point.latitude, point.longitude, point.altitude),
      ],
      [(start, 1.5, 2.5, 3.5), (end, 1.6, 2.6, null)],
    );
  });

  test('reads each kind of value from its HealthKit type', () async {
    for (final (kind, type) in [
      (HealthKind.heartRate, 'HEART_RATE'),
      (HealthKind.restingHeartRate, 'RESTING_HEART_RATE'),
      (HealthKind.hrv, 'HEART_RATE_VARIABILITY_SDNN'),
      (HealthKind.weight, 'WEIGHT'),
      (HealthKind.vo2max, 'VO2_MAX'),
    ]) {
      answerWith(type, [
        point({'value': 50.5}),
      ]);
      final sample = (await source.samples(kind, start, end)).single;
      expect(
        (sample.value, sample.start, sample.sourceName),
        (50.5, start, 'Watch'),
        reason: type,
      );
    }
  });

  test('time asleep leaves out lying awake and in bed', () async {
    answerWith('SLEEP_DEEP', [point()]);
    final periods = await source.asleep(start, end);
    expect(readTypes(), [
      'SLEEP_ASLEEP',
      'SLEEP_LIGHT',
      'SLEEP_DEEP',
      'SLEEP_REM',
    ]);
    expect((periods.single.start, periods.single.end), (start, end));
  });

  group('steps', () {
    /// An interval as HealthKit counts it.
    Map<String, Object?> interval(DateTime from, double value) => {
      'date_from': from.millisecondsSinceEpoch,
      'date_to': from.add(const Duration(hours: 1)).millisecondsSinceEpoch,
      'source_id': '',
      'source_name': '',
      'value': value,
    };

    test(
      'of a range are counted as Apple Health does, as one interval',
      () async {
        answer = (_) => [
          interval(start, 4320.6),
          // HealthKit adds the one that begins where the range ends.
          interval(end, 99),
        ];
        expect(await source.steps(start, end), 4321);
        // Not getTotalStepsInInterval, which leaves out what began before midnight.
        expect(calls.single.method, 'getIntervalData');
        final arguments = calls.single.arguments as Map;
        expect(arguments['dataTypeKey'], 'STEPS');
        expect(arguments['startTime'], start.millisecondsSinceEpoch);
        expect(arguments['endTime'], end.millisecondsSinceEpoch);
        expect(arguments['interval'], 3600);
      },
    );

    test('of a day with a clock change cover all of it', () async {
      await inTimeZone('Europe/Berlin', () async {
        for (final (day, hours) in [
          (DateTime(2030, 3, 31), 23),
          (DateTime(2030, 10, 27), 25),
        ]) {
          calls.clear();
          answer = (_) => [interval(day, 1)];
          await source.steps(day, DateTime(day.year, day.month, day.day + 1));
          expect((calls.single.arguments as Map)['interval'], hours * 3600);
        }
      });
    });

    test('of a range that ends within a second reach its end', () async {
      answer = (_) => [];
      final late = end.add(const Duration(milliseconds: 1));
      expect(await source.steps(start, late), 0);
      expect((calls.single.arguments as Map)['interval'], 3601);
    });

    test('of nothing are none', () async {
      expect(await source.steps(start, start), 0);
      expect(await source.stepsPerHour(start, start), isEmpty);
      expect(calls, isEmpty);
    });

    test('per hour have a place for each, also without steps', () async {
      final last = start.add(const Duration(hours: 3, minutes: 20));
      answer = (_) => [
        interval(start.add(const Duration(hours: 1)), 50),
        interval(start.add(const Duration(hours: 3)), 7),
        interval(start.add(const Duration(hours: 4)), 99),
      ];
      expect(await source.stepsPerHour(start, last), [0, 50, 0, 7]);
      expect((calls.single.arguments as Map)['interval'], 3600);
    });
  });
}

/// The plugin as it behaves on an iPhone.
class _OnIos extends Health {
  @override
  HealthPlatformType get platformType => HealthPlatformType.appleHealth;
}
