import 'dart:async';

import 'package:flutter/foundation.dart';

import '../health/health_controller.dart';
import '../health/health_store.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../health/same_recording.dart';
import '../health/summary_reader.dart';
import '../health/values.dart';
import '../mac/entry_store.dart';
import '../mac/mac_store.dart';
import 'goals.dart';

/// The goals of the user and what counts for them: the activities as the paired Mac has them, so that
/// both show the same, else those of the iPhone; and always the steps of the iPhone.
class GoalsController extends ChangeNotifier {
  GoalsController(
    this._health,
    HealthStore store, {
    required this._isPaired,
    required this._onEdited,
  }) : _entries = EntryStore(store),
       _macStore = MacStore(store) {
    _health.addListener(_readClimbs);
  }

  final HealthController _health;
  final EntryStore _entries;
  final MacStore _macStore;
  final bool Function() _isPaired;

  /// Called after the user changed something, to tell the Mac.
  final VoidCallback _onEdited;

  static const _kind = EntryKind.goals;

  List<Goal> _all = const [];
  MacGoals? _mac;

  /// Whether the Mac of the last exchange keeps the goals, too: its app is new enough.
  bool _isMatched = false;

  /// Every goal this version can use, in the order in which they came, without the archived ones.
  List<Goal> get goals => [
    for (final goal in _all)
      if (!goal.isArchived) goal,
  ];
  List<Goal> get archived => [
    for (final goal in _all)
      if (goal.isArchived) goal,
  ];

  /// Whether goals are kept on a paired Mac, too.
  bool get isShared => _isPaired() && _isMatched;

  /// Whether the paired Mac has everything that was changed here.
  bool get isTold => _isTold;
  bool _isTold = true;

  /// Reads the goals that are stored, and what the Mac counts for them. The climbs come later, see
  /// [climbsRead]: routes of a whole year can take minutes.
  Future<void> load() async {
    final entries = await _entries.all(_kind);
    final mac = await _macStore.goals();
    _isMatched = await _entries.isMatched(_kind);
    _mac = mac;
    _isTold = await _entries.untold(_kind) == 0;
    _all = [
      // An older app on the Mac only has them there.
      if (_isPaired() && !_isMatched)
        for (final goal in mac?.goals ?? const <Map<String, dynamic>>[])
          if (!entries.any((own) => _kind.isSame(own.value, goal)))
            ?Goal.tryParse(goal),
      for (final entry in entries) ?Goal.tryParse(entry.value, id: entry.id),
    ];
    _numbers = null;
    notifyListeners();
    unawaited(_readClimbs());
  }

  /// Stores [value] as a new goal, or in the place of [goal].
  Future<void> save(Map<String, dynamic> value, {Goal? goal}) => _edit(
    () => switch (goal?.id) {
      final id? => _entries.change(_kind, id, value),
      null => _entries.add(_kind, value),
    },
  );

  /// Takes an archived goal back.
  Future<void> restore(Goal goal) =>
      save({...goal.value, 'archived': false}, goal: goal);

  Future<void> delete(Goal goal) =>
      _edit(() => _entries.delete(_kind, goal.id!));

  Future<void> _edit(Future<void> Function() change) async {
    await change();
    await load();
    _onEdited();
  }

  /// Whether the numbers of the Mac count. Until they are there, those of the iPhone do.
  MacGoals? get _counting =>
      _isPaired() && (_mac?.hasCounted ?? false) ? _mac : null;

  /// How the goals stand at [now], without the archived ones.
  List<GoalProgress> progress(DateTime now) => _progress(goals, now);

  List<GoalProgress> _progress(List<Goal> goals, DateTime now) {
    if (goals.isEmpty) return const [];
    final numbers = _count();
    return [for (final goal in goals) GoalProgress(goal, numbers, now)];
  }

  List<GoalProgress> archivedProgress(DateTime now) => _progress(archived, now);

  /// The first day that counts for a goal for [metric], also an archived one; null without any.
  DateTime? firstDayOf(GoalMetric metric) {
    final days = [
      for (final goal in _all)
        if (goal.metric == metric) goal.firstDay,
    ];
    return days.isEmpty ? null : days.reduce((a, b) => a.isBefore(b) ? a : b);
  }

  /// The goals each activity reached, by its id. Archived ones keep their stars.
  Map<String, List<Goal>> stars(DateTime now) {
    final stars = <String, List<Goal>>{};
    for (final progress in _progress(_all, now)) {
      for (final activity in progress.hits) {
        stars.putIfAbsent(activity, () => []).add(progress.goal);
      }
    }
    return stars;
  }

  /// Whether all that counts for [goal] in [period] was read. Before that it would look missed.
  bool isKnown(Goal goal, Period period) => goal.metric == GoalMetric.steps
      ? _health.hasValuesOf(period)
      : _counting != null ||
            _health.hasActivitiesSince(period.start) &&
                (goal.metric != GoalMetric.elevation ||
                    _hasClimbs(goal, period));

  bool _hasClimbs(Goal goal, Period period) => _health.allActivities.every(
    (activity) =>
        !period.contains(activity.start) ||
        activity.start.isBefore(goal.firstDay) ||
        _climbs.containsKey(activity.id),
  );

  /// What was counted last, and from what.
  ({
    List<Workout> activities,
    Object history,
    MacGoals? mac,
    GoalNumbers numbers,
  })?
  _numbers;

  GoalNumbers _count() {
    final activities = _health.allActivities;
    final history = _health.history;
    final mac = _counting;
    if (_numbers case final last?
        when identical(last.activities, activities) &&
            identical(last.history, history) &&
            identical(last.mac, mac)) {
      return last.numbers;
    }
    final own = [...activities]..sort((a, b) => a.start.compareTo(b.start));
    final numbers = GoalNumbers(
      activities: mac == null
          ? [for (final activity in own) _ownNumbers(activity)]
          : _onIphone(mac.activities, own),
      steps: history.steps,
    );
    _numbers = (
      activities: activities,
      history: history,
      mac: mac,
      numbers: numbers,
    );
    return numbers;
  }

  GoalActivity _ownNumbers(Workout activity) => (
    sport: switch (sportFamily(activity.sport)) {
      SportFamily.running => GoalSport.running,
      SportFamily.walking => GoalSport.walking,
      SportFamily.cycling => GoalSport.cycling,
      SportFamily.other => GoalSport.all,
    },
    start: activity.start,
    kilometers: (activity.distanceMeters ?? 0) / 1000,
    seconds: activity.end.difference(activity.start).inSeconds,
    climbed: _climbs[activity.id] ?? 0,
    id: activity.id,
  );

  /// The activities [onMac] with the ids of those among [own] that are the same: the ones that start
  /// closest to them, as the Mac can begin at the first point with a position. Both oldest first.
  static List<GoalActivity> _onIphone(
    List<GoalActivity> onMac,
    List<Workout> own,
  ) {
    var next = 0;
    String? closest(DateTime start) {
      while (next < own.length && own[next].start.isBefore(start)) {
        next++;
      }
      final near =
          [if (next > 0) own[next - 1], if (next < own.length) own[next]]..sort(
            (a, b) => a.start
                .difference(start)
                .abs()
                .compareTo(b.start.difference(start).abs()),
          );
      final found = near.firstOrNull;
      return found != null && startsMatch(found.start, start) ? found.id : null;
    }

    return [
      for (final activity in onMac)
        (
          sport: activity.sport,
          start: activity.start,
          kilometers: activity.kilometers,
          seconds: activity.seconds,
          climbed: activity.climbed,
          id: closest(activity.start),
        ),
    ];
  }

  /// The metres climbed in each activity that counts for a goal, by its id. They are calculated from
  /// the route, which is only read for this if there is such a goal and no Mac that has them.
  Map<String, double> _climbs = const {};

  /// What [_climbs] were last read for; null if they are not needed.
  (List<Workout>, DateTime)? _climbsOf;

  /// How far reading the routes for the climbs is; null if none is read for them.
  ValueListenable<SummariesRead?> get climbsRead => _climbsRead;
  final _climbsRead = ValueNotifier<SummariesRead?>(null);
  bool _isDisposed = false;

  Future<void> _readClimbs() async {
    final from = firstDayOf(GoalMetric.elevation);
    if (from == null || _counting != null) {
      // Ends a running read, too.
      _climbsOf = null;
      _climbsRead.value = null;
      return;
    }
    final wanted = (_health.allActivities, from);
    if (_climbsOf == wanted) return;
    _climbsOf = wanted;
    bool isWanted() => !_isDisposed && _climbsOf == wanted;
    try {
      final found = await _health.summaries(
        from: from,
        upTo: _health.now(),
        goOn: isWanted,
        onRead: (read) {
          if (isWanted()) _climbsRead.value = read;
        },
      );
      if (!isWanted()) return;
      _climbs = {
        for (final (:activity, :summary) in found) activity.id: summary.climbed,
      };
      _numbers = null;
      _climbsRead.value = null;
      notifyListeners();
    } on Exception {
      if (!isWanted()) return;
      // Tried again with the next read of Apple Health.
      _climbsOf = null;
      _climbsRead.value = null;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _health.removeListener(_readClimbs);
    _climbsRead.dispose();
    super.dispose();
  }
}
