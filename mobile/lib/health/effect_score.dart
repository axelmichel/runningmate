/// The effect score from 1 to 12, calculated as in `app/src-tauri/src/analysis/effect_score.rs` of
/// the desktop app (`docs/metrics/trainings-effect.md`).
library;

import 'dart:math';

import 'splits.dart';
import 'values.dart';

/// The averages of an activity or of one of its splits.
typedef Averages = ({double bpm, double watts, double speed, double pace});

/// Those of [split] for someone of [weight] kg; null if its speed is not known.
Averages? averagesOf(Split split, double weight) => switch (split.speed) {
  final speed? => (
    bpm: split.bpm.toDouble(),
    watts: split.watts(weight).toDouble(),
    speed: speed,
    pace: split.pace,
  ),
  null => null,
};

/// Those of all [splits] of an activity; null if one of them is missing.
Averages? averagesOfAll(List<Split> splits, double weight) {
  double? average(num? Function(Split split) value) =>
      mean([for (final split in splits) ?value(split)?.toDouble()]);
  final bpm = average((split) => split.bpm);
  final watts = average((split) => split.watts(weight));
  final speed = average((split) => split.speed);
  final pace = average((split) => split.pace);
  if (bpm == null || watts == null || speed == null || pace == null) {
    return null;
  }
  return [bpm, watts, speed, pace].contains(0)
      ? null
      : (bpm: bpm, watts: watts, speed: speed, pace: pace);
}

double _load(SportFamily family, Averages averages) =>
    averages.bpm *
    (family == SportFamily.cycling ? averages.watts : averages.pace) /
    (averages.speed + 1);

/// How hard the splits of the [history] were on average; those that lack something do not count.
double baseline(SportFamily family, Iterable<Averages> history) => max(
  10,
  mean([
        for (final split in history)
          if (split.bpm > 0 &&
              split.pace > 0 &&
              split.speed > 0 &&
              (family != SportFamily.cycling || split.watts > 0))
            _load(family, (
              bpm: split.bpm,
              watts: split.watts,
              speed: max(0.1, split.speed),
              pace: split.pace,
            )),
      ]) ??
      0,
);

/// The score of an activity against the [baseline].
int effectScore(SportFamily family, Averages activity, double baseline) {
  final load = _load(family, activity);
  if (load == 0) return 1;
  final weighted = load * (1 + (activity.bpm - 120) / 20);
  final effect = pow(max(0, weighted) / (baseline + 1), 0.8).toDouble();
  return roundEven(min(effect * 6, 12)).clamp(1, 12);
}
