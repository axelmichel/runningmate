import '../goals/goal_draft.dart';
import '../goals/goals.dart';
import '../goals/mac_names.dart';
import '../health/health_store.dart';
import '../mac/entry_store.dart';
import 'baseline.dart';
import 'generator.dart';
import 'matching.dart';
import 'plan.dart';
import 'training.dart';

/// A session as it is stored with the [plan] of this ID, not changed by hand yet.
Map<String, dynamic> newSession(SessionDraft session, {required String plan}) =>
    {
      'plan': plan,
      'date': storedDay(session.day),
      'week': session.week,
      'phase': session.phase.name,
      'kind': session.kind.name,
      'distance': session.kilometers,
      'pace': storedPace(session.pace),
      'structure': storedStructure(session.structure),
      'note': '',
      'edited': false,
      'skipped': false,
      'activity': null,
      'unlinked': false,
    };

Map<String, double>? storedPace(PaceRange? pace) => switch (pace) {
  (:final fast, :final slow) => {'fast': fast, 'slow': slow},
  null => null,
};

Map<String, int>? storedStructure(Structure? structure) => switch (structure) {
  (:final reps, :final metres, :final seconds, :final rest) => {
    'reps': reps,
    'metres': ?metres,
    'seconds': ?seconds,
    'rest': rest,
  },
  null => null,
};

/// A plan that is not stored yet: what [input] gives from the [baseline] on.
class NewPlan {
  NewPlan(this.baseline, this.input) : preview = generate(baseline, input);

  final Baseline baseline;

  /// Without any gaps.
  final PlanInput input;
  final PlanPreview preview;

  /// Whether it starts with more than the km a week the distance usually builds on, as the user ran that
  /// much before the last weeks.
  bool get buildsOnEarlierRuns =>
      startOf(baseline) > rulesOf(input.target, input.kilometers ?? 0).needed;

  /// The plan as it stands once it is stored, before any run.
  late final PlanProgress progress = PlanProgress.of(
    TrainingPlan.tryParse(_entry(_plan(name: '-', created: 0)))!,
    [
      for (final session in preview.sessions)
        TrainingSession.tryParse(_entry(newSession(session, plan: '')))!,
    ],
    const [],
    readAt: null,
    linked: const {},
    today: input.start,
    zoneTwo: null,
  );

  static Entry _entry(Map<String, dynamic> value) =>
      (id: '', changed: 0, value: value);

  GoalDraft get _goalDraft {
    final draft = GoalDraft(today: input.start)
      ..metric = GoalMetric.distance
      ..sport = GoalSport.running
      ..end = preview.end;
    if (input.target == TrainingTarget.race) {
      return draft
        ..target = input.kilometers
        ..perActivity = true
        ..maxDuration = input.targetSeconds
        ..span = GoalSpan.open;
    }
    final perWeek = progress.plannedKilometers / input.weeks;
    return draft
      ..target = perWeek.round().clamp(1, double.infinity).toDouble()
      ..span = GoalSpan.week;
  }

  /// The goal that can be made along with it: the race in one run by its day, or the km of an average
  /// week every week.
  late final Goal goal = _goalDraft.goal!;

  Map<String, dynamic> _plan({
    required String name,
    required int created,
    String? goal,
  }) => {
    'name': name,
    'target': input.target.name,
    'distance': input.kilometers,
    'targetTime': input.targetSeconds,
    'start': storedDay(input.start),
    'weeks': input.weeks,
    'days': input.days,
    'longDay': input.longDay,
    'baseline': baseline.toJson(),
    'goal': goal,
    'archived': false,
    'created': created,
  };

  /// What to store under the ID [plan], each after what it refers to. Plan and goal are named after the
  /// target, as the desktop app does it in [language].
  List<NewEntry> entries(
    String plan, {
    required bool withGoal,
    required String language,
    required DateTime now,
  }) {
    final name = macPlanName(
      input.target,
      input.kilometers,
      input.targetSeconds,
      language,
    );
    final goal = withGoal ? EntryStore.newId() : null;
    return [
      if (goal != null)
        (
          EntryKind.goals,
          goal,
          {..._goalDraft.toStore(language, now)!, 'name': name},
        ),
      (
        EntryKind.plans,
        plan,
        _plan(name: name, created: HealthStore.seconds(now), goal: goal),
      ),
      for (final session in preview.sessions)
        (
          EntryKind.sessions,
          EntryStore.newId(),
          newSession(session, plan: plan),
        ),
    ];
  }
}
