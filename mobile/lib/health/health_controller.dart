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

  /// The month to show, null for the current one, which changes with time.
  DateTime? _month;

  Period get month => Period.month(_month ?? now());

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
    final next = DateTime(shown.year, shown.month + months);
    _month = next.isBefore(Period.month(now()).start) ? next : null;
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
    try {
      await source.requestAccess();
      snapshot = await readSnapshot(source, now(), month);
      error = null;
    } on Exception catch (failure) {
      error = failure;
    }
    notifyListeners();
  }
}
