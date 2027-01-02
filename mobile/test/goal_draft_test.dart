import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/goals/goal_draft.dart';
import 'package:runningmate_companion/goals/goals.dart';

import 'fake_mac.dart';

/// What the user enters for a goal, and what becomes of it.
void main() {
  final today = DateTime(2030, 5, 23);
  GoalDraft empty() => GoalDraft(today: today);
  Map<String, dynamic> specOf(GoalDraft draft) =>
      draft.toStore('en', today)!['spec'] as Map<String, dynamic>;

  test('nothing is suggested, and what is missing is asked for in order', () {
    final draft = empty();
    expect((draft.metric, draft.target, draft.span), (null, null, null));
    expect((draft.gap, draft.toStore('en', today)), (GoalGap.metric, null));
    for (final metric in GoalMetric.values) {
      final draft = empty()..metric = metric;
      expect((draft.target, draft.span), (null, null));
      expect(draft.gap, GoalGap.target);
      draft.target = 3;
      expect(draft.gap, GoalGap.span);
      draft.span = GoalSpan.week;
      expect(draft.gap, isNull);
    }
  });

  test('a number of days has to be given and possible', () {
    final draft = empty()
      ..metric = GoalMetric.count
      ..target = 3
      ..span = GoalSpan.days;
    for (final (days, gap) in [
      (null, GoalGap.days),
      (1, null),
      (3650, null),
      (3651, GoalGap.days),
    ]) {
      draft.days = days;
      expect(draft.gap, gap, reason: '$days');
      expect(draft.toStore('en', today) == null, gap != null);
    }
  });

  test('a day is one that repeats', () {
    final draft = empty()
      ..metric = GoalMetric.steps
      ..target = 8000
      ..span = GoalSpan.day;
    expect(specOf(draft), {
      'metric': 'steps',
      'target': 8000,
      'perActivity': false,
      'period': 'days',
      'days': 1,
      'repeat': true,
    });
    final stored = draft.toStore('en', today)!;
    expect(
      (stored['name'], stored['view'], stored['start'], stored['end']),
      ('8,000 steps every day', 'All', '2030-05-23', null),
    );
    expect(
      (stored['archived'], stored['created']),
      (false, today.millisecondsSinceEpoch ~/ 1000),
    );
    expect(draft.toStore('de', today)!['name'], '8.000 Schritte jeden Tag');
  });

  test('another kind keeps nothing that belonged to the one before', () {
    final draft = empty()
      ..metric = GoalMetric.distance
      ..sport = GoalSport.running
      ..target = 10
      ..perActivity = true
      ..maxDuration = 3000
      ..span = GoalSpan.year;
    expect(specOf(draft), containsPair('maxDuration', 3000));
    draft.metric = GoalMetric.duration;
    expect((draft.target, draft.maxDuration), (null, null));
    expect((draft.canHaveLimit, draft.span), (false, GoalSpan.year));
    draft.metric = GoalMetric.steps;
    expect(
      (draft.span, draft.hasSport, draft.canBeInOne),
      (null, false, false),
    );
    draft
      ..target = 8000
      ..span = GoalSpan.week;
    expect(draft.toStore('en', today)!['view'], 'All');
    expect(specOf(draft)['perActivity'], isFalse);
    // Tapping the same kind changes nothing.
    draft.metric = GoalMetric.steps;
    expect(draft.target, 8000);
  });

  test('all together has no time limit', () {
    final draft = empty()
      ..metric = GoalMetric.distance
      ..target = 10
      ..perActivity = true
      ..maxDuration = 3000
      ..span = GoalSpan.week
      ..perActivity = false;
    expect(specOf(draft).containsKey('maxDuration'), isFalse);
    expect(draft.gap, isNull);
  });

  test('without a period nothing repeats', () {
    final draft = empty()
      ..metric = GoalMetric.count
      ..target = 100
      ..span = GoalSpan.open;
    expect(draft.canRepeat, isFalse);
    expect(specOf(draft)['repeat'], isFalse);
    draft.span = GoalSpan.year;
    expect(specOf(draft)['repeat'], isTrue);
  });

  group('changing one', () {
    GoalDraft of(Map<String, Object?> json) =>
        GoalDraft.of(Goal.tryParse(json, id: 'a')!);

    test('opens it as it is, and saves it as it was', () {
      for (final json in [
        goalOnMac(name: '3 activities every week'),
        goalOnMac(period: 'days', days: 1, end: '2030-12-31'),
        goalOnMac(period: 'days', days: 10),
        goalOnMac(period: 'open', repeats: false),
        goalOnMac(period: 'year', repeats: false),
        goalOnMac(metric: 'steps', sport: 'All', period: 'month'),
        goalOnMac(
          metric: 'distance',
          target: 21.0975,
          perActivity: true,
          maxDuration: 6300,
        ),
        // Of a newer version.
        {...goalOnMac(), 'color': 'red'},
      ]) {
        final draft = of(json);
        expect(draft.gap, isNull);
        expect(draft.toStore('de', today), same(draft.before!.value));
      }
    });

    test('names it anew if the name was made up, and keeps the rest', () {
      final draft = of({
        ...goalOnMac(name: '3 Aktivitäten jede Woche'),
        'color': 'red',
      })..target = 4;
      expect(draft.isNamed, isFalse);
      final stored = draft.toStore('en', today)!;
      expect(stored['name'], '4 activities every week');
      expect((stored['color'], stored['created']), ('red', 0));
      expect(stored['start'], '2030-01-01');
    });

    test('keeps the name the user gave it', () {
      final draft = of(goalOnMac(name: 'Before summer'))..target = 4;
      expect(draft.isNamed, isTrue);
      expect(draft.toStore('en', today)!['name'], 'Before summer');
    });
  });
}
