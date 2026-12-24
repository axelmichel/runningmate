import 'package:flutter/foundation.dart';

import 'health_reader.dart';
import 'health_source.dart';
import 'model.dart';
import 'period.dart';

/// Holds what was last read from Apple Health and reads it again on request.
class HealthController extends ChangeNotifier {
  HealthController(this.source, {this.now = DateTime.now});

  final HealthSource source;
  final DateTime Function() now;
  Future<void>? _running;
  bool _again = false;

  /// The last successful read; stays when a later one fails.
  HealthSnapshot? snapshot;

  /// The month to show.
  late Period month = Period.month(now());

  /// Whether [month] is the current one and moves on with it, not an older one that was turned to.
  bool _follows = true;

  bool get isCurrentMonth => month.start == Period.month(now()).start;

  /// The activities of [month]; null until they are read.
  PeriodActivities? get activities {
    final read = snapshot?.activities;
    return read?.period.start == month.start ? read : null;
  }

  /// Shows the month [months] after [month], or before it if negative, and reads it. There is
  /// none after the current one.
  void turnMonth(int months) {
    final shown = month.start;
    final next = Period.month(DateTime(shown.year, shown.month + months));
    final current = Period.month(now());
    _follows = !next.start.isBefore(current.start);
    month = next;
    // Why the month before could not be read says nothing about this one.
    error = null;
    notifyListeners();
    refresh();
  }

  /// Why the last read failed, null if it succeeded.
  Exception? error;

  /// Asks for access and reads. A call during a read makes it read once more afterwards: access
  /// can have been granted since it began.
  Future<void> refresh() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _readUntilCurrent();
  }

  Future<void> _readUntilCurrent() async {
    try {
      do {
        _again = false;
        await _read();
      } while (_again);
    } finally {
      _running = null;
    }
  }

  Future<void> _read() async {
    final shown = month;
    final wanted = _follows ? Period.month(now()) : shown;
    HealthSnapshot? read;
    try {
      await source.requestAccess();
      read = await readSnapshot(source, now(), wanted);
      error = null;
    } on Exception catch (failure) {
      // If another read follows, that one says whether it worked: the month can have changed.
      if (!_again) error = failure;
    }
    // Only now, so that turning during the read starts from the month on the screen. A month
    // turned to meanwhile stays.
    if (identical(month, shown)) month = wanted;
    // A month that was turned away from must not take the place of what is held: the read that
    // follows is for the one on the screen. With nothing held yet, it has the daily values.
    if (read != null &&
        (snapshot == null || read.activities.period.start == month.start)) {
      snapshot = read;
    }
    notifyListeners();
  }
}
