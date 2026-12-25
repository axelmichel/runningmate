import 'package:flutter/foundation.dart';

import 'health_reader.dart';
import 'health_source.dart';
import 'health_store.dart';
import 'model.dart';
import 'period.dart';

/// Shows what is stored, and reads from Apple Health what is new since.
class HealthController extends ChangeNotifier {
  HealthController(this._source, this._store, {this.now = DateTime.now});

  final HealthSource _source;
  final HealthStore _store;
  final DateTime Function() now;

  Future<void>? _running;
  bool _again = false;

  /// What is stored; nothing of it before [_open].
  bool _opened = false;
  ReadSoFar _soFar = (
    readAt: null,
    activitiesReadAt: null,
    activitiesFrom: null,
  );
  List<Workout> _activities = const [];
  Map<DateTime, DailyValues> _days = const {};

  /// The ids of the activities added since the app was last opened.
  Set<String> get newIds => _newIds;
  Set<String> _newIds = const {};

  /// When Apple Health was last read.
  DateTime? get readAt => _soFar.readAt;

  /// How often it was read, or activities were exchanged with the Mac, since the app started. After
  /// each time, what was not found before can be there.
  int get reads => _reads;
  int _reads = 0;

  /// Why the last read failed, null if it succeeded or waits for the iPhone to be unlocked.
  Exception? get error => _error;
  Exception? _error;

  /// Whether the last read ended because the iPhone was locked. It goes on when the app is shown.
  bool get isWaiting => _waiting;
  bool _waiting = false;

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

  /// The activities of [period]; null as long as not all of it was read, or if it began after the
  /// last read and none is known.
  PeriodActivities? activitiesIn(Period period) {
    final from = _soFar.activitiesFrom;
    final readAt = _soFar.readAt;
    if (from == null || readAt == null || period.start.isBefore(from)) {
      return null;
    }
    final found = PeriodActivities(period, _activities);
    return found.activities.isEmpty && period.start.isAfter(readAt)
        ? null
        : found;
  }

  /// Those of the day, week or month shown.
  PeriodActivities? get activities => activitiesIn(period);

  /// The values of the recent days, newest first; null as long as none of them was read.
  List<DailyValues>? get days {
    final first = firstRecentDay(_today);
    final readAt = _soFar.readAt;
    if (readAt == null || readAt.isBefore(first)) return null;
    return [
      for (var i = 0; i < recentDays; i++)
        if (DateTime(_today.year, _today.month, _today.day - i) case final day)
          _days[day] ?? DailyValues(day: day),
    ];
  }

  /// How far the first read of all activities is: the first day that is stored, and its share.
  /// Null before it began, once it is done and after it failed.
  ({DateTime from, double share})? get firstRead {
    final from = _soFar.activitiesFrom;
    return from == null || allRead(_soFar) || _error != null
        ? null
        : (from: from, share: shareRead(from, now()));
  }

  /// Shows another [view], another [day] or both. There is nothing after today: a later day stands
  /// for today. Apple Health is not read for it, unless it only began after the last read.
  void show({PeriodKind? view, DateTime? day}) {
    _today = dayOf(now());
    final wanted = dayOf(day ?? date);
    _view = view ?? _view;
    _chosen = wanted.isBefore(_today) ? wanted : null;
    notifyListeners();
    if (activities == null && _error == null && _running == null) refresh();
  }

  /// Shows the week or month [steps] after the shown one, or before it if negative: its last day.
  void turn(int steps) {
    final start = period.start;
    final next = _view == PeriodKind.month
        ? DateTime(start.year, start.month + steps)
        : DateTime(start.year, start.month, start.day + 7 * steps);
    show(day: Period.of(_view, next).lastDay);
  }

  /// The app is shown, after a start or from the background: shows what is stored, then reads.
  Future<void> comeBack() async {
    try {
      await _open();
      await _store.show(now(), allRead: allRead(_soFar));
      _newIds = await _store.newIds();
      notifyListeners();
    } on Exception {
      // The read says why, as it needs the store too.
    }
    await refresh();
  }

  /// The app goes to the background.
  Future<void> leave() async {
    try {
      await _store.leave(now());
    } on Exception {
      // The return counts as an opening then.
    }
  }

  Future<void> _open() async {
    if (_opened) return;
    _soFar = await _store.readSoFar();
    _activities = await _store.activities();
    _days = await _store.days(firstRecentDay(_today));
    _opened = true;
  }

  /// Asks for access and reads what is new, and the rest of the first read if that is not done.
  /// A call during a read makes it read once more afterwards: access can have been granted since
  /// it began.
  Future<void> refresh() {
    _moveOn();
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _readUntilCurrent();
  }

  /// Shows what is stored now, after the exchange with the Mac.
  Future<void> reload() async {
    await _running;
    await _open();
    _activities = await _store.activities();
    await _update();
    _reads++;
    notifyListeners();
  }

  /// Follows the clock to a new day, week or month, also if an earlier day of the week or month
  /// that ended had been turned to.
  void _moveOn() {
    final today = dayOf(now());
    if (_today == today) return;
    if (period.contains(_today) && !period.contains(today)) _chosen = null;
    _today = today;
    notifyListeners();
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
      await _open();
      await _source.requestAccess();
      final at = now();
      await refreshDays(_source, _store, at);
      final from = await refreshActivities(_source, _store, at);
      _days = await _store.days(firstRecentDay(dayOf(at)));
      _activities = await _store.activities();
      await _update();
      _error = null;
      _waiting = false;
      _reads++;
      notifyListeners();
      // Another read begins with what is new, and then goes on with this.
      while (from != null && !_again) {
        final read = await readEarlier(_source, _store);
        if (read == null) break;
        _activities = [
          ..._activities,
          ...await _store.activities(read.from, read.to),
        ];
        await _update();
        notifyListeners();
      }
    } on Exception catch (failure) {
      // If another read follows, that one says whether it worked.
      if (_again) return;
      _waiting = failure is HealthLocked;
      _error = _waiting ? null : failure;
      notifyListeners();
    }
  }

  Future<void> _update() async {
    _soFar = await _store.readSoFar();
    _newIds = await _store.newIds();
  }

  /// The route of [activity] alone, for its preview.
  Future<List<RoutePoint>> route(Workout activity) =>
      readRoute(_source, _store, activity);

  /// [activity] with route and heart rate.
  Future<Workout> details(Workout activity) =>
      readDetails(_source, _store, activity);
}
