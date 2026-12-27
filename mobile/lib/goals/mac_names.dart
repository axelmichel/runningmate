/// The names of the goals of the Mac. Without a typed one, the desktop app stores what the goal asks
/// for as text in its own language: `describeGoal` in `app/src/features/goals/goal-math.ts`, and
/// `targetLabel` in `app/src/features/training/training-math.ts` for the goal of a training plan.
/// These texts are recognised here, so that the app can say the same in the language of the iPhone. A
/// change there belongs here, too.
library;

import 'package:intl/intl.dart';

import '../training/plan.dart';
import 'goals.dart';

/// Where the name of a goal is from.
enum GoalNaming {
  /// From the user, to be shown as it is.
  typed,

  /// What the goal asks for.
  target,

  /// The distance of a race, and the time for it.
  race,

  /// The training plans without a race.
  shape,
  fitness,
}

/// The races the desktop app has a name for beside their distance.
enum Race {
  half(21.0975),
  marathon(42.195);

  const Race(this.kilometers);

  final double kilometers;

  /// So many km a distance may be off to count as one the desktop app has a name for.
  static const tolerance = 0.05;

  static Race? of(double kilometers) => values
      .where((race) => (race.kilometers - kilometers).abs() < tolerance)
      .firstOrNull;
}

/// Where the name of [goal] is from: a text the desktop app makes from the goal as it is now is not
/// taken for a typed one, whichever language it had.
GoalNaming goalNaming(Goal goal) {
  for (final language in _MacLanguage.values) {
    if (goal.name == language.target(goal)) return GoalNaming.target;
    if (goal.sport != GoalSport.running || goal.metric != GoalMetric.distance) {
      continue;
    }
    // What `matching_goal` in `app/src-tauri/src/db/training.rs` makes for a plan.
    if (goal.perActivity && goal.period == GoalPeriod.open) {
      if (goal.name == language.race(goal.target, goal.maxDuration)) {
        return GoalNaming.race;
      }
    } else if (!goal.perActivity &&
        goal.period == GoalPeriod.week &&
        goal.repeats) {
      if (goal.name == language.shape) return GoalNaming.shape;
      if (goal.name == language.fitness) return GoalNaming.fitness;
    }
  }
  return GoalNaming.typed;
}

/// The name of [goal] as the desktop app makes it up in [language], without which it would not take the
/// goal.
String macNameOf(Goal goal, String language) =>
    _MacLanguage.of(language).target(goal);

/// The name of a training plan as the desktop app makes it up in [language] if none was typed.
String macPlanName(
  TrainingTarget target,
  double? kilometers,
  num? seconds,
  String language,
) => _MacLanguage.of(language).plan(target, kilometers, seconds);

/// Whether the name of [plan] was made up from what it is for, in any language.
bool isMacPlanName(TrainingPlan plan) => _MacLanguage.values.any(
  (language) =>
      plan.name == language.plan(plan.target, plan.kilometers, plan.targetTime),
);

/// A [value] of a goal with its unit, with the same digits as in the desktop app. The units are the
/// same in every language, the numbers are written as in [locale].
String goalValueIn(String locale, GoalMetric metric, double value) {
  String number(num value, [int decimals = 0]) =>
      NumberFormat.decimalPatternDigits(
        locale: locale,
        decimalDigits: decimals,
      ).format(value);
  return switch (metric) {
    GoalMetric.distance =>
      '${number(value, value == value.roundToDouble()
          ? 0
          : (value * 10 - (value * 10).round()).abs() < 1e-6
          ? 1
          : 2)} km',
    GoalMetric.duration when value % 3600 == 0 => '${number(value ~/ 3600)} h',
    GoalMetric.duration => switch ((value / 60).round()) {
      final minutes =>
        '${number(minutes ~/ 60)} h ${'${minutes % 60}'.padLeft(2, '0')} min',
    },
    GoalMetric.elevation => '${number(value)} m',
    GoalMetric.count || GoalMetric.steps => number(value),
  };
}

/// The languages of the desktop app.
enum _MacLanguage {
  english('en', 'en'),
  french('fr', 'fr'),
  german('de', 'de'),

  /// French before the desktop app was translated, which goals and plans of that time are still named
  /// in: French numbers with the English words. Only recognised, as [of] finds [french] first.
  untranslatedFrench('fr', 'en');

  const _MacLanguage(this.locale, this._language);

  static _MacLanguage of(String language) =>
      values.firstWhere((one) => one.locale == language, orElse: () => english);

  /// How it writes numbers.
  final String locale;
  final String _language;

  Map<String, String> get words => macWords[_language]!;
  String get shape => words['Get in shape']!;
  String get fitness => words['More fitness']!;

  String target(Goal goal) {
    final amount = switch (goal.metric) {
      GoalMetric.count => _counted('{{count}} activities', goal.target),
      GoalMetric.elevation => words['{{value}} climbed']!.replaceFirst(
        '{{value}}',
        goalValueIn(locale, goal.metric, goal.target),
      ),
      GoalMetric.steps => words['{{value}} steps']!.replaceFirst(
        '{{value}}',
        goalValueIn(locale, goal.metric, goal.target),
      ),
      GoalMetric.distance ||
      GoalMetric.duration => goalValueIn(locale, goal.metric, goal.target),
    };
    final limit = goal.maxDuration;
    return [
      amount,
      if (goal.perActivity) ...[
        if (limit != null)
          words['in under {{time}}']!.replaceFirst('{{time}}', _time(limit)),
        words['in one activity']!,
      ],
      ?switch ((goal.period, goal.repeats)) {
        (GoalPeriod.open, _) => null,
        (GoalPeriod.week, true) => words['every week'],
        (GoalPeriod.month, true) => words['every month'],
        (GoalPeriod.year, true) => words['every year'],
        (GoalPeriod.days, true) => _counted('every {{count}} days', goal.days),
        (GoalPeriod.week, false) => words['in a week'],
        (GoalPeriod.month, false) => words['in a month'],
        (GoalPeriod.year, false) => words['in a year'],
        (GoalPeriod.days, false) => _counted('in {{count}} days', goal.days),
      },
    ].join(' ');
  }

  String plan(TrainingTarget target, double? kilometers, num? seconds) =>
      switch (target) {
        TrainingTarget.race => race(kilometers ?? 0, seconds),
        TrainingTarget.shape => shape,
        TrainingTarget.fitness => fitness,
      };

  String race(double kilometers, num? seconds) {
    final distance = switch (Race.of(kilometers)) {
      Race.half => words['Half marathon']!,
      Race.marathon => words['Marathon']!,
      // The two others it offers have no decimals.
      null when _isAbout(5, kilometers) || _isAbout(10, kilometers) =>
        '${kilometers.round()} km',
      null =>
        '${NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: 1).format(kilometers)} km',
    };
    return seconds == null
        ? distance
        : words['{{distance}} in {{time}}']!
              .replaceFirst('{{distance}}', distance)
              .replaceFirst('{{time}}', _time(seconds.round()));
  }

  static bool _isAbout(double race, double kilometers) =>
      (race - kilometers).abs() < Race.tolerance;

  /// The number is written without separators.
  String _counted(String key, num count) =>
      words['${key}_${_pluralForm(count)}']!.replaceFirst(
        '{{count}}',
        count == count.roundToDouble() ? '${count.round()}' : '$count',
      );

  /// As the desktop app picks it. French takes the singular below 2 and has a form of its own for whole
  /// millions.
  String _pluralForm(num count) => switch (_language) {
    'fr' when count < 2 => 'one',
    'fr' when count % 1000000 == 0 => 'many',
    _ when count == 1 => 'one',
    _ => 'other',
  };

  /// `0:50:00`.
  static String _time(int seconds) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${seconds ~/ 3600}:${two(seconds ~/ 60 % 60)}:${two(seconds % 60)}';
  }
}

/// The words of the desktop app for these names, by their key in its `en.json`, `fr.json` and
/// `de.json`.
const macWords = {
  'en': {
    '{{count}} activities_one': '{{count}} activity',
    '{{count}} activities_other': '{{count}} activities',
    '{{value}} climbed': '{{value}} climbed',
    '{{value}} steps': '{{value}} steps',
    'in under {{time}}': 'in under {{time}}',
    'in one activity': 'in one activity',
    'every week': 'every week',
    'every month': 'every month',
    'every year': 'every year',
    'every {{count}} days_one': 'every day',
    'every {{count}} days_other': 'every {{count}} days',
    'in a week': 'in a week',
    'in a month': 'in a month',
    'in a year': 'in a year',
    'in {{count}} days_one': 'in {{count}} day',
    'in {{count}} days_other': 'in {{count}} days',
    'Get in shape': 'Get in shape',
    'More fitness': 'More fitness',
    'Half marathon': 'Half marathon',
    'Marathon': 'Marathon',
    '{{distance}} in {{time}}': '{{distance}} in {{time}}',
  },
  'fr': {
    '{{count}} activities_one': '{{count}} activité',
    '{{count}} activities_many': '{{count}} d’activités',
    '{{count}} activities_other': '{{count}} activités',
    '{{value}} climbed': '{{value}} de dénivelé',
    '{{value}} steps': '{{value}} pas',
    'in under {{time}}': 'en moins de {{time}}',
    'in one activity': 'en une activité',
    'every week': 'chaque semaine',
    'every month': 'chaque mois',
    'every year': 'chaque année',
    'every {{count}} days_one': 'chaque jour',
    'every {{count}} days_many': 'tous les {{count}} de jours',
    'every {{count}} days_other': 'tous les {{count}} jours',
    'in a week': 'en une semaine',
    'in a month': 'en un mois',
    'in a year': 'en un an',
    'in {{count}} days_one': 'en {{count}} jour',
    'in {{count}} days_many': 'en {{count}} de jours',
    'in {{count}} days_other': 'en {{count}} jours',
    'Get in shape': 'Retrouver la forme',
    'More fitness': 'Améliorer sa condition',
    'Half marathon': 'Semi-marathon',
    'Marathon': 'Marathon',
    '{{distance}} in {{time}}': '{{distance}} en {{time}}',
  },
  'de': {
    '{{count}} activities_one': '{{count}} Aktivität',
    '{{count}} activities_other': '{{count}} Aktivitäten',
    '{{value}} climbed': '{{value}} Anstieg',
    '{{value}} steps': '{{value}} Schritte',
    'in under {{time}}': 'in unter {{time}}',
    'in one activity': 'in einer Aktivität',
    'every week': 'jede Woche',
    'every month': 'jeden Monat',
    'every year': 'jedes Jahr',
    'every {{count}} days_one': 'jeden Tag',
    'every {{count}} days_other': 'alle {{count}} Tage',
    'in a week': 'in einer Woche',
    'in a month': 'in einem Monat',
    'in a year': 'in einem Jahr',
    'in {{count}} days_one': 'in {{count}} Tag',
    'in {{count}} days_other': 'in {{count}} Tagen',
    'Get in shape': 'In Form kommen',
    'More fitness': 'Mehr Fitness',
    'Half marathon': 'Halbmarathon',
    'Marathon': 'Marathon',
    '{{distance}} in {{time}}': '{{distance}} in {{time}}',
  },
};
