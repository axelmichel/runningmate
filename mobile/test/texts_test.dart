import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:runningmate_companion/goals/goals.dart';
import 'package:runningmate_companion/goals/mac_names.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/mac_pairing.dart';
import 'package:runningmate_companion/profile/matching.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/zones.dart';
import 'package:runningmate_companion/texts.dart';
import 'package:runningmate_companion/training/plan.dart';

import 'fake_mac.dart';
import 'made_up_plans.dart';

/// How the app writes numbers, dates and plurals, and the names of goals, in each language.
void main() {
  setUpAll(initializeDateFormatting);

  final english = Texts(const Locale('en'));
  final french = Texts(const Locale('fr'));
  final german = Texts(const Locale('de'));

  /// [write] in English, French and German.
  List<String> each(String Function(Texts) write) => [
    write(english),
    write(french),
    write(german),
  ];

  test('are in the language of the locale, else in English', () {
    for (final (locale, name) in [
      (const Locale('en', 'GB'), 'English'),
      (const Locale('fr'), 'Français'),
      (const Locale('fr', 'CA'), 'Français'),
      (const Locale('de', 'AT'), 'Deutsch'),
      (const Locale('es'), 'English'),
    ]) {
      final texts = Texts(locale);
      expect(texts.languageName, name);
      // The numbers are of the same language.
      expect(
        texts.number(1.5, decimals: 1),
        name == 'English' ? '1.5' : '1,5',
        reason: '$locale',
      );
    }
  });

  group('numbers and dates', () {
    test('are written as usual in each language', () {
      expect(each((texts) => texts.number(12669)), [
        '12,669',
        '12\u202f669',
        '12.669',
      ]);
      expect(each((texts) => texts.kilometers(8420)), [
        '8.42 km',
        '8,42 km',
        '8,42 km',
      ]);
      expect(each((texts) => texts.percent(0.455)), [
        '46%',
        '46\u00a0%',
        '46\u00a0%',
      ]);
      final time = DateTime(2026, 12, 24, 7, 5);
      expect(each((texts) => texts.month(time)), [
        'December 2026',
        'décembre 2026',
        'Dezember 2026',
      ]);
      expect(french.monthTitle(time), 'Décembre 2026');
      expect(each((texts) => texts.shortDay(time)), [
        'Thu, Dec 24',
        'jeu. 24 déc.',
        'Do, 24. Dez.',
      ]);
      expect(each((texts) => texts.dayTitle(time, DateTime(2027))), [
        'Thu, Dec 24, 2026',
        'jeu. 24 déc. 2026',
        'Do, 24. Dez. 2026',
      ]);
      expect(each((texts) => texts.atTime(time)), [
        '7:05\u202fAM',
        '07:05',
        '07:05 Uhr',
      ]);
      expect(each((texts) => texts.numericDate(DateTime(1984, 6, 2))), [
        'Jun 2, 1984',
        '02/06/1984',
        '02.06.1984',
      ]);
      expect(each((texts) => texts.hourOfDay(24, atEnd: true)), [
        '12\u202fAM',
        '24 h',
        '24 Uhr',
      ]);
      expect(french.hourOfDay(10, atEnd: false), '10');
    });

    test('name a week by its ends', () {
      final today = DateTime(2026, 12, 24);
      for (final (monday, name) in [
        (DateTime(2026, 12, 21), '21–27 décembre'),
        (DateTime(2026, 11, 30), '30 nov. – 6 déc.'),
        (DateTime(2025, 12, 15), '15–21 décembre 2025'),
        (DateTime(2026, 12, 28), '28 déc. 2026 – 3 janv. 2027'),
      ]) {
        final sunday = DateTime(monday.year, monday.month, monday.day + 6);
        expect(french.weekRange(monday, sunday, today), name);
      }
    });

    test('say how long ago something was', () {
      final now = DateTime(2026, 12, 24, 12);
      for (final (ago, said) in [
        (Duration.zero, 'Synchronisé à l’instant'),
        (const Duration(minutes: 1), 'Synchronisé il y a 1 min'),
        (const Duration(hours: 2), 'Synchronisé il y a 2 h'),
        (const Duration(days: 1), 'Synchronisé le 23 déc.'),
      ]) {
        expect(french.readAgo(now.subtract(ago), now), said);
      }
      expect(
        french.syncedInWifi(now, now),
        'À l’instant · sur le même réseau Wi-Fi',
      );
    });
  });

  test('0, 1 and 2 have the right form', () {
    Goal goalFor(String period, {int? days}) =>
        Goal.tryParse(goalOnMac(period: period, days: days))!;
    // French counts 0 as one.
    for (final (write, expected) in <(String Function(Texts, int), String)>[
      (
        (texts, count) => texts.activityCount(count),
        'no activity, 1 activity, 2 activities | '
            'aucune activité, 1 activité, 2 activités | '
            'keine Aktivität, 1 Aktivität, 2 Aktivitäten',
      ),
      (
        (texts, count) => '$count ${texts.activeDays(count)}',
        '0 active days, 1 active day, 2 active days | '
            '0 jour actif, 1 jour actif, 2 jours actifs | '
            '0 aktive Tage, 1 aktiver Tag, 2 aktive Tage',
      ),
      (
        (texts, count) => texts.newCount(count),
        '0 new, 1 new, 2 new | 0 nouvelle, 1 nouvelle, 2 nouvelles | 0 neu, 1 neu, 2 neu',
      ),
      (
        (texts, count) => texts.days(count),
        '0 days, 1 day, 2 days | 0 jour, 1 jour, 2 jours | 0 Tage, 1 Tag, 2 Tage',
      ),
      (
        (texts, count) => texts.stepCount(count),
        '0 steps, 1 step, 2 steps | 0 pas, 1 pas, 2 pas | 0 Schritte, 1 Schritt, 2 Schritte',
      ),
      (
        (texts, count) => texts.streak(goalFor('week'), count),
        '0 weeks, 1 week, 2 weeks | 0 semaine, 1 semaine, 2 semaines | '
            '0 Wochen, 1 Woche, 2 Wochen',
      ),
      (
        (texts, count) => texts.streak(goalFor('month'), count),
        '0 months, 1 month, 2 months | 0 mois, 1 mois, 2 mois | '
            '0 Monate, 1 Monat, 2 Monate',
      ),
      (
        (texts, count) => texts.streak(goalFor('year'), count),
        '0 years, 1 year, 2 years | 0 an, 1 an, 2 ans | 0 Jahre, 1 Jahr, 2 Jahre',
      ),
      (
        (texts, count) => texts.streak(goalFor('days', days: 1), count),
        '0 days, 1 day, 2 days | 0 jour, 1 jour, 2 jours | 0 Tage, 1 Tag, 2 Tage',
      ),
      (
        (texts, count) => texts.streak(goalFor('days', days: 2), count),
        '0 periods, 1 period, 2 periods | 0 période, 1 période, 2 périodes | '
            '0 Zeiträume, 1 Zeitraum, 2 Zeiträume',
      ),
      (
        (texts, count) => texts.pairingStatus(PairingStatus.wrongCode, count),
        'Wrong code, 0 tries left, Wrong code, 1 try left, Wrong code, 2 tries left | '
            'Code incorrect, encore 0 essai, Code incorrect, encore 1 essai, '
            'Code incorrect, encore 2 essais | '
            'Falscher Code, noch 0 Versuche, Falscher Code, noch 1 Versuch, '
            'Falscher Code, noch 2 Versuche',
      ),
    ]) {
      expect(
        each((texts) => [0, 1, 2].map((n) => write(texts, n)).join(', '))
            .join(' | '),
        expected,
      );
    }
    expect(each((texts) => texts.howManyDiffer(1)), [
      'One detail differs between iPhone and Mac.',
      'Une donnée diffère entre l’iPhone et le Mac.',
      'Eine Angabe unterscheidet sich zwischen iPhone und Mac.',
    ]);
    expect(each((texts) => texts.howManyDiffer(2)), [
      'Two details differ between iPhone and Mac.',
      'Deux données diffèrent entre l’iPhone et le Mac.',
      'Zwei Angaben unterscheiden sich zwischen iPhone und Mac.',
    ]);
  });

  test('lists within a sentence keep abbreviations as they are', () {
    expect(
      each(
        (texts) => texts.onlyOn(Side.iphone, const [Matched.minimumHeartRate]),
      ),
      [
        'Only on the iPhone: minimum heart rate. It will be taken over.',
        'Uniquement sur l’iPhone\u00a0: FC minimale. Cette donnée sera reprise.',
        'Minimalpuls gibt es nur auf dem iPhone. Diese Angabe wird übernommen.',
      ],
    );
    expect(
      each(
        (texts) => texts.onlyOn(Side.mac, const [
          Matched.birthday,
          Matched.sex,
          Matched.maximumHeartRate,
        ]),
      ),
      [
        'Birthday, sex and maximum heart rate are only on the Mac. They will be taken over.',
        'Uniquement sur le Mac\u00a0: date de naissance, sexe et FC maximale. '
            'Ces données seront reprises.',
        'Geburtstag, Geschlecht und Maximalpuls hast du nur auf dem Mac angegeben. '
            'Sie werden übernommen.',
      ],
    );
  });

  test('name the limits of a heart rate, and what narrows them', () {
    Profile entered(Map<Detail, Object> details) =>
        Profile(today: DateTime(2026, 12, 24), entered: details);
    expect(
      french.detailLimits(entered({}), Detail.weight),
      'Entre 20 et 300 kg',
    );
    expect(
      french.detailLimits(
        entered({Detail.minimumHeartRate: 130}),
        Detail.maximumHeartRate,
      ),
      'Entre 131 et 230 bpm, au-dessus de ta FC minimale',
    );
    expect(
      french.detailLimits(
        entered({Detail.maximumHeartRate: 130}),
        Detail.minimumHeartRate,
      ),
      'Entre 40 et 129 bpm, en dessous de ta FC maximale',
    );
    expect(
      french.zonesNote(
        Profile(
          today: DateTime(2026, 12, 24),
          entered: const {Detail.maximumHeartRate: 185},
          measuredResting: 51,
          chosenMethod: ZoneMethod.karvonen,
        ),
      ),
      startsWith(
        'Calculées à partir de la FC maximale 185 et de la FC au repos 51 (Apple Health).',
      ),
    );
  });

  test('say which heart rates count without entered ones', () {
    Profile of(Map<Detail, Object> entered, {ZoneMethod? method}) => Profile(
      today: DateTime(2026, 12, 24),
      entered: entered,
      chosenMethod: method,
    );
    List<String> notes(Map<Detail, Object> entered) => [
      for (final detail in [Detail.maximumHeartRate, Detail.minimumHeartRate])
        english.detailNote(of(entered), detail),
    ];
    final person = {
      Detail.birthday: DateTime(1985, 6, 12),
      Detail.sex: Sex.male,
    };
    expect(notes({}), ['180 bpm, assumed', '90 bpm, half of the maximum']);
    expect(notes(person), [
      '179 bpm, from age and sex',
      '89 bpm, half of the maximum',
    ]);
    expect(notes({Detail.maximumHeartRate: 185, Detail.minimumHeartRate: 50}), [
      'For zones and training effect',
      'For the start of zone 1',
    ]);
    // As the birthday can change later.
    final old = {
      Detail.birthday: DateTime(1930, 1, 1),
      Detail.sex: Sex.female,
      Detail.minimumHeartRate: 140,
    };
    expect(notes(old).last, 'Not below the maximum: 61 bpm counts');

    expect(
      english.zonesNote(of({})),
      startsWith('Calculated from maximum heart rate 180 (assumed).'),
    );
    expect(
      english.zonesNote(of(person, method: ZoneMethod.karvonen)),
      startsWith(
        'Calculated from maximum heart rate 179 (from age and sex) and resting heart rate 60 '
        '(assumed).',
      ),
    );
  });

  test('French has a protected space before its signs', () {
    final source = File('lib/texts.dart').readAsLinesSync();
    // A sign after a plain space is wrong in English and German, too.
    final wrong = RegExp(r"'[^']* [:%?!;»]|« ");
    expect([
      for (final line in source)
        if (!line.trimLeft().startsWith('//') &&
            wrong.hasMatch(
              // Not the code within a text.
              line.replaceAll(RegExp(r'\$\{[^}]*\}?'), r'$'),
            ) &&
            line.trimLeft().startsWith("'"))
          line.trim(),
    ], isEmpty);
  });

  group('the name of a goal', () {
    Goal goal(Map<String, Object?> json) => Goal.tryParse(json)!;

    /// What the Mac calls it in each language, and what the app says.
    void expectNamed(
      Map<String, Object?> Function(String name) make,
      List<String> onMac,
      List<String> expected,
    ) {
      for (final name in onMac) {
        expect(
          each((texts) => texts.goalName(goal(make(name)))),
          expected,
          reason: name,
        );
      }
    }

    test('is in the language of the app if the Mac made it up', () {
      expectNamed(
        (name) => goalOnMac(name: name),
        [
          '3 activities every week',
          '3 activités chaque semaine',
          '3 Aktivitäten jede Woche',
        ],
        ['3 runs a week', '3 courses par semaine', '3 Läufe pro Woche'],
      );
      expectNamed(
        (name) =>
            goalOnMac(name: name, sport: 'All', target: 1, period: 'year'),
        [
          '1 activity every year',
          '1 activité chaque année',
          '1 Aktivität jedes Jahr',
        ],
        ['1 activity a year', '1 activité par an', '1 Aktivität im Jahr'],
      );
      // French has a form of its own for whole millions.
      expectNamed(
        (name) => goalOnMac(
          name: name,
          sport: 'All',
          target: 1000000,
          period: 'year',
        ),
        ['1000000 activities every year', '1000000 d’activités chaque année'],
        each(
          (texts) => texts.goalInWords(
            goal(goalOnMac(sport: 'All', target: 1000000, period: 'year')),
          ),
        ),
      );
      expectNamed(
        (name) => goalOnMac(
          name: name,
          metric: 'distance',
          target: 1050.5,
          period: 'month',
        ),
        [
          '1,050.5 km every month',
          '1\u202f050,5 km chaque mois',
          // Made up in French before the desktop app was translated.
          '1\u202f050,5 km every month',
          '1.050,5 km jeden Monat',
        ],
        [
          '1,050.5 km of running a month',
          '1\u202f050,5 km de course par mois',
          '1.050,5 km Laufen im Monat',
        ],
      );
      expectNamed(
        (name) => goalOnMac(
          name: name,
          metric: 'elevation',
          target: 500,
          period: 'days',
          days: 1,
        ),
        [
          '500 m climbed every day',
          '500 m de dénivelé chaque jour',
          '500 m Anstieg jeden Tag',
        ],
        [
          '500 m climbed running a day',
          '500 m de dénivelé en course par jour',
          '500 m Anstieg beim Laufen am Tag',
        ],
      );
      expectNamed(
        (name) => goalOnMac(
          name: name,
          metric: 'duration',
          target: 5400,
          period: 'days',
          days: 10,
        ),
        [
          '1 h 30 min every 10 days',
          '1 h 30 min tous les 10 jours',
          '1 h 30 min alle 10 Tage',
        ],
        [
          '1 h 30 min of running every 10 days',
          '1 h 30 min de course tous les 10 jours',
          '1 h 30 min Laufen alle 10 Tage',
        ],
      );
      expectNamed(
        (name) => goalOnMac(
          name: name,
          metric: 'distance',
          target: 100,
          period: 'days',
          days: 30,
          repeats: false,
        ),
        ['100 km in 30 days', '100 km en 30 jours', '100 km in 30 Tagen'],
        [
          '100 km of running in 30 days',
          '100 km de course en 30 jours',
          '100 km Laufen in 30 Tagen',
        ],
      );
      expectNamed(
        (name) => goalOnMac(
          name: name,
          metric: 'distance',
          target: 10,
          perActivity: true,
          maxDuration: 3000,
          period: 'open',
          repeats: false,
        ),
        [
          '10 km in under 0:50:00 in one activity',
          '10 km en moins de 0:50:00 en une activité',
          '10 km in unter 0:50:00 in einer Aktivität',
        ],
        [
          '10 km in under 50:00 in one run',
          '10 km en moins de 50:00 en une course',
          '10 km in unter 50:00 in einem Lauf',
        ],
      );
    });

    test('has a template for every sport and period', () {
      final names = <String>{};
      for (final sport in ['All', 'Running', 'Cycling', 'Walking']) {
        for (final (period, repeated, once) in [
          ('week', 'every week', 'in a week'),
          ('month', 'every month', 'in a month'),
          ('year', 'every year', 'in a year'),
          ('days', 'every 2 days', 'in 2 days'),
          ('open', null, ''),
        ]) {
          for (final repeats in [if (repeated != null) true, false]) {
            final json = goalOnMac(
              name: '15 km in one activity ${repeats ? repeated : once}'.trim(),
              sport: sport,
              metric: 'distance',
              target: 15,
              perActivity: true,
              period: period,
              days: 2,
              repeats: repeats,
            );
            names.addAll(each((texts) => texts.goalName(goal(json))));
          }
        }
      }
      // Nine for each sport and language, of which none is left as it came.
      expect(names, hasLength(4 * 9 * 3));
      expect(
        names,
        containsAll([
          '15 km in one ride every week',
          '15 km en une marche chaque mois',
          '15 km in einer Aktivität in 2 Tagen',
          '15 km en une sortie à vélo',
        ]),
      );
    });

    test('is that of its training plan', () {
      Map<String, Object?> race(String name, double target, [int? seconds]) =>
          goalOnMac(
            name: name,
            metric: 'distance',
            target: target,
            perActivity: true,
            maxDuration: seconds,
            period: 'open',
            repeats: false,
          );
      expectNamed(
        (name) => race(name, 21.0975, 6300),
        [
          'Half marathon in 1:45:00',
          'Semi-marathon en 1:45:00',
          'Halbmarathon in 1:45:00',
        ],
        [
          'Half marathon in 1:45:00',
          'Semi-marathon en 1:45:00',
          'Halbmarathon in 1:45:00',
        ],
      );
      expectNamed(
        (name) => race(name, 42.195),
        ['Marathon'],
        ['Marathon', 'Marathon', 'Marathon'],
      );
      expectNamed(
        (name) => race(name, 10, 2700),
        ['10 km in 0:45:00', '10 km en 0:45:00'],
        ['10 km in 45:00', '10 km en 45:00', '10 km in 45:00'],
      );
      expectNamed(
        (name) => race(name, 15.5),
        ['15.5 km', '15,5 km'],
        ['15.5 km', '15,5 km', '15,5 km'],
      );
      Map<String, Object?> weekly(String name) =>
          goalOnMac(name: name, metric: 'distance', target: 24);
      expectNamed(
        weekly,
        ['Get in shape', 'Retrouver la forme', 'In Form kommen'],
        ['Get in shape', 'Retrouver la forme', 'In Form kommen'],
      );
      expectNamed(
        weekly,
        ['More fitness', 'Améliorer sa condition', 'Mehr Fitness'],
        ['More fitness', 'Améliorer sa condition', 'Mehr Fitness'],
      );
    });

    test('of a plan made up from its target is there in every language', () {
      List<String> names(Map<String, Object?> value) => each(
        (texts) => texts.planName(
          TrainingPlan.tryParse((id: 'p', changed: 0, value: value))!,
        ),
      );
      Map<String, Object?> race(String name, num kilometers, int? seconds) =>
          planOnMac(
            name: name,
            distance: kilometers,
            targetTime: seconds,
            start: '2030-05-27',
          );
      const words = [
        'Half marathon in 1:45:00',
        'Semi-marathon en 1:45:00',
        'Halbmarathon in 1:45:00',
      ];
      expect(names(race('Half marathon in 1:45:00', 21.0975, 6300)), words);
      expect(names(race('Semi-marathon en 1:45:00', 21.0975, 6300)), words);
      expect(names(race('Halbmarathon in 1:45:00', 21.0975, 6300)), words);
      expect(names(race('10 km in 0:45:00', 10, 2700)), [
        '10 km in 45:00',
        '10 km en 45:00',
        '10 km in 45:00',
      ]);
      expect(
        names(
          planOnMac(
            name: 'In Form kommen',
            target: 'shape',
            distance: null,
            targetTime: null,
            start: '2030-05-27',
          ),
        ),
        ['Get in shape', 'Retrouver la forme', 'In Form kommen'],
      );
      // Typed, or of a target it had before.
      for (final name in ['Spring', 'Marathon', '10 km in 0:44:00']) {
        expect(names(race(name, 10, 2700)).toSet(), {name});
      }
      for (final (target, kilometers, seconds, language, name) in [
        (TrainingTarget.race, 21.0975, 6300, 'de', 'Halbmarathon in 1:45:00'),
        (TrainingTarget.race, 5.0, null, 'en', '5 km'),
        (TrainingTarget.race, 15.5, null, 'de', '15,5 km'),
        (TrainingTarget.race, 21.0975, 6300, 'fr', 'Semi-marathon en 1:45:00'),
        (TrainingTarget.fitness, null, null, 'fr', 'Améliorer sa condition'),
      ]) {
        expect(macPlanName(target, kilometers, seconds, language), name);
      }
    });

    test('stays as the user typed it', () {
      for (final json in [
        goalOnMac(name: 'Drei Läufe'),
        // Of another target: the goal was changed, and its name was kept.
        goalOnMac(name: '4 activities every week'),
        // Not from a plan.
        goalOnMac(name: 'Get in shape'),
        goalOnMac(name: 'Marathon', metric: 'distance', target: 42.195),
        goalOnMac(
          name: 'Marathon',
          metric: 'distance',
          target: 42.195,
          period: 'open',
          repeats: false,
        ),
        goalOnMac(
          name: 'Marathon',
          metric: 'distance',
          target: 42.195,
          perActivity: true,
        ),
        goalOnMac(
          name: 'Get in shape',
          metric: 'distance',
          target: 24,
          perActivity: true,
        ),
        goalOnMac(
          name: 'Get in shape',
          metric: 'distance',
          target: 24,
          period: 'month',
        ),
        goalOnMac(
          name: 'Get in shape',
          metric: 'distance',
          target: 24,
          repeats: false,
        ),
        goalOnMac(
          name: 'More fitness',
          sport: 'Cycling',
          metric: 'distance',
          target: 24,
        ),
      ]) {
        expect(goalNaming(goal(json)), GoalNaming.typed);
        expect(each((texts) => texts.goalName(goal(json))).toSet(), {
          json['name'],
        });
      }
    });

    test('is recognised by the words of the desktop app', () {
      Map<String, dynamic> words(String language) =>
          jsonDecode(File('../app/src/i18n/$language.json').readAsStringSync())
              as Map<String, dynamic>;
      final plurals = words('en');
      final code =
          File('../app/src/features/goals/goal-math.ts').readAsStringSync() +
          File('../app/src/features/training/training-math.ts')
              .readAsStringSync();
      for (final MapEntry(:key, :value) in macWords['en']!.entries) {
        // A text without plural is its own key there.
        expect(plurals[key] ?? key, value);
        expect(
          code,
          contains('"${key.replaceFirst(RegExp(r'_(one|other)$'), '')}"'),
        );
      }
      expect(macWords['de']!.keys, macWords['en']!.keys);
      expect(
        macWords['fr']!.keys.where((key) => !key.endsWith('_many')),
        macWords['en']!.keys,
      );
      for (final language in ['fr', 'de']) {
        final translated = words(language);
        for (final MapEntry(:key, :value) in macWords[language]!.entries) {
          expect(translated[key], value, reason: '$language: $key');
        }
      }
    });
  });
}
