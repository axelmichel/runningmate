/// The analysis of an activity for the user it belongs to: which of their details count, and what
/// takes the place of a missing one (`docs/metrics/trainings-effect.md`).
library;

import '../health/daily.dart';
import '../health/effect_score.dart';
import '../health/fitness.dart';
import '../health/model.dart';
import '../health/recording.dart';
import '../health/splits.dart';
import '../health/summary_reader.dart';
import '../health/training_effect.dart';
import '../health/values.dart';
import 'profile.dart';
import 'zones.dart';

/// In kg, without a weight in the details.
const _assumedWeight = 70.0;

/// The heart rates the effect of an activity on [day] is measured against, with the resting one Apple
/// Health [measured] last up to then.
HeartRateBasis basisOf(Profile profile, DateTime day, {double? measured}) =>
    HeartRateBasis(
      maximum: profile.maximumHeartRate,
      age: switch (profile.birthday) {
        final birthday? => ageOn(birthday, day),
        null => null,
      },
      sex: profile[Detail.sex] as Sex?,
      measured: measured,
    );

/// What the activities up to one, itself included, say about it.
class Training {
  Training(this.activity, this.recording, List<PastActivity> past)
    : _past = [
        for (final other in past)
          if (other.activity.id != activity.id &&
              !other.activity.start.isAfter(activity.start))
            other,
        // As it is shown, even if it was not stored yet.
        (activity: activity, summary: recording.summary),
      ];

  final Workout activity;
  final Recording recording;
  final List<PastActivity> _past;

  late final _family = familyOnMac(activity.sport);

  /// The first moment that counts for everything but the curve itself.
  static DateTime firstOf(Workout activity) =>
      activity.start.subtract(const Duration(days: historyDays));

  Iterable<PastActivity> get _recent =>
      _past.where((other) => !other.activity.start.isBefore(firstOf(activity)));

  /// What Apple Health [measured] last up to [measuredDay], if it isn't too old, else estimated from
  /// the heart rate of the runs; null without both. [resting] is as for the [effect].
  Vo2max? vo2max(Profile profile, {Measured? measured, double? resting}) =>
      currentVo2max(
        [
          for (final (:activity, :summary) in _recent)
            if (familyOnMac(activity.sport) == SportFamily.running) summary,
        ],
        basisOf(profile, trainingDay(activity.start), measured: resting),
        day: measuredDay(activity),
        measured: measured,
      );

  /// The day up to which the resting heart rate and VO2max of Apple Health count for [activity]: as on
  /// the Mac its [trainingDay], as a day of the daily values.
  static DateTime measuredDay(Workout activity) {
    final day = trainingDay(activity.start);
    return DateTime(day.year, day.month, day.day);
  }

  /// Null without heart rate. [resting] is what Apple Health measured last up to [measuredDay].
  TrainingEffect? effect(Profile profile, Vo2max? vo2max, {double? resting}) =>
      TrainingEffect.of(
        recording.samples,
        basisOf(profile, trainingDay(activity.start), measured: resting),
        vo2max: vo2max?.value,
      );

  /// Null without a track.
  int? score(Profile profile) {
    final weight = profile[Detail.weight] as double? ?? _assumedWeight;
    final own = averagesOfAll(recording.summary.splits, weight);
    if (own == null) return null;
    return effectScore(
      _family,
      own,
      baseline(_family, [
        for (final other in _recent)
          if (other.activity.id != activity.id &&
              familyOnMac(other.activity.sport) == _family)
            for (final split in other.summary.splits)
              ?averagesOf(split, weight),
      ]),
    );
  }

  /// Whether the activity itself is in the [trend].
  bool get counts => loadOf(_family, recording.summary.splits) != null;

  /// The days with training of the last [historyDays], from a curve that begins with the first
  /// activity.
  late final List<FitnessDay> trend = () {
    final first = trainingDay(firstOf(activity));
    return [
      for (final day in fitnessCurve([
        for (final (:activity, :summary) in _past)
          if (loadOf(familyOnMac(activity.sport), summary.splits)
              case final load?)
            (day: trainingDay(activity.start), load: load),
      ]))
        if (!day.day.isBefore(first)) day,
    ];
  }();
}
