import 'dart:async';

import 'package:flutter/foundation.dart';

import 'health_reader.dart';
import 'health_source.dart';
import 'model.dart';
import 'new_activities.dart';
import 'period.dart';

/// Holds what was last read from Apple Health and reads it again on request.
class HealthController extends ChangeNotifier {
  HealthController(this.source, {this.now = DateTime.now});

  final HealthSource source;
  final DateTime Function() now;

  /// Which activities carry the "New" label.
  late final newActivities = NewActivities(source, now: now);
  Future<void>? _running;
  bool _again = false;

  /// Whether the next successful read also looks for new activities in all of Apple Health.
  bool _lookForNew = false;

  /// What the running read is for.
  late Period _reading;

  /// The last successful read; stays when a later one fails.
  HealthSnapshot? snapshot;

  /// Whether a day, a week or a month is shown.
  PeriodKind get view => _view;
  PeriodKind _view = PeriodKind.month;

  /// An earlier day that was turned to; null for today, which moves on with the clock.
  DateTime? _chosen;

  /// Today, as of the last read or the last change of what is shown.
  late DateTime _today = dayOf(now());

  /// The day that is shown, or one of the shown week or month.
  DateTime get date => _chosen ?? _today;

  /// The day, week or month that is shown.
  Period get period => Period.of(_view, date);

  bool get isCurrent => period.contains(now());

  /// What is read to show [date] in [view]: a day comes with its week, for the calendar strip.
  static Period _readFor(PeriodKind view, DateTime date) =>
      view == PeriodKind.month ? Period.month(date) : Period.week(date);

  /// The activities of the month shown, or of the week of the day or week shown; null until they
  /// are read.
  PeriodActivities? get activities {
    final read = snapshot?.activities;
    return read != null && read.period.sameAs(_readFor(_view, date))
        ? read
        : null;
  }

  /// Shows another [view], another [day] or both, and reads what is neither held nor being read
  /// for it; a failed read is tried again. There is nothing after today: a later day stands for
  /// today.
  void show({PeriodKind? view, DateTime? day}) {
    final before = _readFor(_view, date);
    // What is held does not count after a failure: it is read again, also when it is turned back to.
    final failed = error != null;
    _today = dayOf(now());
    final wanted = dayOf(day ?? date);
    _view = view ?? _view;
    _chosen = wanted.isBefore(_today) ? wanted : null;
    final needed = _readFor(_view, date);
    // Why the period before could not be read says nothing about this one.
    if (!needed.sameAs(before)) error = null;
    // A running read has the last word on what is held afterwards.
    final coming = _running != null
        ? _reading
        : failed
        ? null
        : snapshot?.activities.period;
    notifyListeners();
    if (coming == null || !coming.sameAs(needed)) _start();
  }

  /// Shows the week or month [steps] after the shown one, or before it if negative: its last day.
  void turn(int steps) {
    final start = period.start;
    final next = _view == PeriodKind.month
        ? DateTime(start.year, start.month + steps)
        : DateTime(start.year, start.month, start.day + 7 * steps);
    show(day: Period.of(_view, next).lastDay);
  }

  /// Tries a failed read again, for a tap that changes nothing of what is read, as on a day of
  /// the week or month shown. Does nothing while a read is running.
  void retry() {
    if (error != null && _running == null) _start();
  }

  /// Why the last read failed, null if it succeeded.
  Exception? error;

  /// Asks for access and reads, and looks for new activities: for when the app is opened or pulled
  /// down. A call during a read makes it read once more afterwards: access can have been granted
  /// since it began.
  Future<void> refresh() {
    _lookForNew = true;
    return _start();
  }

  Future<void> _start() {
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
    final shown = (_view, _chosen, _today);
    final today = dayOf(now());
    final kept = switch (_chosen) {
      final chosen? when !_leftBehind(chosen, today) => chosen,
      _ => null,
    };
    final period = _reading = _readFor(_view, kept ?? today);
    HealthSnapshot? read;
    try {
      await source.requestAccess();
      read = await readSnapshot(source, now(), period);
      error = null;
      unawaited(newActivities.see(read.activities.activities));
      // Not waited for: it takes all of Apple Health, and only marks what is shown.
      if (_lookForNew) {
        _lookForNew = false;
        unawaited(newActivities.read());
      }
    } on Exception catch (failure) {
      // If another read follows, that one says whether it worked: what is shown can have changed.
      if (!_again) error = failure;
    }
    // Only now, so that turning during the read starts from what is on the screen. What was
    // turned to meanwhile stays.
    if (shown == (_view, _chosen, _today)) {
      _today = today;
      _chosen = kept;
    }
    // A period that was turned away from must not take the place of what is held: the read that
    // follows is for the one on the screen. With nothing held yet, it has the daily values.
    if (read != null &&
        (snapshot == null ||
            read.activities.period.sameAs(_readFor(_view, date)))) {
      snapshot = read;
    }
    notifyListeners();
  }

  /// Whether the clock went past the week or month shown while it was the current one. It then
  /// moves on to the new one, although an earlier day of it had been turned to.
  bool _leftBehind(DateTime chosen, DateTime today) {
    final shown = Period.of(_view, chosen);
    return shown.contains(_today) && !shown.contains(today);
  }
}
