import 'model.dart';
import 'splits.dart';
import 'training_effect.dart';
import 'trackpoints.dart';

/// The heart rate of an activity as the analysis counts it, and its [summary]. Without a [trackOf]
/// the activity it is that of every second.
class Recording {
  const Recording._(this.summary, this.steps, this.samples, this.fromSplits);

  /// [activity] needs its route and heart rate.
  factory Recording.of(Workout activity) {
    final points = trackOf(activity);
    if (points == null) {
      final beats = heartRateBySecond(activity).skip(1);
      final steps = [for (final bpm in beats) (bpm: bpm, seconds: 1.0)];
      return Recording._(const Summary(), steps, trackSamples(steps), false);
    }
    final summary = summaryOf(activity);
    final steps = <Sample>[
      for (var i = 1; i < points.length; i++)
        (
          bpm: points[i].bpm,
          seconds:
              points[i].time.difference(points[i - 1].time).inMicroseconds /
              1e6,
        ),
    ];
    final samples = trackSamples(steps);
    final isTooSparse = samples.every((sample) => sample.bpm == null);
    return Recording._(
      summary,
      steps,
      isTooSparse
          ? splitSamples([
              for (final split in summary.splits)
                (bpm: split.bpm.toDouble(), seconds: split.seconds.toDouble()),
            ])
          : samples,
      isTooSparse,
    );
  }

  final Summary summary;

  /// Each heart rate with the time since the point before it, also after a pause.
  final List<Sample> steps;

  /// What the training effect is calculated from; [fromSplits] if the points are too far apart.
  final List<Sample> samples;
  final bool fromSplits;

  /// In ml/kg, the load of the activity for the fitness; null without any heart rate.
  double? peakEpoc(HeartRateBasis basis) => accumulate(samples, basis)?.peak;

  /// Whether there is a route with altitude.
  bool get hasTrack => summary.splits.isNotEmpty;

  bool get hasHeartRate => samples.any((sample) => sample.bpm != null);
}
