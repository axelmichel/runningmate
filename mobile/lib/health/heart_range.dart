/// The heart rates the zones and the training effect are based on (ADR-0019), as `heart_range` and
/// `resting_heart_rate` in `db/users.rs` of the desktop app have them: a change here belongs there,
/// too. `tests/fixtures/heart_range.expected.json` of the desktop app is checked by both.
library;

import 'model.dart';

/// The lowest and highest heart rates that can be entered, in bpm.
const lowestMinimum = 40;
const highestMinimum = 150;
const lowestMaximum = 120;
const highestMaximum = 230;

/// A stored maximum below this is a mistake.
const _leastMaximum = 100;

/// The maximum as long as neither it nor age and sex are known.
const _fallbackMaximum = 180;

/// The resting heart rate without a usable one from Apple Health.
const _assumedResting = 60;

/// The resting heart rate lies at least this far below the maximum.
const _leastReserve = 20;

/// Where the maximum heart rate comes from.
enum HeartRangeSource { entered, ageAndSex, fallback }

/// Where zone 1 starts, which is not the resting heart rate, and the maximum. [source] is that of the
/// maximum: the minimum is entered or half of it.
typedef HeartRange = ({int min, int max, HeartRangeSource source});

/// The range in effect:
///
/// - The [maximum] that was entered, else by [age] and [sex] after Tanaka (men, 208 − 0.7 · age) or
///   Gulati (women, 206 − 0.88 · age), else 180.
/// - The [minimum] that was entered if it is below the maximum, else half of the maximum.
HeartRange heartRange({int? minimum, int? maximum, int? age, Sex? sex}) {
  // Whole numbers round the same way in both apps.
  final byAge = switch ((age, sex)) {
    (final age?, Sex.male) => (2080 - 7 * age + 5) ~/ 10,
    (final age?, Sex.female) => (20600 - 88 * age + 50) ~/ 100,
    _ => null,
  };
  final (max, source) = maximum != null && maximum >= _leastMaximum
      ? (maximum, HeartRangeSource.entered)
      : byAge != null
      ? (byAge.clamp(lowestMaximum, highestMaximum), HeartRangeSource.ageAndSex)
      : (_fallbackMaximum, HeartRangeSource.fallback);
  final counts = minimum != null && minimum > 0 && minimum < max;
  return (min: counts ? minimum : max ~/ 2, max: max, source: source);
}

/// The resting heart rate in effect, and whether it was measured by Apple Health.
typedef Resting = ({int bpm, bool isMeasured});

/// The one Apple Health [measured], unless it is too close to the [maximum], else 60.
Resting restingHeartRate(double? measured, int maximum) {
  final bpm = measured?.round();
  return bpm != null && bpm > 0 && bpm <= maximum - _leastReserve
      ? (bpm: bpm, isMeasured: true)
      : (bpm: _assumedResting, isMeasured: false);
}
