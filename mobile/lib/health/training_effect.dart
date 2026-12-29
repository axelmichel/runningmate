/// The training effect after the EPOC model, calculated as in
/// `app/src-tauri/src/analysis/training_effect.rs` of the desktop app
/// (`docs/metrics/trainings-effect.md`).
library;

import 'dart:math';

import 'heart_range.dart';
import 'model.dart';
import 'track.dart';

/// A stretch of constant heart rate; null for a pause or without heart rate.
typedef Sample = ({double? bpm, double seconds});

/// The heart rates the intensity is measured against, and where they come from.
class HeartRateBasis {
  const HeartRateBasis._(this.maximum, this.maximumSource, this._resting);

  /// The maximum of [heartRange], and the resting heart rate Apple Health [measured], see
  /// [restingHeartRate].
  factory HeartRateBasis({int? maximum, int? age, Sex? sex, double? measured}) {
    final range = heartRange(maximum: maximum, age: age, sex: sex);
    return HeartRateBasis._(
      range.max,
      range.source,
      restingHeartRate(measured, range.max),
    );
  }

  final int maximum;
  final HeartRangeSource maximumSource;
  final Resting _resting;
  int get resting => _resting.bpm;
  bool get restingIsKnown => _resting.isMeasured;

  /// The share of the heart rate reserve, from 0 to 1.
  double intensity(double bpm) =>
      ((bpm - resting) / (maximum - resting)).clamp(0, 1);
}

/// The samples of a track; a longer gap is a pause, whatever the heart rate after it.
List<Sample> trackSamples(Iterable<Sample> steps) => [
  for (final (:bpm, :seconds) in steps)
    if (seconds > 0)
      (
        bpm: bpm != null && bpm > 0 && seconds <= pauseSeconds ? bpm : null,
        seconds: seconds,
      ),
];

/// The samples of splits, for a recording that is too sparse for [trackSamples].
List<Sample> splitSamples(Iterable<Sample> splits) => [
  for (final (:bpm, :seconds) in splits)
    if (seconds > 0)
      (bpm: bpm != null && bpm > 0 ? bpm : null, seconds: seconds),
];

/// EPOC in ml/kg after [seconds] at [intensity], from [epoc]: it moves towards the steady state of
/// the intensity, up or down.
double epocStep(double epoc, double intensity, double seconds) {
  final generated = 0.015 * (exp(6.5 * intensity) - 1);
  final minutes = 10 + 50 * intensity * intensity * intensity;
  final steady = generated * minutes;
  return steady + (epoc - steady) * exp(-seconds / 60 / minutes);
}

/// The [peak] EPOC in ml/kg, the minutes near the maximum heart rate weighted by how near, and how
/// many bursts there were.
typedef Accumulated = ({double peak, double anaerobicLoad, int bursts});

/// Above this intensity time counts as anaerobic.
const _anaerobicFloor = 0.85;

/// A burst is this intensity for at least that many seconds.
const _burstIntensity = 0.9;
const _burstSeconds = 15;

/// Null without any heart rate.
Accumulated? accumulate(List<Sample> samples, HeartRateBasis basis) {
  if (samples.every((sample) => sample.bpm == null)) return null;
  var epoc = 0.0;
  var peak = 0.0;
  var load = 0.0;
  var bursts = 0;
  var burst = 0.0;
  for (final (:bpm, :seconds) in samples) {
    final intensity = bpm == null ? 0.0 : basis.intensity(bpm);
    epoc = epocStep(epoc, intensity, seconds);
    peak = max(peak, epoc);
    if (intensity > _anaerobicFloor) {
      final above = (intensity - _anaerobicFloor) / (1 - _anaerobicFloor);
      load += above * above * seconds / 60;
    }
    if (intensity >= _burstIntensity) {
      if (burst < _burstSeconds && burst + seconds >= _burstSeconds) bursts++;
      burst += seconds;
    } else {
      burst = 0;
    }
  }
  return (peak: peak, anaerobicLoad: load, bursts: bursts);
}

/// The peak EPOC at aerobic effect 1 to 5 for a VO2max of [_usualVo2max].
const _thresholds = [6.0, 15.0, 35.0, 80.0, 180.0];
const _usualVo2max = 45.0;

/// What the thresholds are multiplied by: the fitter, the more it takes for the same effect.
double fitnessScale(double? vo2max) => vo2max == null || vo2max <= 0
    ? 1
    : (vo2max / _usualVo2max).clamp(0.75, 1.4);

/// From 0 to 5.
double aerobicEffect(double peak, double scale) {
  final thresholds = [for (final threshold in _thresholds) threshold * scale];
  if (peak <= thresholds.first) return max(0, peak / thresholds.first);
  for (var i = 1; i < thresholds.length; i++) {
    if (peak < thresholds[i]) {
      return i +
          log(peak / thresholds[i - 1]) /
              log(thresholds[i] / thresholds[i - 1]);
    }
  }
  return 5;
}

/// From 0 to 5; every burst after the first counts for more.
double anaerobicEffect(double load, int bursts) {
  final bonus = 1 + min(0.25 * max(0, bursts - 1), 2);
  return 5 * (1 - exp(-load * bonus / 15));
}

double recoveryHours(double peak, double scale) =>
    min(96, 24 * pow(peak / (_thresholds[2] * scale), 0.75).toDouble());

double _oneDecimal(double value) => (value * 10).round() / 10;

/// All numbers with one decimal.
class TrainingEffect {
  const TrainingEffect._({
    required this.aerobic,
    required this.anaerobic,
    required this.peakEpoc,
    required this.recovery,
    required this.basis,
  });

  /// The effect of [samples] for someone with this [vo2max]; null without any heart rate.
  static TrainingEffect? of(
    List<Sample> samples,
    HeartRateBasis basis, {
    double? vo2max,
  }) {
    final total = accumulate(samples, basis);
    if (total == null) return null;
    final scale = fitnessScale(vo2max);
    return TrainingEffect._(
      aerobic: _oneDecimal(aerobicEffect(total.peak, scale)),
      anaerobic: _oneDecimal(
        anaerobicEffect(total.anaerobicLoad, total.bursts),
      ),
      peakEpoc: _oneDecimal(total.peak),
      recovery: _oneDecimal(recoveryHours(total.peak, scale)),
      basis: basis,
    );
  }

  /// From 0 to 5.
  final double aerobic;
  final double anaerobic;

  /// In ml/kg.
  final double peakEpoc;

  /// In hours.
  final double recovery;
  final HeartRateBasis basis;
}

/// Which of the six wordings an [effect] has: its whole steps.
int effectLevel(double effect) => _oneDecimal(effect).floor().clamp(0, 5);
