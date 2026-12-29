import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/effect_score.dart';
import 'package:runningmate_companion/health/fitness.dart';
import 'package:runningmate_companion/health/heart_range.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/splits.dart';
import 'package:runningmate_companion/health/training_effect.dart';
import 'package:runningmate_companion/health/values.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/training.dart';
import 'package:runningmate_companion/profile/zones.dart';

import 'fake_health.dart';
import 'time_zone.dart';

/// The examples of the tests in `app/src-tauri/src/analysis` of the desktop app, and those of
/// `docs/metrics/trainings-effect.md` and `docs/metrics/fitness.md`.
void main() {
  /// A reserve of 130 bpm.
  final basis = HeartRateBasis(maximum: 190, measured: 60);
  double bpm(double share) => 60 + 130 * share;

  /// One sample per second for the minutes at each share of the reserve.
  List<Sample> series(List<(double share, double minutes)> parts) => [
    for (final (share, minutes) in parts)
      for (var i = 0; i < (minutes * 60).toInt(); i++)
        (bpm: bpm(share), seconds: 1),
  ];
  TrainingEffect effect(List<Sample> samples, {double? vo2max}) =>
      TrainingEffect.of(samples, basis, vo2max: vo2max)!;

  final intervals = series([
    (0.6, 15),
    for (var i = 0; i < 5; i++) ...[(0.93, 5), (0.55, 3)],
    (0.6, 10),
  ]);

  group('the training effect:', () {
    test('an easy steady run maintains', () {
      final easy = effect(series([(0.65, 60)]));
      expect(easy.aerobic, inInclusiveRange(2, 2.9));
      expect(easy.anaerobic, 0);
      expect(easy.recovery, inInclusiveRange(10, 24));
      expect(effect(series([(0.65, 30)])).aerobic, lessThan(easy.aerobic));
      expect(effect(series([(0.35, 60)])).aerobic, lessThan(1));
    });

    test('threshold intervals improve both', () {
      final hard = effect(intervals);
      final easy = effect(series([(0.65, 60)]));
      expect(hard.aerobic, greaterThanOrEqualTo(3.5));
      expect(hard.anaerobic, greaterThanOrEqualTo(2));
      expect(hard.peakEpoc, greaterThan(3 * easy.peakEpoc));
      expect(hard.recovery, greaterThan(easy.recovery));
      expect(accumulate(intervals, basis)!.bursts, 5);
      final steady = effect(series([(0.6, 15), (0.93, 25), (0.6, 10)]));
      expect(steady.anaerobic, lessThan(hard.anaerobic));
    });

    test('is capped, and has its wording', () {
      final race = effect(series([(0.97, 90)]));
      expect(race.aerobic, 5);
      expect(race.anaerobic, lessThanOrEqualTo(5));
      expect(race.recovery, 96);
      expect([0.94, 0.96, 2.0, 4.9, 5.0].map(effectLevel), [0, 1, 2, 4, 5]);
      expect(aerobicEffect(0, 1), 0);
      expect(aerobicEffect(35, 1), closeTo(3, 1e-9));
      expect(aerobicEffect(70, 2), closeTo(3, 1e-9));
    });

    test('the fitter, the more it takes for the same', () {
      final samples = series([(0.8, 40)]);
      final average = effect(samples);
      final fit = effect(samples, vo2max: 60);
      expect(fit.peakEpoc, average.peakEpoc);
      expect(fit.aerobic, lessThan(average.aerobic));
      expect(fit.recovery, lessThan(average.recovery));
    });

    test('pauses add nothing', () {
      final run = series([(0.8, 30)]);
      final plain = accumulate(run, basis)!;
      final after = accumulate([...run, (bpm: null, seconds: 1200)], basis)!;
      expect(after.peak, plain.peak);
      expect(after.anaerobicLoad, plain.anaerobicLoad);
      final half = series([(0.8, 15)]);
      expect(
        effect([...half, (bpm: null, seconds: 600), ...half]).peakEpoc,
        lessThan(effect(run).peakEpoc),
      );
      expect(accumulate([(bpm: null, seconds: 60)], basis), isNull);
      // A gap is a pause, whatever the heart rate after it.
      expect(
        trackSamples([
          (bpm: 150, seconds: 10),
          (bpm: 150, seconds: 11),
          (bpm: 0, seconds: 1),
          (bpm: 150, seconds: 0),
        ]),
        [
          (bpm: 150, seconds: 10),
          (bpm: null, seconds: 11),
          (bpm: null, seconds: 1),
        ],
      );
    });

    test('splits give a similar result', () {
      final fromSplits = effect(
        splitSamples([
          for (var i = 0; i < 3; i++) (bpm: bpm(0.75), seconds: 900),
        ]),
      );
      expect(
        fromSplits.peakEpoc,
        closeTo(effect(series([(0.75, 45)])).peakEpoc, 0.5),
      );
    });

    test('what is missing has something in its place', () {
      expect(basis.maximumSource, HeartRangeSource.entered);
      expect(basis.restingIsKnown, isTrue);
      final age = HeartRateBasis(
        maximum: 0,
        age: 50,
        sex: Sex.male,
        measured: 0,
      );
      expect(
        (age.maximum, age.maximumSource),
        (173, HeartRangeSource.ageAndSex),
      );
      expect((age.resting, age.restingIsKnown), (60, false));
      final nothing = HeartRateBasis(age: 50);
      expect(
        (nothing.maximum, nothing.maximumSource),
        (180, HeartRangeSource.fallback),
      );
      // Too close to the maximum.
      final close = HeartRateBasis(maximum: 150, measured: 140);
      expect(close.restingIsKnown, isFalse);
      expect((close.intensity(60), close.intensity(200)), (0, 1));
    });

    test('the example of the documentation', () {
      final run = TrainingEffect.of(
        [for (var i = 0; i < 3000; i++) (bpm: 150.0, seconds: 1.0)],
        HeartRateBasis(maximum: 185, measured: 55),
        vo2max: 50,
      )!;
      expect((run.aerobic, run.anaerobic), (3.1, 0));
      expect(run.peakEpoc, closeTo(41.4, 0.2));
      expect(run.recovery.floor(), 25);
    });

    test('the table of the documentation', () {
      for (final (samples, epoc, aerobic, anaerobic, recovery) in [
        (series([(0.6, 30)]), 12, 1.7, 0.0, 10),
        (series([(0.65, 60)]), 22, 2.5, 0.0, 17),
        (series([(0.7, 120)]), 38, 3.1, 0.0, 25),
        (series([(0.82, 45)]), 81, 4.0, 0.0, 45),
        (intervals, 101, 4.3, 3.1, 53),
        (series([(0.92, 45)]), 174, 5.0, 2.4, 80),
      ]) {
        final found = effect(samples);
        expect(found.peakEpoc.round(), epoc);
        expect(found.aerobic, closeTo(aerobic, 0.051));
        expect(found.anaerobic, anaerobic);
        expect(found.recovery.round(), recovery);
      }
    });
  });

  test('the basis takes the age on the day, and never the minimum', () {
    HeartRateBasis of(Map<Detail, Object> entered, {double? measured}) =>
        basisOf(
          Profile(
            today: DateTime(2030, 5, 20),
            entered: entered,
            // That of today.
            measuredResting: 70,
            customBounds: const [100, 120, 140, 160, 178],
          ),
          DateTime(2020, 5, 20),
          measured: measured,
        );
    final person = {
      Detail.birthday: DateTime(1980, 5, 21),
      Detail.sex: Sex.female,
    };
    // 206 − 0.88 · 39.
    expect(of(person).maximum, 172);
    expect(of({...person, Detail.maximumHeartRate: 190}).maximum, 190);
    expect(of({Detail.minimumHeartRate: 48}).resting, 60);
    expect(of(person, measured: 48).resting, 48);
  });

  test(
    'the resting heart rate is that of the day on the desktop app',
    () async {
      await inTimeZone('Europe/Berlin', () async {
        DateTime day(int hour) =>
            Training.restingDay(workout('a', DateTime(2030, 5, 20, hour)));
        // Still the day before in UTC, as a day of the daily values.
        expect(day(1), DateTime(2030, 5, 19));
        expect(day(3), DateTime(2030, 5, 20));
      });
    },
  );

  group('the effect score', () {
    Averages averages(double bpm, double pace, double speed) =>
        (bpm: bpm, watts: 160, speed: speed, pace: pace);

    test('compares with the history', () {
      final base = baseline(SportFamily.running, [
        averages(140, 6.5, 2.6),
        averages(150, 6, 2.8),
        // Without heart rate it does not count.
        averages(0, 6, 2.8),
      ]);
      expect(base, closeTo((140 * 6.5 / 3.6 + 150 * 6 / 3.8) / 2, 1e-9));
      final effect = pow(147 * 6.6 / 3.5 * (1 + 27 / 20) / (base + 1), 0.8) * 6;
      expect(
        effectScore(SportFamily.running, averages(147, 6.6, 2.5), base),
        effect.round().clamp(1, 12),
      );
    });

    test('has a lowest baseline and a lowest score', () {
      expect(baseline(SportFamily.running, []), 10);
      expect(effectScore(SportFamily.running, averages(90, 6, 2.5), 10), 1);
    });
  });

  group('fitness', () {
    Split split(int bpm, double pace, double speed) => Split(
      kilometers: 1,
      bpm: bpm,
      pace: pace,
      speed: speed,
      power: (perKg: 1, fixed: 0),
      seconds: 300,
    );

    test(
      'weights the load by sport and leaves out splits without heart rate',
      () {
        final splits = [split(150, 6, 2), split(0, 6, 2)];
        expect(loadOf(SportFamily.running, splits), 300);
        expect(loadOf(SportFamily.cycling, splits), 240);
        expect(loadOf(SportFamily.walking, splits), 150);
        expect(loadOf(SportFamily.running, [splits.last]), isNull);
      },
    );

    test('starts with the first load, and a day has one sum', () {
      final first = DateTime.utc(2030, 5);
      final curve = fitnessCurve([
        (day: DateTime.utc(2030, 5, 9), load: 0),
        (day: first, load: 30),
        (day: first, load: 40),
      ]);
      expect((curve[0].fitness, curve[0].fatigue), (70, 70));
      expect(curve[1].fitness, closeTo(70 - 70 / 42, 1e-12));
      expect(curve[1].fatigue, closeTo(60, 1e-12));
      expect(curve[1].form, greaterThan(0));
      expect(fitnessCurve([]), isEmpty);
    });

    test('the zones of the form begin at their bounds', () {
      FormZone? of(double fatigue) =>
          FormZone.of(FitnessDay(DateTime.utc(2030), 100, fatigue));
      expect(of(131), FormZone.highRisk);
      expect(of(130), FormZone.optimal);
      expect(of(110), FormZone.grey);
      expect(of(95), FormZone.fresh);
      expect(of(80), FormZone.transition);
      expect(FormZone.of(FitnessDay(DateTime.utc(2030), 0, 0)), isNull);
    });
  });

  group('VO2max', () {
    test("is that of Daniels' tables", () {
      expect(vdot(5000, 19 * 60 + 57), closeTo(50, 0.2));
      expect(vdot(10000, 50 * 60 + 3), closeTo(40, 0.2));
      expect(vdot(5000, 600), isNull);
    });

    test('is the 90th percentile of three or more', () {
      expect(estimatedVo2max([30, 31]), isNull);
      expect(estimatedVo2max([for (var i = 0; i < 11; i++) 30.0 + i]), 39);
    });

    test('needs runs of 3 km', () {
      Summary run(double kilometers) =>
          Summary(kilometers: kilometers, movingSeconds: kilometers * 300);
      expect(vo2maxOf([run(5), run(5), run(2.99)]), isNull);
      expect(vo2maxOf([run(5), run(5), run(3)]), isNotNull);
    });
  });

  test('the bounds of the zones are their upper limits', () {
    const bounds = ZoneBounds(82, [98, 114, 131, 147, 164]);
    expect(
      [90.0, 98.0, 99.0, 150.0, 147.0, 190.0].map((bpm) => zoneOf(bpm, bounds)),
      [0, 0, 1, 4, 3, 4],
    );
    expect(
      secondsInZones([
        (bpm: 140, seconds: 30),
        (bpm: 140, seconds: 30.5),
        (bpm: 0, seconds: 5),
        (bpm: null, seconds: 5),
        (bpm: 150, seconds: 10),
      ], bounds),
      [0, 0, 0, 30, 10],
    );
  });

  test('a summary is stored as a whole', () {
    const summary = Summary(
      splits: [
        Split(
          bpm: 150,
          pace: 5.5,
          speed: null,
          power: (perKg: 1.5, fixed: 2),
          seconds: 330,
          kilometers: 1.01,
        ),
      ],
      kilometers: 1.02,
      movingSeconds: 325,
    );
    final read = Summary.fromJson(summary.toJson());
    expect(read.toJson(), summary.toJson());
    expect((read.kilometers, read.movingSeconds), (1.02, 325));
    expect(read.splits.single.watts(70), 107);
  });
}
