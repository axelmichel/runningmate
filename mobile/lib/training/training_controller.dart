import 'dart:async';

import 'package:flutter/foundation.dart';

import '../health/health_controller.dart';
import '../health/health_store.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../health/splits.dart';
import '../health/summary_reader.dart';
import '../health/values.dart';
import '../mac/entry_store.dart';
import '../mac/mac_store.dart';
import '../profile/profile_controller.dart';
import 'adapted_plan.dart';
import 'baseline.dart';
import 'matching.dart';
import 'new_plan.dart';
import 'plan.dart';
import 'session_form.dart';
import 'training.dart';

/// The training plans of the user, matched with the runs on this iPhone. With the same runs the Mac
/// comes to the same.
class TrainingController extends ChangeNotifier {
  TrainingController(
    this._health,
    this._profile,
    HealthStore store, {
    required this._isPaired,
    required this._onGoalAdded,
    required this._onEdited,
  }) : _store = store,
       _entries = EntryStore(store) {
    _health.addListener(_readRuns);
    _profile.addListener(notifyListeners);
  }

  final HealthController _health;
  final ProfileController _profile;
  final HealthStore _store;
  final EntryStore _entries;
  final bool Function() _isPaired;

  /// Called after a goal was stored along with a plan.
  final Future<void> Function() _onGoalAdded;

  /// Called after the user changed something, to tell the Mac.
  final VoidCallback _onEdited;

  static const _kinds = [EntryKind.plans, EntryKind.sessions];

  /// Newest first, with the archived ones.
  List<TrainingPlan> _plans = const [];

  /// By the ID of their plan. Those whose plan is not here are left out: it may still come.
  Map<String, List<TrainingSession>> _sessions = const {};

  bool _isMatched = false;

  /// Whether plans are kept on a paired Mac, too.
  bool get isShared => _isPaired() && _isMatched;

  /// Whether the paired Mac has everything that was changed here.
  bool get isTold => _isTold;
  bool _isTold = true;

  /// Reads what is stored. The runs come later, see [runsRead]: their routes can take a while.
  Future<void> load() async {
    final plans = await _entries.all(EntryKind.plans);
    final sessions = await _entries.all(EntryKind.sessions);
    var isMatched = true;
    var isTold = true;
    for (final kind in _kinds) {
      isMatched = isMatched && await _entries.isMatched(kind);
      isTold = isTold && await _entries.untold(kind) == 0;
    }
    _isMatched = isMatched;
    _isTold = isTold;
    _plans = [for (final entry in plans) ?TrainingPlan.tryParse(entry)]
      ..sort(TrainingPlan.newestFirst);
    final byPlan = {for (final plan in _plans) plan.id: <TrainingSession>[]};
    for (final entry in sessions) {
      if (TrainingSession.tryParse(entry) case final session?) {
        byPlan[session.plan]?.add(session);
      }
    }
    _sessions = byPlan;
    _changed();
    unawaited(_readRuns());
  }

  /// Stores a new plan with its sessions, and [withGoal] the goal that goes with it. Returns the ID of the
  /// plan.
  Future<String> create(
    NewPlan plan, {
    required bool withGoal,
    required String language,
  }) async {
    final id = EntryStore.newId();
    await _edit(() async {
      await _entries.addAll(
        plan.entries(
          id,
          withGoal: withGoal,
          language: language,
          now: _health.now(),
        ),
      );
      if (withGoal) await _onGoalAdded();
    });
    return id;
  }

  /// Hides a plan, with its sessions in the calendars.
  Future<void> archive(TrainingPlan plan) =>
      _changePlan(plan, const {'archived': true});

  /// Takes an archived plan back.
  Future<void> restore(TrainingPlan plan) =>
      _changePlan(plan, const {'archived': false});

  /// [name] must not be empty.
  Future<void> rename(TrainingPlan plan, String name) =>
      _changePlan(plan, {'name': name.trim()});

  Future<void> _changePlan(TrainingPlan plan, Map<String, Object?> fields) =>
      _edit(() => _entries.changeFields(EntryKind.plans, plan.id, fields));

  /// Plans the sessions from today on again, going on from [baseline]. Those the user changed, skipped
  /// or matched by hand stay.
  Future<void> adapt(TrainingPlan plan, Baseline baseline) => _edit(() async {
    final progress = progressOf(plan.id, _health.now());
    if (progress == null || !canAdapt(progress)) return;
    await storeAdapted(
      _entries,
      plan.id,
      adapted(progress, baseline),
      today: progress.today,
    );
  });

  /// Stores what is entered, if that changes anything.
  Future<void> saveSession(SessionForm form) async {
    final session = form.before?.session;
    if (session == null) {
      return _edit(() => _entries.add(EntryKind.sessions, form.added));
    }
    if (form.changes.isNotEmpty) await _changeSession(session, form.changes);
  }

  /// Skips the session or takes that back, along with what else is entered.
  Future<void> skipSession(SessionForm form, {required bool isSkipped}) =>
      _changeSession(form.before!.session, form.skipping(isSkipped));

  Future<void> _changeSession(
    TrainingSession session,
    Map<String, Object?> fields,
  ) => _edit(
    () => _entries.changeFields(EntryKind.sessions, session.id, fields),
  );

  /// The runs stay.
  Future<void> deleteSession(TrainingSession session) =>
      _edit(() => _entries.delete(EntryKind.sessions, session.id));

  /// Takes the link by hand off sessions whose run was deleted since the Mac was paired. The Mac does
  /// the same, and would refuse them for ever.
  Future<void> dropLostLinks() async {
    final keys = {
      for (final entry in await _entries.all(EntryKind.sessions))
        entry.id: ?TrainingSession.tryParse(entry)?.activityKey,
    };
    if (keys.isEmpty) return;
    final lost = await MacStore.lost(await _store.database, {...keys.values});
    for (final MapEntry(key: session, value: run) in keys.entries) {
      if (!lost.contains(run)) continue;
      await _entries.changeFields(EntryKind.sessions, session, const {
        'activity': null,
      }, byUser: false);
    }
  }

  /// Deletes a plan with its sessions; runs and goals stay.
  Future<void> delete(TrainingPlan plan) =>
      _edit(() => _entries.delete(EntryKind.plans, plan.id));

  Future<void> _edit(Future<void> Function() change) async {
    await change();
    await load();
    _onEdited();
  }

  void _changed() {
    _progress = null;
    notifyListeners();
  }

  /// The plans in use as they stand at [now], newest first.
  List<PlanProgress> plans(DateTime now) => [
    for (final progress in _all(now))
      if (!progress.plan.isArchived) progress,
  ];

  List<PlanProgress> archived(DateTime now) => [
    for (final progress in _all(now))
      if (progress.plan.isArchived) progress,
  ];

  /// The plan with this ID, archived or not; null once it is gone.
  PlanProgress? progressOf(String plan, DateTime now) =>
      _all(now).where((progress) => progress.plan.id == plan).firstOrNull;

  /// The runs that can be chosen for the session of [form]; null while they are not known, or if there is
  /// nothing to choose.
  RunChoices? runsFor(SessionForm form) {
    final before = form.before;
    // A skipped session is matched with none.
    if (before == null || before.session.isSkipped) return null;
    final runs = _runs[before.plan.id]?.runs;
    if (runs == null) return null;
    final choices = RunChoices.of(form, runs, _linked);
    final isChosen = form.run.run != null || before.session.isUnlinked;
    return isChosen || choices.automatic != null || choices.others.isNotEmpty
        ? choices
        : null;
  }

  /// The upper bound of heart rate zone 2, which easy sessions are to stay below; null without zones.
  int? get zoneTwo => _profile.profile.zones?.upper[1];

  /// What was worked out last, and for what.
  (DateTime, int?, List<PlanProgress>)? _progress;

  List<PlanProgress> _all(DateTime now) {
    final today = dayOf(now);
    final zoneTwo = this.zoneTwo;
    if (_progress case (final day, final zone, final plans)
        when day == today && zone == zoneTwo) {
      return plans;
    }
    final plans = [
      for (final plan in _plans)
        PlanProgress.of(
          plan,
          _sessions[plan.id]!,
          _runs[plan.id]?.runs,
          readAt: _runs[plan.id]?.readAt,
          linked: _linked,
          today: today,
          zoneTwo: zoneTwo,
        ),
    ];
    _progress = (today, zoneTwo, plans);
    return plans;
  }

  /// The sessions of the plans in use that stand on a day of [period], in the order in which they were
  /// planned.
  List<SessionStatus> sessionsIn(Period period, DateTime now) => [
    for (final status in _inUse(now))
      if (period.contains(status.day)) status,
  ];

  /// The session the activity with this id did, if any; of two plans the one that planned it earlier.
  SessionStatus? sessionOf(String activity, DateTime now) =>
      _inUse(now).where((status) => status.run?.id == activity).firstOrNull;

  /// By the day they were planned for; of one day those of the newest plan first.
  List<SessionStatus> _inUse(DateTime now) {
    final all = [for (final plan in plans(now)) ...plan.sessions];
    final sorted = [...all.indexed]
      ..sort((a, b) {
        final byDay = a.$2.session.day.compareTo(b.$2.session.day);
        return byDay != 0 ? byDay : a.$1.compareTo(b.$1);
      });
    return [for (final (_, status) in sorted) status];
  }

  /// The runs that can have done the sessions of a plan, oldest first, by its ID; none for a plan whose
  /// runs are not all known. With the last read of Apple Health before they were worked out.
  Map<String, ({List<MatchedRun> runs, DateTime? readAt})> _runs = const {};

  /// The ids of the runs that were linked by hand, by the key the Mac has them under.
  Map<String, String> _linked = const {};

  /// What the runs were last read for.
  (List<Workout>, DateTime?, Map<String, List<TrainingSession>>)? _runsOf;

  /// How far reading the runs is; null if none is read.
  ValueListenable<SummariesRead?> get runsRead => _runsRead;
  final _runsRead = ValueNotifier<SummariesRead?>(null);
  bool _isDisposed = false;

  /// What was found last stays until it is known better, so that nothing flickers.
  Future<void> _readRuns() async {
    final readAt = _health.readAt;
    final wanted = (_health.allActivities, readAt, _sessions);
    if (_runsOf == wanted) return;
    _runsOf = wanted;
    bool isWanted() => !_isDisposed && _runsOf == wanted;
    final sessions = _sessions;
    final plans = [
      // Those that are shown first.
      ..._plans.where((plan) => !plan.isArchived),
      ..._plans.where((plan) => plan.isArchived),
    ];
    try {
      final linked = await MacStore.activitiesOf(await _store.database, {
        for (final ofPlan in sessions.values)
          for (final session in ofPlan) ?session.activityKey,
      });
      if (!isWanted()) return;
      _linked = linked;
      _runs = {for (final plan in plans) plan.id: ?_runs[plan.id]};
      for (final plan in plans) {
        final runs = await _runsFor(plan, sessions[plan.id]!, linked, isWanted);
        if (!isWanted()) return;
        _runs = {..._runs}..remove(plan.id);
        if (runs != null) _runs[plan.id] = (runs: runs, readAt: readAt);
        _changed();
      }
      _runsRead.value = null;
    } on Exception {
      if (!isWanted()) return;
      // Tried again with the next read of Apple Health, that makes a new list.
      _runsRead.value = null;
    }
  }

  /// Null while not all activities of the time are known.
  Future<List<MatchedRun>?> _runsFor(
    TrainingPlan plan,
    List<TrainingSession> sessions,
    Map<String, String> linked,
    bool Function() isWanted,
  ) async {
    if (sessions.isEmpty) return const [];
    // Sessions can be moved to any day of the plan.
    final days = [
      plan.start,
      daysAfter(plan.start, 7 * plan.weeks - 1),
      for (final session in sessions) session.day,
    ]..sort();
    // One linked by hand may be further off than a day.
    final from = daysAfter(days.first, -linkDays);
    final to = daysAfter(days.last, linkDays + 1);
    if (!_health.hasActivitiesSince(from)) return null;
    final byHand = {
      for (final session in sessions) linked[session.activityKey],
    };
    final found = await _health.summariesOf(
      [
        for (final activity in _health.allActivities)
          if (familyOnMac(activity.sport) == SportFamily.running &&
              (!activity.start.isBefore(from) && activity.start.isBefore(to) ||
                  byHand.contains(activity.id)))
            activity,
      ],
      goOn: isWanted,
      onRead: (read) {
        if (isWanted()) _runsRead.value = read;
      },
    );
    // As the desktop app lists them.
    found.sort((a, b) => a.activity.start.compareTo(b.activity.start));
    return [for (final run in found) _runOf(run)];
  }

  /// With the numbers the desktop app has of it: along the route, else those of the activity.
  static MatchedRun _runOf(PastActivity run) {
    final (:activity, :summary) = run;
    final kilometers = kilometersOnMac(run);
    final seconds = summary.splits.isNotEmpty
        ? summary.movingSeconds
        : activity.duration.inSeconds;
    return MatchedRun(
      id: activity.id,
      day: dayOf(activity.start),
      kilometers: kilometers,
      pace: kilometers > 0 && seconds > 0 ? seconds / kilometers : null,
      bpm: summary.bpm > 0 ? summary.bpm.toDouble() : null,
      splits: summary.splits,
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    _health.removeListener(_readRuns);
    _profile.removeListener(notifyListeners);
    _runsRead.dispose();
    super.dispose();
  }
}
