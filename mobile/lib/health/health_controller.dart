import 'package:flutter/foundation.dart';

import 'daily.dart';
import 'day_reader.dart';
import 'health_reader.dart';
import 'health_source.dart';
import 'health_store.dart';
import 'model.dart';
import 'period.dart';
import 'summary_reader.dart';
import 'training_effect.dart';

/// Which day, week or month is shown of the activities or the daily values.
class ShownPeriod {
  ShownPeriod(this._kind, this._today);

  PeriodKind _kind;

  /// Today, as of the last read or the last change of what is shown.
  DateTime _today;

  /// Another day that was turned to; null for today, which moves on with the clock.
  DateTime? _chosen;

  PeriodKind get kind => _kind;

  /// The day that is shown, or one of the shown week or month.
  DateTime get date => _chosen ?? _today;

  Period get period => Period.of(_kind, date);

  /// The last day of the week or month [steps] after the shown one, or before it if negative.
  DateTime turned(int steps) {
    final start = period.start;
    final next = _kind == PeriodKind.month
        ? DateTime(start.year, start.month + steps)
        : DateTime(start.year, start.month, start.day + 7 * steps);
    return Period.of(_kind, next).lastDay;
  }

  /// There is nothing after [today]: a later [day] stands for today, unless something [isPlanned] on
  /// it.
  void _show(
    DateTime today, {
    PeriodKind? kind,
    DateTime? day,
    bool isPlanned = false,
  }) {
    _today = today;
    final wanted = dayOf(day ?? date);
    _kind = kind ?? _kind;
    _chosen = wanted.isBefore(today) || wanted.isAfter(today) && isPlanned
        ? wanted
        : null;
  }

  /// Follows the clock to a new day, week or month, also if an earlier day of the week or month
  /// that ended had been turned to.
  void _moveOn(DateTime today) {
    if (period.contains(_today) && !period.contains(today)) _chosen = null;
    if (_chosen == today) _chosen = null;
    _today = today;
  }
}

/// What is known of the access to Apple Health, which does not tell whether reading was denied.
enum HealthAccess {
  /// Nothing was found yet, and not everything was read.
  unknown,

  /// Something from it is stored, and nothing that was there before is gone.
  given,

  /// It answers with nothing: all was read and nothing found, or what was there before is not
  /// found any more.
  doubtful,

  /// Apple Health reports itself that there is none.
  denied,
}

/// Shows what is stored, and reads from Apple Health what is new since.
class HealthController extends ChangeNotifier {
  HealthController(
    this._source,
    this._store, {
    this.now = DateTime.now,
    this._providerApps = const {},
  });

  final HealthSource _source;
  final HealthStore _store;
  final DateTime Function() now;

  /// See [HealthStore.mergeActivities].
  final Map<String, String> _providerApps;
  late final _summaries = SummaryReader(_source, _store);

  Future<void>? _running;
  bool _again = false;

  /// Whether Apple Health is being read.
  bool get isReading => _running != null;

  /// What is stored; nothing of it before [_open].
  bool _opened = false;
  ReadSoFar _soFar = (
    readAt: null,
    activitiesReadAt: null,
    activitiesFrom: null,
  );
  List<Workout> _activities = const [];

  /// The daily values that are stored.
  DailyHistory get history => _history;
  DailyHistory _history = const DailyHistory({});
  DaysReadSoFar _daysSoFar = (readAt: null, from: const {});

  /// The kinds of daily values the last read found nothing of though there was something before.
  Set<HealthKind> _mayNotRead = const {};

  /// Whether the last read found none of the activities that are stored for its time.
  bool _activitiesGone = false;

  HealthAccess get access {
    if (_error is HealthAccessDenied) return HealthAccess.denied;
    if (_activitiesGone || _mayNotRead.isNotEmpty) return HealthAccess.doubtful;
    // Those only the Mac has say nothing about Apple Health, even if they were in it once.
    if (_activities.any(_wasInHealth) || !_history.isEmpty) {
      return HealthAccess.given;
    }
    // The daily values take fewer steps than the activities, so they are read by then, too.
    return allRead(_soFar) ? HealthAccess.doubtful : HealthAccess.unknown;
  }

  /// Whether Apple Health has it, maybe in another version than the one that is stored.
  static bool _wasInHealth(Workout activity) =>
      activity.inHealth ||
      activity.copies.any((copy) => copy.place == Origin.health);

  /// All that are stored, in any order.
  List<Workout> get allActivities => _activities;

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

  late final _shown = ShownPeriod(PeriodKind.month, dayOf(now()));

  /// What is shown of the daily values; they have their own day, week or month.
  late final shownValues = ShownPeriod(PeriodKind.day, dayOf(now()));

  /// Whether a day, a week or a month of the activities is shown.
  PeriodKind get view => _shown.kind;

  /// The day that is shown, or one of the shown week or month.
  DateTime get date => _shown.date;

  /// The day, week or month that is shown.
  Period get period => _shown.period;

  bool get isCurrent => period.contains(now());

  /// Whether [period] is neither the current one nor before it.
  bool get _isAhead => period.start.isAfter(now());

  /// Whether there is a week or month to turn to after the one shown: those ahead are only reached
  /// by a day with something planned.
  bool get hasNext => !isCurrent && !_isAhead;

  /// The activities of [period]; null as long as not all of it was read, or if it began after the
  /// last read and none is known. There are none yet in one that is still ahead.
  PeriodActivities? activitiesIn(Period period) {
    final from = _soFar.activitiesFrom;
    final readAt = _soFar.readAt;
    if (from == null || readAt == null || period.start.isBefore(from)) {
      return null;
    }
    final found = PeriodActivities(period, _activities);
    return found.activities.isEmpty &&
            period.start.isAfter(readAt) &&
            !period.start.isAfter(now())
        ? null
        : found;
  }

  /// Those of the day, week or month shown.
  PeriodActivities? get activities => activitiesIn(period);

  /// Whether the daily values of [period] were read: from its first day on, and not before it
  /// began.
  bool hasValuesOf(Period period) {
    if (valuesEndBefore(period)) return false;
    final from = _valuesFrom;
    return from == null ||
        !period.start.isBefore(from) ||
        // There is nothing before the last month that is read.
        daysLeftBefore(_daysSoFar, except: _mayNotRead) == null;
  }

  /// Whether [period] began after the daily values were last read, or they never were: those stored,
  /// if any, are older.
  bool valuesEndBefore(Period period) => switch (_daysSoFar.readAt) {
    final readAt? => period.start.isAfter(readAt),
    null => true,
  };

  /// From this day on the values of at least one kind are stored.
  DateTime? get _valuesFrom => _daysSoFar.from.isEmpty
      ? null
      : _daysSoFar.from.values.reduce((a, b) => b.isBefore(a) ? b : a);

  /// How far the first read of the daily values is, like [firstRead].
  ({DateTime from, double share})? get firstReadOfValues {
    final from = daysLeftBefore(_daysSoFar, except: _mayNotRead);
    return from == null || _error != null
        ? null
        : (from: from, share: shareRead(from, now()));
  }

  /// Changes whenever something was read or exchanged that the course of a day can depend on.
  int get changes => _changes;
  int _changes = 0;

  DayReader get _dayReader => DayReader(
    _source,
    _store,
    _history,
    _activities,
    activitiesFrom: _soFar.activitiesFrom,
    mayNotRead: _mayNotRead,
  );

  /// The course of [day]; what is not stored of it is read.
  Future<CourseOfDay> course(DateTime day) => _dayReader.course(day);

  /// Each day from [first] to [last], also those without any value; what is not stored is read.
  Future<List<WholeDay>> wholeDays(DateTime first, DateTime last) =>
      _dayReader.wholeDays(first, last);

  /// When there was training on [day]; null if no steps can be told to be training.
  List<TimeRange>? trainingOn(DateTime day) => _dayReader.trainingOn(day);

  /// The steps during activities on each day of [period] that has steps; none for a day they
  /// cannot be read for.
  Future<Map<DateTime, int>> trainingSteps(Period period) async {
    final reader = _dayReader;
    return {
      for (final day in period.days)
        if (reader.stepsOn(day) != null) day: ?await reader.trainingSteps(day),
    };
  }

  /// The kilometres run and walked per week of [days]; null as long as not all of these activities
  /// were read.
  List<({int from, int to, double kilometers})>? kilometersOf(
    List<DateTime> days,
  ) {
    final from = _soFar.activitiesFrom;
    return from == null || days.first.isBefore(from)
        ? null
        : kilometersPerWeek(days, _activities);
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
  /// for today, unless a training [isPlanned] on it. Apple Health is not read for it, unless it only
  /// began after the last read.
  void show({PeriodKind? view, DateTime? day, bool isPlanned = false}) {
    _shown._show(dayOf(now()), kind: view, day: day, isPlanned: isPlanned);
    notifyListeners();
    if (activities == null) _readMissing();
  }

  /// The same for the daily values.
  void showValues({PeriodKind? view, DateTime? day}) {
    shownValues._show(dayOf(now()), kind: view, day: day);
    notifyListeners();
    if (!hasValuesOf(shownValues.period)) _readMissing();
  }

  void _readMissing() {
    if (_error == null && _running == null) refresh();
  }

  /// Shows the week or month [steps] after the shown one, or before it if negative: its last day.
  void turn(int steps) => show(day: _shown.turned(steps));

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
    await _updateDays();
    _opened = true;
  }

  /// Adds what was read of earlier days.
  Future<void> _addDays(DateTime from, DateTime to) async {
    _daysSoFar = await _store.daysReadSoFar();
    final days = await _store.days(from, to);
    if (days.isEmpty) return;
    _history = _history.withDays(days);
    _changes++;
  }

  Future<void> _updateDays() async {
    _daysSoFar = await _store.daysReadSoFar();
    _history = DailyHistory(await _store.days(), readAt: _daysSoFar.readAt);
    _changes++;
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

  /// Shows what is stored now, after an exchange with the Mac or a provider.
  Future<void> reload() async {
    await _running;
    await _open();
    _activities = await _store.activities();
    await _update();
    _reads++;
    _changes++;
    notifyListeners();
  }

  /// Shows what the user just changed about an activity, also while something is read.
  Future<void> showEdited() async {
    await _open();
    _activities = await _store.activities();
    // So that the one on the screen is read again.
    _reads++;
    notifyListeners();
  }

  void _moveOn() {
    final today = dayOf(now());
    if (_shown._today == today && shownValues._today == today) return;
    _shown._moveOn(today);
    shownValues._moveOn(today);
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
      notifyListeners();
    }
  }

  Future<void> _read() async {
    try {
      await _open();
      await _source.requestAccess();
      final at = now();
      _mayNotRead = await refreshDays(_source, _store, at);
      final from = await refreshActivities(
        _source,
        _store,
        at,
        providerApps: _providerApps,
      );
      _activitiesGone = from == null;
      await _updateDays();
      _activities = await _store.activities();
      await _update();
      _error = null;
      _waiting = false;
      _reads++;
      notifyListeners();
      // Another read begins with what is new, and then goes on with this.
      var activitiesLeft = from != null;
      var daysLeft = true;
      while ((activitiesLeft || daysLeft) && !_again) {
        if (activitiesLeft) {
          final read = await readEarlier(
            _source,
            _store,
            providerApps: _providerApps,
          );
          activitiesLeft = read != null;
          if (read != null) {
            _activities = [
              ..._activities,
              ...await _store.activities(read.from, read.to),
            ];
            await _update();
            _changes++;
            notifyListeners();
          }
        }
        if (daysLeft) {
          final read = await readEarlierDays(
            _source,
            _store,
            _daysSoFar,
            except: _mayNotRead,
          );
          daysLeft = read != null;
          if (read != null) {
            await _addDays(read.from, read.to);
            notifyListeners();
          }
        }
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

  /// Whether all activities since [from] were read, or all there are if it is null.
  bool hasActivitiesSince(DateTime? from) =>
      allRead(_soFar) ||
      from != null && _soFar.activitiesFrom?.isAfter(from) == false;

  /// The summaries of the activities from [from], or the first one if it is null, up to one that
  /// starts at [upTo]. Those that are missing are read as long as [goOn] says so.
  Future<List<PastActivity>> summaries({
    required DateTime? from,
    required DateTime upTo,
    required bool Function() goOn,
    void Function(SummariesRead read)? onRead,
  }) => summariesOf(
    [
      for (final activity in _activities)
        if (!activity.start.isAfter(upTo) &&
            (from == null || !activity.start.isBefore(from)))
          activity,
    ],
    goOn: goOn,
    onRead: onRead,
  );

  /// The same for these [activities] alone.
  Future<List<PastActivity>> summariesOf(
    List<Workout> activities, {
    required bool Function() goOn,
    void Function(SummariesRead read)? onRead,
  }) => _summaries.read(
    activities,
    now: now(),
    reads: _reads,
    goOn: goOn,
    onRead: onRead,
  );

  /// The peak EPOC of each of [activities], whose route and heart rate were read (see [summaries]), by
  /// their id. Only those are calculated that are not stored for the heart rates of [basisOf]; it stops
  /// with those that are done when [goOn] says so.
  Future<Map<String, double?>> peakEpocs(
    Iterable<Workout> activities, {
    required HeartRateBasis Function(Workout activity) basisOf,
    required bool Function() goOn,
    void Function(SummariesRead read)? onRead,
  }) async {
    final stored = await _store.peakEpocs();
    final result = <String, double?>{};
    final missing = <(Workout, HeartRateBasis)>[];
    for (final activity in activities) {
      final basis = basisOf(activity);
      final known = stored[activity.id];
      if (known != null &&
          (known.resting, known.maximum) == (basis.resting, basis.maximum)) {
        result[activity.id] = known.peak;
      } else {
        missing.add((activity, basis));
      }
    }
    for (final (index, (activity, basis)) in missing.indexed) {
      if (!goOn()) break;
      result[activity.id] = await _store.calculatePeakEpoc(activity.id, basis);
      onRead?.call((from: activity.start, share: (index + 1) / missing.length));
    }
    return result;
  }

  /// The route of [activity] alone, for its preview.
  Future<List<RoutePoint>> route(Workout activity) =>
      readRoute(_source, _store, activity);

  /// [activity] with route and heart rate.
  Future<Workout> details(Workout activity) =>
      readDetails(_source, _store, activity);
}
