/// Training paces from a VO2max as in Jack Daniels' tables. The desktop app has the same in
/// `app/src-tauri/src/training/paces.rs`: a change here belongs there, too.
library;

import 'dart:math';

import '../health/fitness.dart';
import 'matching.dart';

typedef Paces = ({
  PaceRange easy,
  PaceRange marathon,
  PaceRange threshold,
  PaceRange interval,
  PaceRange repetition,
});

/// Seconds per km either side of the pace of a race.
const raceSpread = 3.0;

PaceRange paceAround(double pace, double spread) =>
    (fast: pace - spread, slow: pace + spread);

/// Seconds per km at which the oxygen cost is [share] of [vo2max].
double _paceAt(double vo2max, double share) {
  final cost = vo2max * share + 4.60;
  const a = 0.000104;
  const b = 0.182258;
  final speed = (-b + sqrt(b * b + 4 * a * cost)) / (2 * a);
  return 60000 / speed;
}

/// The seconds someone with this [vo2max] needs for [kilometers] at full effort.
double raceTime(double vo2max, double kilometers) {
  // Between 2:00 and 12:00 per km covers everyone.
  var (fast, slow) = (kilometers * 120, kilometers * 720);
  for (var i = 0; i < 60; i++) {
    final middle = (fast + slow) / 2;
    final value = vdot(kilometers * 1000, middle);
    // A longer time means a lower value; what is not plausible counts as too slow.
    if (value != null && value > vo2max) {
      fast = middle;
    } else {
      slow = middle;
    }
  }
  return (fast + slow) / 2;
}

Paces pacesOf(double vo2max) {
  PaceRange between(double fast, double slow) =>
      (fast: _paceAt(vo2max, fast), slow: _paceAt(vo2max, slow));
  return (
    easy: between(0.70, 0.62),
    marathon: paceAround(raceTime(vo2max, 42.195) / 42.195, 5),
    threshold: between(0.89, 0.86),
    interval: between(0.99, 0.96),
    repetition: between(1.06, 1.03),
  );
}

/// The VO2max it takes to run [kilometers] in [seconds]; null without both, or if that is not plausible.
double? wantedVo2max(double? kilometers, num? seconds) =>
    kilometers == null || seconds == null
    ? null
    : vdot(kilometers * 1000, seconds.toDouble());

/// What the training is planned with: the VO2max the user [has] or the one a target time [wants],
/// whichever is lower. Training for more still begins where the user is.
double? trainingVo2max(double? has, double? wants) => switch ((has, wants)) {
  (final has?, final wants?) => min(has, wants),
  _ => has ?? wants,
};

/// Seconds per km in a race: those of the target time, else those that fit the VO2max; null without
/// both.
double? racePaceOf(double kilometers, num? seconds, double? vo2max) =>
    switch ((seconds, vo2max)) {
      (final seconds?, _) => seconds / kilometers,
      (null, final vo2max?) => raceTime(vo2max, kilometers) / kilometers,
      _ => null,
    };
