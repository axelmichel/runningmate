import 'dart:math';

import 'model.dart';
import 'values.dart';

/// Recordings starting this far apart or closer can be the same one, as in the desktop app
/// (`SAME_START_SECONDS` in `db/sources.rs`).
const _sameStart = Duration(minutes: 10);

bool startsMatch(DateTime a, DateTime b) => a.difference(b).abs() <= _sameStart;

/// Whether two devices or apps recorded the same activity: about the same start and distance (1 %,
/// at least 50 m, as in the desktop app). Without a distance the sport decides.
bool sameRecording(Workout a, Workout b) {
  if (!startsMatch(a.start, b.start)) return false;
  return switch ((a.distanceMeters, b.distanceMeters)) {
    (final x?, final y?) => (x - y).abs() <= max(0.01 * max(x, y), 50),
    _ => sportFamily(a.sport) == sportFamily(b.sport),
  };
}
