import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/fitness.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/recording.dart';
import 'package:runningmate_companion/health/training_effect.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/training.dart';
import 'package:runningmate_companion/profile/zones.dart';

import 'made_up_training.dart';
import 'time_zone.dart';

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
/// `app/src-tauri/src/analysis/mod.rs`, in the time zone `Europe/Berlin`. (It gives an activity without heart rate a score of 1; here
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
    0.815721,
    4.894323,
  ),
  (
    'hilly',
    5.89,
    [24, 50, 1535, 491, 0],
    (2.4, 0.0, 25.0, 16.1),
    false,
    54.7491,
    12,
    91,
    0.665468,
    3.573802,
  ),
  (
    'ride',
    30.27,
    [54, 2136, 2010, 0, 0],
    (1.7, 0.0, 14.0, 10.4),
    false,
    54.7491,
    12,
    91,
    0.936539,
    3.922378,
  ),
  (
    'hike',
    7.03,
    [3829, 1571, 0, 0, 0],
    (0.4, 0.0, 3.0, 3.3),
    false,
    54.7491,
    12,
    91,
    0.942340,
    2.896771,
  ),
  (
    'paused',
    7.61,
    [4, 40, 865, 1790, 0],
    (3.1, 0.0, 43.6, 25.4),
    false,
    51.9088,
    12,
    91,
    1.914892,
    8.053837,
  ),
  (
    'no heart rate',
    5.07,
    [0, 0, 0, 0, 0],
    null,
    false,
    51.9088,
    null,
    91,
    1.824792,
    5.917105,
  ),
  (
    'skating',
    5.07,
    [24, 50, 1356, 370, 0],
    (2.3, 0.0, 22.4, 15.4),
    false,
    51.9088,
    5,
    91,
    2.230718,
    6.925360,
  ),
  (
    'intervals',
    9.32,
    [0, 19, 1120, 785, 1076],
    (4.0, 2.9, 90.1, 43.7),
    false,
    52.1522,
    12,
    91,
    4.375305,
    19.792877,
  ),
  (
    'sparse',
    6.75,
    [20, 40, 1800, 540, 0],
    (2.4, 0.0, 24.9, 16.4),
    true,
    53.1289,
    11,
    91,
    4.662598,
    16.018921,
  ),
  (
    'very sparse',
    6.75,
    [0, 0, 0, 0, 0],
    (2.4, 0.0, 24.3, 15.9),
    true,
    54.1056,
    11,
    91,
    5.129326,
    17.196956,
  ),
  (
    'second ride',
    20.39,
    [764, 1936, 0, 0, 0],
    (0.7, 0.0, 5.3, 5.1),
    false,
    54.1056,
    5,
    91,
    4.898632,
    11.591765,
  ),
  (
    'easy',
    5.25,
    [139, 1661, 0, 0, 0],
    (0.8, 0.0, 5.6, 5.3),
    false,
    54.1986,
    4,
    91,
    4.800460,
    9.310312,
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
    1.035649,
    6.213894,
  ),
  (
    'hilly',
    5.89,
    [14, 40, 1100, 946, 0],
    (2.7, 0.0, 30.6, 19.2),
    false,
    52.8551,
    12,
    91,
    0.817935,
    4.375637,
  ),
  (
    'ride',
    30.27,
    [44, 1156, 3000, 0, 0],
    (1.9, 0.0, 15.7, 11.6),
    false,
    52.8551,
    12,
    91,
    1.116121,
    4.601939,
  ),
  (
    'hike',
    7.03,
    [2984, 2416, 0, 0, 0],
    (0.4, 0.0, 2.7, 3.2),
    false,
    52.8551,
    12,
    91,
    1.103634,
    3.290130,
  ),
  (
    'paused',
    7.61,
    [0, 29, 55, 2345, 270],
    (3.5, 0.0, 57.4, 32.2),
    false,
    49.8984,
    12,
    91,
    2.393228,
    10.271295,
  ),
  (
    'no heart rate',
    5.07,
    [0, 0, 0, 0, 0],
    null,
    false,
    49.8984,
    null,
    91,
    2.280621,
    7.546257,
  ),
  (
    'skating',
    5.07,
    [14, 40, 986, 760, 0],
    (2.6, 0.0, 27.3, 18.4),
    false,
    49.8984,
    5,
    91,
    2.770389,
    8.645092,
  ),
  (
    'intervals',
    9.32,
    [0, 14, 825, 790, 1371],
    (4.4, 4.5, 123.7, 57.4),
    false,
    49.6989,
    12,
    91,
    5.714816,
    26.311653,
  ),
  (
    'sparse',
    6.75,
    [0, 40, 1280, 1080, 0],
    (2.7, 0.0, 30.2, 19.6),
    true,
    50.9145,
    11,
    91,
    6.036374,
    20.890143,
  ),
  (
    'very sparse',
    6.75,
    [0, 0, 0, 0, 0],
    (2.6, 0.0, 29.4, 18.9),
    true,
    52.1302,
    11,
    91,
    6.592680,
    22.106010,
  ),
  (
    'second ride',
    20.39,
    [89, 2611, 0, 0, 0],
    (0.8, 0.0, 5.3, 5.2),
    false,
    52.1302,
    5,
    91,
    6.259759,
    14.682155,
  ),
  (
    'easy',
    5.25,
    [74, 1356, 370, 0, 0],
    (0.8, 0.0, 5.7, 5.5),
    false,
    52.2715,
    4,
    91,
    6.100290,
    11.597285,
  ),
];

/// The end of the curve up to the last activity, rest days included.
const _trend = [
  ('2030-03-02', 0.665468, 3.573802),
  ('2030-03-03', 0.649623, 3.063259),
  ('2030-03-04', 0.634156, 2.625651),
  ('2030-03-05', 0.619057, 2.250558),
  ('2030-03-06', 0.936539, 3.922378),
  ('2030-03-07', 0.914240, 3.362039),
  ('2030-03-08', 0.892473, 2.881747),
  ('2030-03-09', 0.942340, 2.896771),
  ('2030-03-10', 0.919904, 2.482947),
  ('2030-03-11', 0.898001, 2.128240),
  ('2030-03-12', 1.914892, 8.053837),
  ('2030-03-13', 1.869300, 6.903289),
  ('2030-03-14', 1.824792, 5.917105),
  ('2030-03-15', 1.781345, 5.071804),
  ('2030-03-16', 1.738932, 4.347261),
  ('2030-03-17', 4.375305, 19.792877),
  ('2030-03-18', 4.271131, 16.965324),
  ('2030-03-19', 4.169437, 14.541706),
  ('2030-03-20', 4.662598, 16.018921),
  ('2030-03-21', 5.129326, 17.196956),
  ('2030-03-22', 5.007199, 14.740248),
  ('2030-03-23', 4.887980, 12.634498),
  ('2030-03-24', 4.898632, 11.591765),
  ('2030-03-25', 4.781998, 9.935799),
  ('2030-03-26', 4.800460, 9.310312),
];

void main() {
  final past = [
    for (final activity in madeUpTraining)
      (activity: activity, summary: Recording.of(activity).summary),
  ];

  List<FitnessDay> trendOf(
    Training training,
    Profile profile,
    double? resting,
  ) {
    HeartRateBasis basis(Workout activity) =>
        basisOf(profile, trainingDay(activity.start), measured: resting);
    return training.trend(basis(training.activity), {
      for (final other in madeUpTraining)
        other.id: Recording.of(other).peakEpoc(basis(other)),
    });
  }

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
      final trend = trendOf(training, profile, resting);
      expect(trend, hasLength(days), reason: id);
      expect(trend.last.fitness, closeTo(fitness, 1e-5), reason: id);
      expect(trend.last.fatigue, closeTo(fatigue, 1e-5), reason: id);
      expect(training.counts, effect != null, reason: id);
    }
  }

  final entered = Profile(
    today: DateTime(2030, 4),
    entered: const {Detail.maximumHeartRate: 188, Detail.weight: 64.0},
  );
  Future<void> onTheMac(void Function() body) =>
      inTimeZone('Europe/Berlin', () async => body());

  test(
    'the numbers are those of the desktop app',
    () => onTheMac(() => check(entered, _withDetails, resting: 52)),
  );

  test(
    'also without any details',
    () => onTheMac(
      () => check(Profile(today: DateTime(2030, 4)), _withoutDetails),
    ),
  );

  test(
    'the trend is that of the desktop app',
    () => onTheMac(() {
      final last = madeUpTraining.last;
      final training = Training(last, Recording.of(last), past);
      final trend = trendOf(training, entered, 52);
      final end = trend.sublist(trend.length - _trend.length);
      for (final (index, (day, fitness, fatigue)) in _trend.indexed) {
        expect(end[index].day.toIso8601String(), startsWith(day));
        expect(end[index].fitness, closeTo(fitness, 1e-5));
        expect(end[index].fatigue, closeTo(fatigue, 1e-5));
        expect(end[index].form, closeTo(fitness - fatigue, 1e-5));
      }
    }),
  );
}
