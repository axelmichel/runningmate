/// Training plans and their sessions as the user has them on iPhone and Mac.
library;

import '../health/model.dart';
import '../health/period.dart';
import '../mac/entry_store.dart';
import 'matching.dart';
import 'paces.dart';

enum TrainingTarget { race, shape, fitness }

enum Phase { base, build, peak, taper, recovery }

T? _named<T extends Enum>(List<T> values, Object? name) =>
    values.where((value) => value.name == name).firstOrNull;

/// The day of `2026-12-24`, null for anything else.
DateTime? _day(Object? value) {
  if (value is! String || !RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(value)) {
    return null;
  }
  final day = DateTime.tryParse(value);
  // It takes February 30 for March 2.
  return day == null || storedDay(day) != value ? null : dayOf(day);
}

/// How a [day] is stored: `2026-12-24`.
String storedDay(DateTime day) => day.toIso8601String().substring(0, 10);

/// How a session names the run that is linked by hand.
Map<String, String> linkTo(Origin run) => {'source': run.source, 'id': run.id};

double? _above0(Object? value) => switch (value) {
  final num value when value > 0 && value.isFinite => value.toDouble(),
  _ => null,
};

class TrainingPlan {
  const TrainingPlan._({
    required this.id,
    required this.value,
    required this.name,
    required this.target,
    required this.kilometers,
    required this.targetTime,
    required this.start,
    required this.weeks,
    required this.vo2max,
    required this.isArchived,
    required this.created,
  });

  /// Null for one this version cannot use: it stays stored and is exchanged as it is.
  static TrainingPlan? tryParse(Entry entry) {
    final value = entry.value;
    final target = _named(TrainingTarget.values, value['target']);
    final start = _day(value['start']);
    if ((value['name'], value['weeks'])
        case (final String name, final int weeks)
        when target != null && start != null && weeks > 0 && weeks <= 52) {
      return TrainingPlan._(
        id: entry.id,
        value: value,
        name: name,
        target: target,
        kilometers: _above0(value['distance']),
        targetTime: _above0(value['targetTime']),
        start: start,
        weeks: weeks,
        vo2max: switch (value['baseline']) {
          {'vdot': final vdot} => _above0(vdot),
          _ => null,
        },
        isArchived: value['archived'] == true,
        created: switch (value['created']) {
          final int created => created,
          _ => 0,
        },
      );
    }
    return null;
  }

  final String id;

  /// As it is stored, with what this version does not use.
  final Map<String, dynamic> value;
  final String name;
  final TrainingTarget target;

  /// Of the race.
  final double? kilometers;

  /// The seconds aimed for in the race.
  final double? targetTime;

  /// The first day, local midnight.
  final DateTime start;
  final int weeks;

  /// Where the plan started from.
  final double? vo2max;
  final bool isArchived;

  /// Unix seconds.
  final int created;

  /// Newest first, as the desktop app goes through them: a run that two could take is that of the same
  /// one on both.
  static int newestFirst(TrainingPlan a, TrainingPlan b) {
    final byStart = b.start.compareTo(a.start);
    if (byStart != 0) return byStart;
    final byCreation = b.created.compareTo(a.created);
    return byCreation != 0 ? byCreation : a.id.compareTo(b.id);
  }

  /// The paces it was planned with, as `generator::generate` of the desktop app takes them: from what
  /// the runs or the target time say, whichever is slower. Null without either.
  Paces? get paces =>
      switch (trainingVo2max(vo2max, wantedVo2max(kilometers, targetTime))) {
        final value? => pacesOf(value),
        null => null,
      };

  /// Around the pace of the race; null if the plan is for none, or nothing says how fast.
  PaceRange? get racePace {
    final km = kilometers;
    if (target != TrainingTarget.race || km == null) return null;
    final pace = racePaceOf(km, targetTime, vo2max);
    return pace == null ? null : paceAround(pace, raceSpread);
  }
}

class TrainingSession {
  const TrainingSession._({
    required this.id,
    required this.value,
    required this.plan,
    required this.day,
    required this.week,
    required this.phase,
    required this.kind,
    required this.kilometers,
    required this.pace,
    required this.structure,
    required this.note,
    required this.isEdited,
    required this.isSkipped,
    required this.activityKey,
    required this.isUnlinked,
  });

  /// As [TrainingPlan.tryParse].
  static TrainingSession? tryParse(Entry entry) {
    final value = entry.value;
    final day = _day(value['date']);
    final phase = _named(Phase.values, value['phase']);
    final kind = _named(SessionKind.values, value['kind']);
    final kilometers = _above0(value['distance']);
    if ((value['plan'], value['week']) case (final String plan, final int week)
        when day != null &&
            phase != null &&
            kind != null &&
            kilometers != null) {
      return TrainingSession._(
        id: entry.id,
        value: value,
        plan: plan,
        day: day,
        week: week,
        phase: phase,
        kind: kind,
        kilometers: kilometers,
        pace: switch (value['pace']) {
          {'fast': final num fast, 'slow': final num slow}
              when fast > 0 && slow >= fast =>
            (fast: fast.toDouble(), slow: slow.toDouble()),
          _ => null,
        },
        structure: switch (value['structure']) {
          {'reps': final int reps, 'rest': final int rest} && final Map all => (
            reps: reps,
            metres: switch (all['metres']) {
              final int metres => metres,
              _ => null,
            },
            seconds: switch (all['seconds']) {
              final int seconds => seconds,
              _ => null,
            },
            rest: rest,
          ),
          _ => null,
        },
        note: switch (value['note']) {
          final String note => note,
          _ => '',
        },
        isEdited: value['edited'] == true,
        isSkipped: value['skipped'] == true,
        activityKey: switch (value['activity']) {
          {'source': final String source, 'id': final String id} => Origin(
            source,
            id,
          ).key,
          _ => null,
        },
        isUnlinked: value['unlinked'] == true,
      );
    }
    return null;
  }

  final String id;

  /// As [TrainingPlan.value].
  final Map<String, dynamic> value;

  /// The ID of its plan.
  final String plan;

  /// Local midnight.
  final DateTime day;

  /// Of the plan, from 0 on.
  final int week;
  final Phase phase;
  final SessionKind kind;
  final double kilometers;
  final PaceRange? pace;
  final Structure? structure;
  final String note;

  /// Changed by hand.
  final bool isEdited;
  final bool isSkipped;

  /// Under what the Mac has the run that was linked by hand.
  final String? activityKey;

  /// No run is matched automatically.
  final bool isUnlinked;

  /// Whether it stays as it is when its plan is adapted: the user decided something about it.
  bool get isKept => isEdited || isSkipped || activityKey != null || isUnlinked;

  /// By day, those of one day by the ID that is the same on the Mac: the first takes its run first.
  static int inOrder(TrainingSession a, TrainingSession b) {
    final byDay = a.day.compareTo(b.day);
    return byDay != 0 ? byDay : a.id.compareTo(b.id);
  }
}
