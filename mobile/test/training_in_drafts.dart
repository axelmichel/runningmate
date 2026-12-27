import 'dart:async';

import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/profile_store.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'made_up_plans.dart';

typedef AddEntry = FutureOr<String> Function(
  EntryKind kind,
  Map<String, Object?> value,
);

/// Stores the plans on the iPhone, as if they were made there.
AddEntry onIPhone(HealthStore store) =>
    (kind, value) => EntryStore(store).add(kind, {...value});

/// Sets them on the Mac.
AddEntry onMac(FakeMac mac) =>
    (kind, value) => mac.setEntry(kind, value);

/// The upper bound of zone 2 of the drafts, 129.
Future<void> zonesInDrafts(HealthStore store) => ProfileStore(store).save(
  Profile(
    today: DateTime(2026, 12, 24),
    entered: const {Detail.maximumHeartRate: 184},
  ),
);

const _easy = (335, 370);
const _threshold = (278, 286);

/// The running plan of the drafts, matched by the runs of December in `golden_test.dart`.
Future<void> addTenKilometers(
  AddEntry add, {
  String name = '10 km in 45:00',
}) async {
  final plan = await add(
    EntryKind.plans,
    planOnMac(name: name, start: '2026-11-30', vdot: 44.8),
  );
  for (final (week, phase, sessions) in [
    (
      0,
      'base',
      [('12-01', 'easy', 5), ('12-03', 'easy', 6), ('12-06', 'long', 10)],
    ),
    (
      1,
      'base',
      [('12-08', 'easy', 5.5), ('12-10', 'easy', 6), ('12-13', 'long', 12)],
    ),
    (
      2,
      'base',
      [('12-15', 'easy', 7), ('12-18', 'easy', 8), ('12-20', 'long', 14)],
    ),
    (
      3,
      'build',
      [('12-22', 'easy', 5), ('12-24', 'easy', 6.5), ('12-27', 'long', 7.5)],
    ),
    (
      4,
      'build',
      [('12-29', 'easy', 7), ('12-31', 'tempo', 8), ('01-03', 'long', 15)],
    ),
    (
      5,
      'build',
      [('01-05', 'easy', 7), ('01-07', 'tempo', 8), ('01-10', 'long', 16)],
    ),
    (
      6,
      'peak',
      [('01-12', 'easy', 6), ('01-14', 'intervals', 7), ('01-17', 'long', 10)],
    ),
    (
      7,
      'taper',
      [('01-19', 'easy', 4), ('01-21', 'easy', 3), ('01-24', 'race', 10)],
    ),
  ]) {
    for (final (day, kind, distance) in sessions) {
      await add(
        EntryKind.sessions,
        sessionOnMac(
          plan,
          '${day.startsWith('01') ? 2027 : 2026}-$day',
          week: week,
          phase: phase,
          kind: kind,
          distance: distance,
          pace: switch (kind) {
            'tempo' => _threshold,
            'intervals' => (255, 263),
            'race' => (267, 273),
            _ => _easy,
          },
          structure: switch (kind) {
            'tempo' => {'reps': 2, 'seconds': 600, 'rest': 120},
            'intervals' => {'reps': 5, 'metres': 800, 'rest': 120},
            _ => null,
          },
        ),
      );
    }
  }
}

/// The plan of the drafts that is still ahead, the one that ended and an archived one.
Future<void> addOtherPlans(
  AddEntry add, {
  (String, String, String) names = (
    'Halbmarathon',
    'In Form kommen',
    'Frühjahr',
  ),
}) async {
  Future<void> evenly(
    Map<String, Object?> plan,
    DateTime start,
    List<(String phase, int weeks)> phases,
    List<(int day, String kind, num distance)> sessions, {
    bool hasRace = false,
  }) async {
    final id = await add(EntryKind.plans, plan);
    final byWeek = [
      for (final (phase, weeks) in phases) ...List.filled(weeks, phase),
    ];
    for (final (week, phase) in byWeek.indexed) {
      for (final (day, kind, distance) in sessions) {
        final date = DateTime(
          start.year,
          start.month,
          start.day + 7 * week + day,
        );
        final isRace = hasRace && week == byWeek.length - 1 && day == 6;
        await add(
          EntryKind.sessions,
          sessionOnMac(
            id,
            date.toIso8601String().substring(0, 10),
            week: week,
            phase: phase,
            kind: isRace ? 'race' : kind,
            distance: isRace ? 21.1 : distance,
            pace: _easy,
          ),
        );
      }
    }
  }

  await evenly(
    planOnMac(
      name: names.$1,
      distance: 21.1,
      targetTime: null,
      start: '2027-02-01',
      weeks: 12,
    ),
    DateTime(2027, 2),
    [('base', 4), ('build', 4), ('peak', 2), ('taper', 2)],
    [(1, 'easy', 6), (3, 'tempo', 8), (6, 'long', 12)],
    hasRace: true,
  );
  for (final (name, start, archived) in [
    (names.$2, DateTime(2026, 8, 31), false),
    (names.$3, DateTime(2026, 3, 2), true),
  ]) {
    await evenly(
      planOnMac(
        name: name,
        target: 'shape',
        distance: null,
        targetTime: null,
        start: start.toIso8601String().substring(0, 10),
        archived: archived,
      ),
      start,
      [('build', 3), ('recovery', 1), ('build', 3), ('recovery', 1)],
      [(1, 'easy', 6), (3, 'easy', 5.5), (6, 'long', 8)],
    );
  }
}

/// The runs for the plan that ended: two are missing, and three were too short.
List<Workout> get runsOfAutumn {
  final start = DateTime(2026, 8, 31, 7);
  return [
    for (var week = 0; week < 8; week++)
      for (final (day, meters) in [(1, 6200), (3, 5600), (6, 8300)])
        if ((week, day) != (2, 3) && (week, day) != (5, 1))
          () {
            final run = week > 4 && day == 3 ? 4000 : meters;
            return workout(
              'autumn $week $day',
              DateTime(start.year, start.month, start.day + 7 * week + day, 7),
              distanceMeters: run,
              length: Duration(seconds: run * 345 ~/ 1000),
            );
          }(),
  ];
}
