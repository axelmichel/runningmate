import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/recording.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/training.dart';
import 'package:runningmate_companion/profile/zones.dart';

import 'made_up_training.dart';

typedef _Expected = (
  String id,
  double kilometers,
  List<double> zones,
  (double aerobic, double anaerobic, double peakEpoc, double recovery)? effect,
  bool fromSplits,
  double? vo2max,
  int? score,
  int days,
  double fitness,
  double fatigue,
);

/// What the desktop app calculates for [madeUpTraining]: the activities were written with
/// `writeTcx`, imported with `importer::import_file`, and these are the results of
/// `heart_rate_zones`, `training_effect`, `effect_score` and `fitness_trend` in
/// `app/src-tauri/src/analysis/mod.rs`. (It gives an activity without heart rate a score of 1; here
/// it has none.)
const _withDetails = <_Expected>[
  (
    'long ago',
    6.75,
    [14, 40, 1426, 920, 0],
    (2.8, 0.0, 34.3, 21.3),
    false,
    51.7129,
    12,
    1,
    229.584979,
    229.584979,
  ),
  (
    'hilly',
    5.89,
    [24, 50, 1535, 491, 0],
    (2.4, 0.0, 25.0, 16.1),
    false,
    54.7491,
    12,
    1,
    229.470081,
    228.895592,
  ),
  (
    'ride',
    30.27,
    [54, 2136, 2010, 0, 0],
    (1.7, 0.0, 14.0, 10.4),
    false,
    54.7491,
    12,
    2,
    224.711230,
    200.424557,
  ),
  (
    'hike',
    7.03,
    [3829, 1571, 0, 0, 0],
    (0.4, 0.0, 3.0, 3.3),
    false,
    54.7491,
    12,
    3,
    226.709081,
    215.881184,
  ),
  (
    'paused',
    7.61,
    [4, 40, 865, 1790, 0],
    (3.1, 0.0, 43.6, 25.4),
    false,
    51.9088,
    12,
    4,
    227.701166,
    223.380540,
  ),
  (
    'no heart rate',
    5.07,
    [0, 0, 0, 0, 0],
    null,
    false,
    51.9088,
    null,
    4,
    227.701166,
    223.380540,
  ),
  (
    'skating',
    5.07,
    [24, 50, 1356, 370, 0],
    (2.3, 0.0, 22.4, 15.4),
    false,
    51.9088,
    5,
    5,
    224.834163,
    206.795752,
  ),
  (
    'intervals',
    9.32,
    [0, 19, 1120, 785, 1076],
    (4.0, 2.9, 90.1, 43.7),
    false,
    52.1522,
    12,
    5,
    229.819292,
    236.706528,
  ),
  (
    'sparse',
    6.75,
    [20, 40, 1800, 540, 0],
    (2.4, 0.0, 24.9, 16.4),
    true,
    53.1289,
    11,
    6,
    229.636770,
    234.627507,
  ),
  (
    'very sparse',
    6.75,
    [0, 0, 0, 0, 0],
    (2.4, 0.0, 24.3, 15.9),
    true,
    54.1056,
    11,
    7,
    229.485354,
    233.006043,
  ),
  (
    'second ride',
    20.39,
    [764, 1936, 0, 0, 0],
    (0.7, 0.0, 5.3, 5.1),
    false,
    54.1056,
    5,
    8,
    224.579358,
    203.067117,
  ),
  (
    'easy',
    5.25,
    [139, 1661, 0, 0, 0],
    (0.8, 0.0, 5.6, 5.3),
    false,
    54.1986,
    4,
    9,
    223.269106,
    198.278782,
  ),
];

/// The same without anything in the profile, and with nothing of the resting heart rate.
const _withoutDetails = <_Expected>[
  (
    'long ago',
    6.75,
    [4, 40, 720, 1636, 0],
    (3.1, 0.0, 43.5, 26.2),
    false,
    49.7305,
    12,
    1,
    229.584979,
    229.584979,
  ),
  (
    'hilly',
    5.89,
    [14, 40, 1100, 946, 0],
    (2.7, 0.0, 30.6, 19.2),
    false,
    52.8551,
    12,
    1,
    229.470081,
    228.895592,
  ),
  (
    'ride',
    30.27,
    [44, 1156, 3000, 0, 0],
    (1.9, 0.0, 15.7, 11.6),
    false,
    52.8551,
    12,
    2,
    224.711230,
    200.424557,
  ),
  (
    'hike',
    7.03,
    [2984, 2416, 0, 0, 0],
    (0.4, 0.0, 2.7, 3.2),
    false,
    52.8551,
    12,
    3,
    226.709081,
    215.881184,
  ),
  (
    'paused',
    7.61,
    [0, 29, 55, 2345, 270],
    (3.5, 0.0, 57.4, 32.2),
    false,
    49.8984,
    12,
    4,
    227.701166,
    223.380540,
  ),
  (
    'no heart rate',
    5.07,
    [0, 0, 0, 0, 0],
    null,
    false,
    49.8984,
    null,
    4,
    227.701166,
    223.380540,
  ),
  (
    'skating',
    5.07,
    [14, 40, 986, 760, 0],
    (2.6, 0.0, 27.3, 18.4),
    false,
    49.8984,
    5,
    5,
    224.834163,
    206.795752,
  ),
  (
    'intervals',
    9.32,
    [0, 14, 825, 790, 1371],
    (4.4, 4.5, 123.7, 57.4),
    false,
    49.6989,
    12,
    5,
    229.819292,
    236.706528,
  ),
  (
    'sparse',
    6.75,
    [0, 40, 1280, 1080, 0],
    (2.7, 0.0, 30.2, 19.6),
    true,
    50.9145,
    11,
    6,
    229.636770,
    234.627507,
  ),
  (
    'very sparse',
    6.75,
    [0, 0, 0, 0, 0],
    (2.6, 0.0, 29.4, 18.9),
    true,
    52.1302,
    11,
    7,
    229.485354,
    233.006043,
  ),
  (
    'second ride',
    20.39,
    [89, 2611, 0, 0, 0],
    (0.8, 0.0, 5.3, 5.2),
    false,
    52.1302,
    5,
    8,
    224.579358,
    203.067117,
  ),
  (
    'easy',
    5.25,
    [74, 1356, 370, 0, 0],
    (0.8, 0.0, 5.7, 5.5),
    false,
    52.2715,
    4,
    9,
    223.269106,
    198.278782,
  ),
];

/// The whole curve up to the last activity.
const _trend = [
  ('2030-03-02', 229.470081, 228.895592),
  ('2030-03-06', 224.711230, 200.424557),
  ('2030-03-09', 226.709081, 215.881184),
  ('2030-03-12', 227.701166, 223.380540),
  ('2030-03-17', 229.819292, 236.706528),
  ('2030-03-20', 229.636770, 234.627507),
  ('2030-03-21', 229.485354, 233.006043),
  ('2030-03-24', 224.579358, 203.067117),
  ('2030-03-26', 223.269106, 198.278782),
];

void main() {
  final past = [
    for (final activity in madeUpTraining)
      (activity: activity, summary: Recording.of(activity).summary),
  ];

  void check(Profile profile, List<_Expected> all, {double? resting}) {
    for (final (index, activity) in madeUpTraining.indexed) {
      final (
        id,
        kilometers,
        zones,
        effect,
        fromSplits,
        vo2max,
        score,
        days,
        fitness,
        fatigue,
      ) = all[index];
      expect(activity.id, id);
      final recording = Recording.of(activity);
      expect(recording.summary.kilometers, kilometers, reason: id);
      expect(secondsInZones(recording.steps, profile.zones), zones, reason: id);
      final training = Training(activity, recording, past);
      final estimated = training.vo2max(profile, resting: resting);
      expect(
        estimated?.value,
        vo2max == null ? isNull : closeTo(vo2max, 1e-4),
        reason: id,
      );
      final found = training.effect(profile, estimated, resting: resting);
      expect(
        found == null
            ? null
            : (found.aerobic, found.anaerobic, found.peakEpoc, found.recovery),
        effect,
        reason: id,
      );
      if (effect != null) expect(recording.fromSplits, fromSplits, reason: id);
      expect(training.score(profile), score, reason: id);
      final trend = training.trend;
      expect(trend, hasLength(days), reason: id);
      expect(trend.last.fitness, closeTo(fitness, 1e-5), reason: id);
      expect(trend.last.fatigue, closeTo(fatigue, 1e-5), reason: id);
      expect(training.counts, effect != null, reason: id);
    }
  }

  test('the numbers are those of the desktop app', () {
    check(
      Profile(
        today: DateTime(2030, 4),
        entered: const {Detail.maximumHeartRate: 188, Detail.weight: 64.0},
      ),
      _withDetails,
      resting: 52,
    );
  });

  test('also without any details', () {
    check(Profile(today: DateTime(2030, 4)), _withoutDetails);
  });

  test('the trend is that of the desktop app', () {
    final last = madeUpTraining.last;
    final trend = Training(last, Recording.of(last), past).trend;
    expect(trend, hasLength(_trend.length));
    for (final (index, (day, fitness, fatigue)) in _trend.indexed) {
      expect(trend[index].day.toIso8601String(), startsWith(day));
      expect(trend[index].fitness, closeTo(fitness, 1e-5));
      expect(trend[index].fatigue, closeTo(fatigue, 1e-5));
      expect(trend[index].form, closeTo(fitness - fatigue, 1e-5));
    }
  });
}
