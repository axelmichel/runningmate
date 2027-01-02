import 'package:flutter/foundation.dart' hide Summary;

import '../health/health_controller.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../health/splits.dart';
import '../health/summary_reader.dart';
import '../health/values.dart';
import 'baseline.dart';

/// Finds out where a new plan starts from, and again whenever Apple Health was read.
class BaselineReader extends ChangeNotifier {
  BaselineReader(this._health) {
    _health.addListener(_read);
    _read();
  }

  final HealthController _health;

  /// Null as long as not all runs that count are known. What was found last stays until it is known
  /// better.
  Baseline? get baseline => _baseline;
  Baseline? _baseline;

  /// Whether the runs could not all be read: the [baseline] is from what is known of them.
  bool get isPartial => _isPartial;
  bool _isPartial = false;

  /// How far reading the runs is; null if none is read, or it is not known.
  SummariesRead? get read => _progress;
  SummariesRead? _progress;

  /// What the runs were last read for.
  Object? _readFor;
  bool _isDisposed = false;

  Future<void> _read() async {
    final now = _health.now();
    final isKnown = _health.hasActivitiesSince(baselineFrom(now));
    final wanted = (
      _health.allActivities,
      _health.history,
      _health.reads,
      _health.error,
      isKnown,
    );
    if (_readFor == wanted) return;
    _readFor = wanted;
    bool isWanted() => !_isDisposed && _readFor == wanted;
    if (!isKnown && _health.error == null) {
      // The first read of Apple Health is still on its way there.
      _progress = _health.firstRead;
      // Not while a listener is still being added.
      await null;
      if (isWanted()) notifyListeners();
      return;
    }
    final runs = [
      for (final activity in _health.allActivities)
        if (familyOnMac(activity.sport) == SportFamily.running &&
            activity.start.isAfter(baselineFrom(now)) &&
            !activity.start.isAfter(now))
          activity,
    ];
    var isPartial = !isKnown;
    List<PastActivity> past;
    try {
      past = await _health.summariesOf(
        runs,
        goOn: isWanted,
        onRead: (read) {
          if (!isWanted()) return;
          _progress = read;
          notifyListeners();
        },
      );
    } on Exception {
      isPartial = true;
      past = [for (final run in runs) _withoutRoute(run)];
    }
    if (!isWanted()) return;
    _progress = null;
    _isPartial = isPartial;
    _baseline = Baseline.of(
      past,
      now: now,
      measured: _health.history.latest(HealthKind.vo2max, dayOf(now))?.value,
    );
    notifyListeners();
  }

  static PastActivity _withoutRoute(Workout run) =>
      (activity: run, summary: const Summary());

  @override
  void dispose() {
    _isDisposed = true;
    _health.removeListener(_read);
    super.dispose();
  }
}
