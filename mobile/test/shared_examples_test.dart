import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/daily.dart';
import 'package:runningmate_companion/health/fitness.dart';
import 'package:runningmate_companion/health/heart_range.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/period.dart';
import 'package:runningmate_companion/health/recording.dart';
import 'package:runningmate_companion/health/splits.dart';
import 'package:runningmate_companion/health/training_effect.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/training.dart';
import 'package:runningmate_companion/profile/zones.dart';
import 'package:runningmate_companion/screens/day_values.dart';
import 'package:runningmate_companion/screens/month_values.dart';

import 'fake_health.dart';
import 'time_zone.dart';

const _fixtures = '../app/src-tauri/tests/fixtures';

/// Where the desktop app has them: its tests check that `analysis/daily.rs` gives the same.
const _folder = '$_fixtures/daily_values';

/// Writes what is expected instead of checking it, after a rule was changed on purpose:
/// `flutter test --dart-define=write_examples=true test/shared_examples_test.dart`.
const _writes = bool.fromEnvironment('write_examples');

typedef _Json = Map<String, dynamic>;

DateTime _time(Object? seconds) =>
    DateTime.fromMillisecondsSinceEpoch((seconds! as int) * 1000);
int _seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;
String _key(DateTime day) => '$day'.substring(0, 10);

/// An example as the iPhone has it: what it sends to the Mac, and what it shows of it.
class _Example {
  _Example(this.json) {
    for (final day in (json['days'] as List).cast<_Json>()) {
      final date = DateTime.parse(day['day'] as String);
      final sleep = day['sleep'] as _Json?;
      double? value(String name) => (day[name] as num?)?.toDouble();
      days[date] = DailyValues(
        day: date,
        steps: day['steps'] as int?,
        sleep: sleep == null
            ? null
            : Duration(milliseconds: sleep['milliseconds'] as int),
        restingHeartRate: value('restingHeartRate'),
        hrvMs: value('hrv'),
        weightKg: value('weight'),
        vo2max: value('vo2max'),
      );
      if (_perHour(date, day['hours']) case final steps?) hours[date] = steps;
      if (_perHour(date, day['training']) case final steps?) {
        training[date] = steps;
      }
      asleep[date] = [
        for (final [from, to] in (sleep?['periods'] as List?) ?? const [])
          (from: _time(from), to: _time(to)),
      ];
    }
  }

  final _Json json;
  final days = <DateTime, DailyValues>{};
  final hours = <DateTime, List<int>>{};
  final training = <DateTime, List<int>>{};
  final asleep = <DateTime, List<TimeRange>>{};

  late final readAt = _time(json['readAt']);
  late final history = DailyHistory(days, readAt: readAt);
  late final activities = [
    for (final (index, activity)
        in (json['activities'] as List).cast<_Json>().indexed)
      workout(
        '$index',
        _time(activity['start']),
        length: _time(activity['end']).difference(_time(activity['start'])),
        sport: _sports[activity['view']]!,
        distanceMeters: activity['metres'] as int,
      ),
  ];

  static const _sports = {
    'Running': 'running',
    'Walking': 'hiking',
    'Cycling': 'biking',
    'All': 'yoga',
  };

  static List<int>? _perHour(DateTime day, Object? sent) {
    if (sent == null) return null;
    final steps = {
      for (final [start, steps] in sent as List) _time(start): steps as int,
    };
    return [for (final hour in hourStarts(day)) steps[hour] ?? 0];
  }

  static _Json? _range(ValueRange? range) =>
      range == null ? null : {'low': range.low, 'high': range.high};
  static _Json? _measured(Measured? measured) => measured == null
      ? null
      : {'day': _key(measured.day), 'value': measured.value};

  _Json day(DateTime day) {
    final course = CourseOfDay(
      day: day,
      hours: hours[day],
      training: training[day],
      usualHours: usualHoursOf({
        for (final MapEntry(key: other, :value) in hours.entries)
          if (other.isBefore(day) &&
              !other.isBefore(daysAfter(day, -usualDays)))
            other: value,
      }),
    );
    final until = history.isOver(day) ? null : readAt;
    final usual = course.usualHours;
    final parts = [
      for (final (index, activity) in activities.indexed)
        if (partOn(day, activity) case final part?)
          {
            'view': ((json['activities'] as List)[index] as _Json)['view'],
            'from': _seconds(part.from),
            'to': _seconds(part.to),
          },
    ]..sort((a, b) => (a['from']! as int).compareTo(b['from']! as int));
    return {
      'day': _key(day),
      'start': _seconds(day),
      'end': _seconds(daysAfter(day, 1)),
      'until': until == null ? null : _seconds(until),
      'steps': history.stepsOn(day),
      'training': _trainingOn(day),
      'usualSteps': usual == null ? null : usualUntil(usual, until),
      'hours': [
        for (final (index, hour) in hourStarts(day).indexed)
          {'everyday': course.everyday?[index], 'usual': usual?[hour.hour]},
      ],
      'sleep': history.on(HealthKind.sleep, day),
      'asleep': [
        for (final (:from, :to) in asleep[day] ?? const <TimeRange>[])
          [_seconds(from), _seconds(to)],
      ],
      'activities': parts,
      'measures': [
        for (final kind in measuredKinds)
          if (history.latest(kind, day) case final latest?)
            {
              'kind': kind.name,
              'latest': _measured(latest),
              'usual': switch (history.usual(kind, day)) {
                final usual? => _compared(usual, latest.value),
                null => null,
              },
            },
      ],
    };
  }

  int? _trainingOn(DateTime day) =>
      switch ((history.stepsOn(day), training[day])) {
        (final total?, final training?) => DaySteps(
          total,
          training.fold(0, (sum, steps) => sum + steps),
        ).training,
        _ => null,
      };

  static _Json _compared(ValueRange usual, double value) {
    final (:low, :high, value: place) = placesOnBar(usual, value);
    return {
      'range': _range(usual),
      'position': positionIn(usual, value).name,
      'places': {'low': low, 'high': high, 'value': place},
    };
  }

  _Json week(DateTime day) {
    final week = Period.week(day);
    final steps = [for (final day in week.days) ?history.stepsOn(day)];
    return {
      'days': [
        for (final day in week.days)
          {
            'day': _key(day),
            'steps': history.stepsOn(day),
            'training': _trainingOn(day),
          },
      ],
      'usualSteps': history.usualSteps(week.start),
      'averageSteps': history.average(HealthKind.steps, week),
      'totalSteps': steps.isEmpty ? null : steps.reduce((a, b) => a + b),
      'measures': [
        for (final kind in measuredKinds)
          if (history.average(kind, week) case final average?)
            {
              'kind': kind.name,
              'average': average,
              'change': history.change(
                kind,
                week,
                Period.week(daysAfter(week.start, -1)),
              ),
              'values': [for (final day in week.days) history.on(kind, day)],
              'usual': _range(history.usual(kind, week.start)),
            },
      ],
    };
  }

  _Json month(HealthKind kind, DateTime day) {
    final month = Period.month(day);
    final before = MonthValues.before(month);
    final values = history.allIn(kind, month);
    final lowest = lowestOf(values);
    final highest = highestOf(values);
    return {
      'days': [
        for (final (:day, :value) in values)
          {
            'day': _key(day),
            'value': value,
            'fill': fillOf(kind, value, lowest!.value, highest!.value),
          },
      ],
      'highest': _measured(highest),
      'lowest': _measured(
        lowestOf(history.measured(kind, month.start, month.end)),
      ),
      'average': history.average(kind, month),
      // As in the view of the month: only against one that was read as a whole.
      'change': before.days.every(days.containsKey)
          ? history.change(kind, month, before)
          : null,
    };
  }

  _Json trend(HealthKind kind, TrendSpan span) {
    final trend = Trend(history, kind, span, readAt);
    final values = trend.measured;
    final single = {for (final (:day, :value) in values) day: value};
    return {
      'first': _key(trend.days.first),
      'averagedDays': Trend.averagedDays(kind),
      'line': trend.line,
      'values': [for (final day in trend.days) single[day]],
      'usual': _range(trend.usual),
      'change': trend.change,
      'average': averageOf(values),
      'lowest': lowestOf(values)?.value,
      'highest': highestOf(values)?.value,
      'weeks': [
        for (final (:from, :to, :kilometers) in kilometersPerWeek(
          trend.days,
          activities,
        ))
          {'from': from, 'to': to, 'kilometers': kilometers},
      ],
    };
  }

  _Json all() {
    final views = json['views'] as _Json;
    Iterable<(String, String)> pairs(String name) => [
      for (final [kind, of] in views[name] as List)
        (kind as String, of as String),
    ];
    return {
      for (final key in (views['days'] as List).cast<String>())
        'day $key': day(DateTime.parse(key)),
      for (final key in (views['weeks'] as List).cast<String>())
        'week $key': week(DateTime.parse(key)),
      for (final (kind, key) in pairs('months'))
        'month $kind $key': month(
          HealthKind.values.byName(kind),
          DateTime.parse(key),
        ),
      for (final (kind, span) in pairs('trends'))
        'trend $kind $span': trend(
          HealthKind.values.byName(kind),
          TrendSpan.values.byName(span),
        ),
    };
  }
}

/// Equal except for the last digits of a number.
void _expectSame(Object? actual, Object? expected, String at) {
  switch ((actual, expected)) {
    case (final num actual, final num expected):
      expect(actual, closeTo(expected, 1e-9), reason: at);
    case (
      final Map<String, dynamic> actual,
      final Map<String, dynamic> expected,
    ):
      expect(actual.keys, unorderedEquals(expected.keys), reason: at);
      for (final key in expected.keys) {
        _expectSame(actual[key], expected[key], '$at > $key');
      }
    case (final List<dynamic> actual, final List<dynamic> expected):
      expect(actual, hasLength(expected.length), reason: at);
      for (final (index, value) in expected.indexed) {
        _expectSame(actual[index], value, '$at > $index');
      }
    default:
      expect(actual, expected, reason: at);
  }
}

/// The daily values shown here are the same as on the desktop, and so are the heart rates and zones,
/// and the VO2max.
void main() {
  // `db/users.rs` checks the same for the desktop app.
  final heartRanges = jsonDecode(
    File('$_fixtures/heart_range.expected.json').readAsStringSync(),
  ) as List;
  for (final example in heartRanges.cast<_Json>()) {
    test('the heart range and zones: ${example['name']}', () {
      final given = example['given'] as _Json;
      final range = heartRange(
        minimum: given['min'] as int?,
        maximum: given['max'] as int?,
        age: given['age'] as int?,
        sex: Sex.values.asNameMap()[given['sex']],
      );
      final resting = restingHeartRate(
        (given['measuredResting'] as num?)?.toDouble(),
        range.max,
      );
      List<int>? zones(ZoneMethod method) => switch (resolveZones(
        method,
        range: range,
        resting: resting,
        custom: (given['own'] as List?)?.cast<int>(),
      )) {
        final zones? => [zones.floor, ...zones.upper],
        null => null,
      };
      expect({
        'name': example['name'],
        'given': given,
        'range': {
          'min': range.min,
          'max': range.max,
          'source': range.source.name,
        },
        'resting': {
          'bpm': resting.bpm,
          'source': resting.isMeasured ? 'appleHealth' : 'default',
        },
        'zones': {
          for (final method in ZoneMethod.values) method.name: zones(method),
        },
        'suggested': suggestedBounds(range),
      }, example);
    });
  }

  // `analysis/cardio.rs` checks the same for the desktop app.
  final vo2max = jsonDecode(
    File('$_fixtures/cardio/vo2max.expected.json').readAsStringSync(),
  ) as _Json;
  for (final example in (vo2max['cases'] as List).cast<_Json>()) {
    test('the VO2max: ${example['name']}', () {
      final given = example['given'] as _Json;
      final at = _time(vo2max['at']);
      DateTime ago(_Json value) =>
          at.subtract(Duration(days: value['daysAgo'] as int));
      // The one that is looked at, without a route.
      final activity = workout('shown', at);
      final day = Training.measuredDay(activity);
      final history = DailyHistory({
        for (final value in (given['appleHealth'] as List).cast<_Json>())
          if (daysAfter(day, -(value['daysAgo'] as int)) case final day)
            day: DailyValues(
              day: day,
              vo2max: (value['value'] as num).toDouble(),
            ),
      }, readAt: at);
      final found =
          Training(activity, Recording.of(activity), [
            for (final (index, run)
                in (given['runs'] as List).cast<_Json>().indexed)
              (
                activity: workout('$index', ago(run)),
                summary: Summary(
                  kilometers: (run['km'] as num).toDouble(),
                  splits: [
                    for (final [num km, num? speed, int bpm]
                        in run['splits'] as List)
                      Split(
                        bpm: bpm,
                        pace: 6,
                        speed: speed?.toDouble(),
                        power: (perKg: 0, fixed: 0),
                        seconds: 360,
                        kilometers: km.toDouble(),
                      ),
                  ],
                ),
              ),
          ]).vo2max(
            Profile(
              today: at,
              entered: {Detail.maximumHeartRate: ?given['maximum'] as int?},
            ),
            measured: history.latest(HealthKind.vo2max, day),
            resting: (given['resting'] as num?)?.toDouble(),
          );
      final expected = example['expected'] as _Json?;
      expect(found?.source, switch (expected?['source']) {
        final String source => Vo2maxSource.values.byName(source),
        _ => isNull,
      });
      if (expected != null) {
        expect(found!.value, closeTo(expected['value'] as num, 1e-9));
      }
    });
  }

  // `analysis/mod.rs` checks the same for the desktop app.
  final curves = jsonDecode(
    File('$_fixtures/fitness/curve.expected.json').readAsStringSync(),
  ) as _Json;
  for (final example in (curves['cases'] as List).cast<_Json>()) {
    test('the fitness: ${example['name']}', () async {
      await inTimeZone(curves['timeZone'] as String, () async {
        final until = DateTime.parse(example['until'] as String);
        final history = DailyHistory({
          for (final MapEntry(:key, :value)
              in (example['resting'] as _Json).entries)
            DateTime.parse(key): DailyValues(
              day: DateTime.parse(key),
              restingHeartRate: (value as num).toDouble(),
            ),
        }, readAt: until);
        final profile = Profile(
          today: until,
          entered: {Detail.maximumHeartRate: ?example['maximum'] as int?},
        );
        final past = <Workout>[];
        final peakEpocs = <String, double?>{};
        for (final (index, given)
            in (example['activities'] as List).cast<_Json>().indexed) {
          final activity = workout(
            '$index',
            DateTime.parse(given['start'] as String),
            sport: given['sport'] as String,
          );
          past.add(activity);
          peakEpocs[activity.id] = accumulate(
            splitSamples([
              for (final [int bpm, int seconds] in given['splits'] as List)
                (bpm: bpm.toDouble(), seconds: seconds.toDouble()),
            ]),
            basisFor(activity, profile, history),
          )?.peak;
        }
        String keyOf(DateTime day) => day.toIso8601String().substring(0, 10);
        Matcher near(Object? value) => closeTo(value! as num, 1e-6);
        final loads = dailyLoads([
          for (final activity in past)
            if (!activity.start.isAfter(until))
              (start: activity.start, peakEpoc: peakEpocs[activity.id]),
        ]);
        expect(
          {
            for (final MapEntry(:key, :value) in loads.entries)
              keyOf(key): value,
          },
          {
            for (final MapEntry(:key, :value)
                in (example['loads'] as _Json).entries)
              key: near(value),
          },
        );
        // Shown for one without heart rate that ends the period.
        final shown = workout('shown', until);
        final trend = Training(shown, Recording.of(shown), [
          for (final activity in past)
            (activity: activity, summary: const Summary()),
        ]).trend(basisFor(shown, profile, history), peakEpocs);
        expect(
          [
            for (final day in trend) [keyOf(day.day), day.fitness, day.fatigue],
          ],
          [
            for (final [day, fitness, fatigue] in example['curve'] as List)
              [day, near(fitness), near(fatigue)],
          ],
        );
      });
    });
  }

  for (final name in ['autumn', 'spring']) {
    test('the $name of the shared examples gives what is expected', () async {
      final json =
          jsonDecode(File('$_folder/$name.json').readAsStringSync()) as _Json;
      final expected = File('$_folder/$name.expected.json');
      await inTimeZone(json['timeZone'] as String, () async {
        final actual = jsonDecode(jsonEncode(_Example(json).all())) as _Json;
        if (_writes) {
          final views = [
            for (final MapEntry(:key, :value) in actual.entries)
              '${jsonEncode(key)}: ${jsonEncode(value)}',
          ].join(',\n');
          expected.writeAsStringSync('{\n$views\n}\n');
        }
        _expectSame(actual, jsonDecode(expected.readAsStringSync()), name);
      });
    });
  }
}
