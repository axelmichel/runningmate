import 'package:runningmate_companion/mac/entry_store.dart';

/// Made-up training plans and sessions as Mac and iPhone exchange them.
Map<String, Object?> planOnMac({
  String name = 'Plan',
  String target = 'race',
  num? distance = 10,
  int? targetTime = 2700,
  required String start,
  int weeks = 8,
  double? vdot = 46,
  String? goal,
  bool archived = false,
  int created = 1,
}) => {
  'name': name,
  'target': target,
  'distance': distance,
  'targetTime': targetTime,
  'start': start,
  'weeks': weeks,
  'days': [1, 3, 6],
  'longDay': 6,
  'baseline': {'weeklyKm': 20.0, 'vdot': vdot},
  'goal': goal,
  'archived': archived,
  'created': created,
};

Map<String, Object?> sessionOnMac(
  String plan,
  String date, {
  int week = 0,
  String phase = 'base',
  String kind = 'easy',
  num distance = 5,
  (num fast, num slow)? pace = (720, 780),
  Map<String, Object?>? structure,
  bool skipped = false,
  Map<String, Object?>? activity,
  bool unlinked = false,
}) => {
  'plan': plan,
  'date': date,
  'week': week,
  'phase': phase,
  'kind': kind,
  'distance': distance,
  'pace': pace == null ? null : {'fast': pace.$1, 'slow': pace.$2},
  'structure': structure,
  'note': '',
  'edited': false,
  'skipped': skipped,
  'activity': activity,
  'unlinked': unlinked,
};

/// Stores a plan and its sessions, made for the ID of the plan, as if they were made here. Returns
/// that ID.
Future<String> storePlan(
  EntryStore entries,
  Map<String, Object?> plan,
  List<Map<String, Object?>> Function(String plan) sessions,
) async {
  final id = await entries.add(EntryKind.plans, plan);
  for (final session in sessions(id)) {
    await entries.add(EntryKind.sessions, session);
  }
  return id;
}
