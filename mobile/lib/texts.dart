import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'gear/gear.dart';
import 'goals/goal_draft.dart';
import 'goals/goals.dart';
import 'goals/mac_names.dart';
import 'health/course.dart';
import 'health/daily.dart';
import 'health/fitness.dart';
import 'health/heart_range.dart';
import 'health/model.dart';
import 'health/period.dart';
import 'health/recording.dart';
import 'health/training_effect.dart';
import 'health/values.dart';
import 'mac/mac_controller.dart';
import 'mac/mac_link.dart' show DailyValuesState, SyncPhase, SyncProgress;
import 'mac/mac_pairing.dart';
import 'profile/matching.dart';
import 'profile/profile.dart';
import 'profile/zones.dart';
import 'providers.dart';
import 'providers/provider_controller.dart';
import 'segments/segment.dart';
import 'sport_names.dart';
import 'training/generator.dart';
import 'training/matching.dart';
import 'training/new_plan.dart';
import 'training/plan.dart';
import 'training/plan_draft.dart';
import 'training/training.dart';

/// Every text of the app in English, French and German, and how it writes values. The terms are in
/// `docs/i18n/terms.md`.
class Texts {
  Texts(Locale locale)
    : _locale = _isKnown(locale) ? locale.languageCode : 'en';

  /// The language, one of [supportedLocales].
  final String _locale;

  /// The code of that language, for texts that are kept in a file.
  String get languageCode => _locale;

  /// The first one is for an iPhone in any other language.
  static const supportedLocales = [Locale('en'), Locale('fr'), Locale('de')];

  static bool _isKnown(Locale locale) => supportedLocales.any(
    (known) => known.languageCode == locale.languageCode,
  );

  static const LocalizationsDelegate<Texts> delegate = _TextsDelegate();

  static Texts of(BuildContext context) =>
      Localizations.of<Texts>(context, Texts)!;

  /// All three are required, so that the app cannot be built without one of them. French has a
  /// protected space (`\u00a0`) before `:`, `%`, `?` and `!` and within its quotation marks.
  T _text<T>(T english, T french, T german) => switch (_locale) {
    'fr' => french,
    'de' => german,
    _ => english,
  };

  /// A text with a [count], in each language for one and for several. Which of them 0 takes is up to
  /// the language.
  String _plural(
    int count,
    (String one, String other) english,
    (String one, String other) french,
    (String one, String other) german,
  ) {
    final (one, other) = _text(english, french, german);
    return Intl.pluralLogic(count, one: one, other: other, locale: _locale);
  }

  /// `birthday, sex and weight`.
  String _list(List<String> items) {
    if (items.length < 2) return items.join();
    final first = items.take(items.length - 1).join(', ');
    return _text(
      '$first and ${items.last}',
      '$first et ${items.last}',
      '$first und ${items.last}',
    );
  }

  /// `12 to 58`.
  String _fromTo(String from, String to) =>
      _text('$from to $to', '$from à $to', '$from bis $to');

  String get workouts => _text('Activities', 'Activités', 'Aktivitäten');
  String get dailyValues =>
      _text('Daily values', 'Valeurs du jour', 'Tageswerte');
  String get connections => _text('Connections', 'Connexions', 'Verbindungen');
  String updated(int activities) => _text(
    'Updated: ${activityCount(activities)}',
    'Mis à jour\u00a0: ${activityCount(activities)}',
    'Aktualisiert: ${activityCount(activities)}',
  );

  /// While all activities are read for the first time, back to [from] so far.
  String firstRead(DateTime from) => _text(
    'Reading all your activities once, back to ${month(from)} so far',
    'Lecture unique de toutes tes activités, jusqu’à ${month(from)} pour l’instant',
    'Alle deine Aktivitäten werden einmal gelesen, bisher zurück bis ${month(from)}',
  );

  String get noWorkouts => _text(
    'No activities found',
    'Aucune activité trouvée',
    'Keine Aktivitäten gefunden',
  );
  String get noDailyValues => _text(
    'No daily values found',
    'Aucune valeur du jour trouvée',
    'Keine Tageswerte gefunden',
  );
  String get valuesUpdated => _text(
    'Daily values updated',
    'Valeurs du jour mises à jour',
    'Tageswerte aktualisiert',
  );

  /// While all daily values are read for the first time, back to [from] so far.
  String firstReadOfValues(DateTime from) => _text(
    'Reading all your daily values once, back to ${month(from)} so far',
    'Lecture unique de toutes tes valeurs du jour, jusqu’à ${month(from)} pour l’instant',
    'Alle deine Tageswerte werden einmal gelesen, bisher zurück bis ${month(from)}',
  );

  /// `From Apple Health · 4 min ago`.
  String valuesReadAgo(DateTime readAt, DateTime now) => _text(
    'From Apple Health · ${_ago(readAt, now)}',
    'Depuis Apple Health · ${_ago(readAt, now)}',
    'Aus Apple Health · ${_ago(readAt, now)}',
  );
  String get accessHint => _text(
    'RunningMate may not have access to your health data. To allow it, open the Health app, tap your '
        'profile picture, then Privacy > Apps > RunningMate, and turn everything on. You can also do this in '
        'the Settings app under Apps > Health (before iOS 18: Health) > Data Access & Devices > RunningMate. '
        'Then pull down here to read again.',
    'RunningMate n’a peut-être pas accès à tes données de santé. Pour l’autoriser, ouvre '
        'l’app Santé, touche ta photo de profil, puis Confidentialité > Apps > RunningMate, '
        'et active tout. Tu peux aussi le faire dans l’app Réglages, sous Apps > Santé '
        '(avant iOS 18\u00a0: Santé) > Accès aux données et appareils > RunningMate. Tire '
        'ensuite l’écran vers le bas pour relire.',
    'Vielleicht darf RunningMate deine Gesundheitsdaten nicht lesen. Um es zu erlauben, öffne die App '
        'Health, tippe auf dein Profilbild, dann auf Datenschutz > Apps > RunningMate und schalte alles ein. '
        'Das geht auch in der App Einstellungen unter Apps > Health (vor iOS 18: Health) > Datenzugriff & '
        'Geräte > RunningMate. Zieh danach hier nach unten, um neu zu lesen.',
  );
  String get readFailed => _text(
    'Apple Health could not be read. Pull down to try again.',
    'Impossible de lire Apple Health. Tire l’écran vers le bas pour réessayer.',
    'Apple Health konnte nicht gelesen werden. Zieh nach unten, um es erneut zu versuchen.',
  );

  String get requestFailed => _text(
    'Apple Health could not be asked for access. Some devices do not have it, such as older iPads. '
        'Pull down to try again.',
    'Impossible de demander l’accès à Apple Health. Certains appareils n’en disposent '
        'pas, comme les anciens iPad. Tire l’écran vers le bas pour réessayer.',
    'Apple Health konnte nicht um Zugriff gebeten werden. Manche Geräte haben es nicht, zum Beispiel '
        'ältere iPads. Zieh nach unten, um es erneut zu versuchen.',
  );

  String get previousMonth =>
      _text('Previous month', 'Mois précédent', 'Voriger Monat');
  String get nextMonth => _text('Next month', 'Mois suivant', 'Nächster Monat');
  String get previousWeek =>
      _text('Previous week', 'Semaine précédente', 'Vorige Woche');
  String get nextWeek =>
      _text('Next week', 'Semaine suivante', 'Nächste Woche');

  /// Leads back to today, this week or this month.
  String currentPeriod(PeriodKind kind) => switch (kind) {
    PeriodKind.day => _text('Today', 'Aujourd’hui', 'Heute'),
    PeriodKind.week => _text('This week', 'Cette semaine', 'Diese Woche'),
    PeriodKind.month => _text('This month', 'Ce mois-ci', 'Dieser Monat'),
  };
  String get showAll => _text('Show all', 'Tout afficher', 'Alle zeigen');
  String get today => _text('today', 'aujourd’hui', 'heute');
  String get newMark => _text('New', 'Nouveau', 'Neu');
  String get newMarkSpoken => _text('new', 'nouveau', 'neu');
  String newCount(int count) {
    final n = number(count);
    return _plural(
      count,
      ('$n new', '$n new'),
      ('$n nouvelle', '$n nouvelles'),
      ('$n neu', '$n neu'),
    );
  }

  String get hoursUnit => _text('h', 'h', 'Std.');

  String activityCount(int count) {
    if (count == 0) {
      return _text('no activity', 'aucune activité', 'keine Aktivität');
    }
    final n = number(count);
    return _plural(
      count,
      ('$n activity', '$n activities'),
      ('$n activité', '$n activités'),
      ('$n Aktivität', '$n Aktivitäten'),
    );
  }

  /// Behind their number.
  String activeDays(int count) => _plural(
    count,
    ('active day', 'active days'),
    ('jour actif', 'jours actifs'),
    ('aktiver Tag', 'aktive Tage'),
  );

  /// How long ago Apple Health was read, seen at [now].
  String readAgo(DateTime readAt, DateTime now) =>
      now.difference(readAt).inMinutes < 1
      ? _text(
          'Updated just now',
          'Synchronisé à l’instant',
          'Gerade abgeglichen',
        )
      : _text(
          'Updated ${_ago(readAt, now)}',
          'Synchronisé ${_ago(readAt, now)}',
          'Abgeglichen ${_ago(readAt, now)}',
        );

  /// `4 min ago`, and after a day `on Dec 24`.
  String _ago(DateTime time, DateTime now) {
    final ago = now.difference(time);
    if (ago.inMinutes < 1) {
      return _text('just now', 'à l’instant', 'gerade eben');
    }
    if (ago.inHours < 1) {
      final n = number(ago.inMinutes);
      return _text('$n min ago', 'il y a $n min', 'vor $n Min.');
    }
    if (ago.inDays < 1) {
      final n = number(ago.inHours);
      return _text('$n h ago', 'il y a $n h', 'vor $n Std.');
    }
    final date = dayAndMonth(time);
    return _text('on $date', 'le $date', 'am $date');
  }

  /// `today, 9:20 AM` or `Thu, Dec 24, 9:20 AM`.
  String _when(DateTime time, DateTime now) =>
      '${dayOf(time) == dayOf(now) ? today : dayTitle(time, now)}, '
      '${timeOfDay(time)}';

  /// `Thu, Dec 24`, in French `jeu. 24 déc.`, in German `Do, 24. Dez.`.
  String shortDay(DateTime day) =>
      _withoutStop(DateFormat.MMMEd(_locale).format(day));

  /// `intl` puts a full stop after a German weekday, before the comma.
  static String _withoutStop(String date) => date.replaceFirst('.,', ',');

  String timeOfDay(DateTime time) => DateFormat.jm(_locale).format(time);

  /// A total distance in kilometres, without the unit: `49.2`.
  String totalDistance(int meters) => number(meters / 1000, decimals: 1);

  /// The week from [monday] to [sunday]: `December 21–27`, in German `21.–27. Dezember`. The year
  /// is named if it is not that of [today].
  String weekRange(DateTime monday, DateTime sunday, DateTime today) {
    final withYear = monday.year != today.year || sunday.year != today.year;
    String short(DateTime day, {required bool year}) =>
        (year ? DateFormat.yMMMd(_locale) : DateFormat.MMMd(_locale)).format(
          day,
        );
    if (monday.month != sunday.month) {
      return '${short(monday, year: monday.year != sunday.year)} – '
          '${short(sunday, year: withYear)}';
    }
    final month = DateFormat.MMMM(_locale).format(monday);
    final (from, to, year) = (monday.day, sunday.day, sunday.year);
    return withYear
        ? _text(
            '$month $from–$to, $year',
            '$from–$to $month $year',
            '$from.–$to. $month $year',
          )
        : _text('$month $from–$to', '$from–$to $month', '$from.–$to. $month');
  }

  /// [shortDay], with the year if it is not that of [today].
  String dayTitle(DateTime day, DateTime today) => day.year == today.year
      ? shortDay(day)
      : _withoutStop(DateFormat.yMMMEd(_locale).format(day));

  /// `7:12 AM`, in German `07:12 Uhr`.
  String atTime(DateTime time) {
    final clock = timeOfDay(time);
    return _text(clock, clock, '$clock Uhr');
  }

  /// A full [hour] below the timeline of a day, 24 for its end: `6 AM`, in French `6 h` and in
  /// German `6 Uhr` at the ends and `10` between them.
  String hourOfDay(int hour, {required bool atEnd}) => _text(
    DateFormat.j(_locale).format(DateTime(2000, 1, 1, hour)),
    atEnd ? '$hour h' : '$hour',
    atEnd ? '$hour Uhr' : '$hour',
  );

  /// The timeline of a day for VoiceOver.
  String timeline(int from, int to, List<Workout> activities) {
    final start = hourOfDay(from, atEnd: true);
    final end = hourOfDay(to, atEnd: true);
    final list = [
      for (final activity in activities)
        _during(activity, activity.start, activity.end),
    ].join(', ');
    return _text(
      'Timeline from $start to $end: $list',
      'Déroulement de la journée de $start à $end\u00a0: $list',
      'Tagesverlauf von $start bis $end: $list',
    );
  }

  /// `Running 7:12 AM to 7:54 AM`.
  String _during(Workout activity, DateTime from, DateTime to) =>
      '${sport(activity.sport)} ${_fromTo(atTime(from), atTime(to))}';

  /// A total time in hours and minutes: `13:11`.
  String totalTime(Duration duration) =>
      '${duration.inHours}:${duration.inMinutes.remainder(60).toString().padLeft(2, '0')}';

  String get dayPeriod => _text('Day', 'Jour', 'Tag');
  String get weekPeriod => _text('Week', 'Semaine', 'Woche');
  String get monthPeriod => _text('Month', 'Mois', 'Monat');

  String get pace => _text('Pace', 'Allure', 'Tempo');
  String get pulse => _text('Heart rate', 'FC', 'Puls');
  String get elevation => _text('Elevation', 'Altitude', 'Höhe');

  String get noRoute => _text('No route', 'Aucun parcours', 'Keine Strecke');
  String get heartRate =>
      _text('Heart rate', 'Fréquence cardiaque', 'Herzfrequenz');
  String get noHeartRate => _text(
    'No heart rate',
    'Aucune fréquence cardiaque',
    'Keine Herzfrequenz',
  );

  String get distance => _text('Distance', 'Distance', 'Distanz');
  String get duration => _text('Duration', 'Durée', 'Dauer');
  String get energy => _text('Energy', 'Énergie', 'Energie');
  String get source => _text('Source', 'Source', 'Quelle');
  String get averageSpeed =>
      _text('Speed (average)', 'Vitesse (moyenne)', 'Tempo (Schnitt)');
  String get elevationGain =>
      _text('Elevation gain', 'Dénivelé positif', 'Höhenmeter');
  String get syncedWith =>
      _text('Synced with', 'Synchronisé avec', 'Synchronisiert mit');
  String get runningMateOnMac => _text(
    'RunningMate on the Mac',
    'RunningMate sur le Mac',
    'RunningMate am Mac',
  );
  String get connect => _text('Connect', 'Connecter', 'Verbinden');

  /// Who wrote an activity to Apple Health, which need not be who recorded it.
  String from(String source) =>
      _text('From $source', 'Depuis $source', 'Von $source');

  /// The source of an activity, by its name in [Origin]; one that is not known by that name.
  String sourceName(String source, List<ActivityProvider> providers) =>
      switch (source) {
        Origin.file => _text('File', 'Fichier', 'Datei'),
        _ => providerOf(source, providers)?.name ?? source,
      };

  /// What an activity has to do with a provider named [name] that is not its source.
  String atProvider(
    AtProvider state,
    DateTime? at,
    String name,
    DateTime now,
  ) => switch ((state, at)) {
    (AtProvider.uploaded, final at?) => _text(
      'Uploaded ${_when(at, now)}',
      'Envoyée ${_when(at, now)}',
      'Hochgeladen ${_when(at, now)}',
    ),
    (AtProvider.uploaded || AtProvider.there, _) => _text(
      'Is there, too',
      'Également présente',
      'Auch dort vorhanden',
    ),
    (AtProvider.refused, _) => _text(
      'Not uploaded: $name could not use it',
      'Non envoyée\u00a0: $name n’a pas pu l’utiliser',
      'Nicht hochgeladen: $name konnte damit nichts anfangen',
    ),
    (AtProvider.waiting, _) => _text(
      'Not uploaded yet',
      'Pas encore envoyée',
      'Noch nicht hochgeladen',
    ),
    (AtProvider.leftOut, _) => _text(
      'Is not uploaded',
      'N’est pas envoyée',
      'Wird nicht hochgeladen',
    ),
  };

  /// What an activity has to do with the paired Mac; [mac] is null before the exchange.
  String onMac(MacCopy? mac, DateTime now) => switch (mac) {
    null => _text(
      'Not transferred yet',
      'Pas encore transférée',
      'Noch nicht übertragen',
    ),
    (state: MacState.there, at: final at?) => _text(
      'Transferred ${_when(at, now)}',
      'Transférée ${_when(at, now)}',
      'Übertragen ${_when(at, now)}',
    ),
    (state: MacState.there, at: _) => _text(
      'Already on the Mac',
      'Déjà sur le Mac',
      'War schon am Mac',
    ),
    (state: MacState.needsRoute, at: _) => _text(
      'Waits on the Mac for its route to be drawn',
      'Attend sur le Mac que tu dessines son parcours',
      'Wartet am Mac darauf, dass du die Strecke zeichnest',
    ),
    (state: MacState.noRoute, at: _) => _text(
      'Not transferred, as it has no route',
      'Non transférée, car elle n’a pas de parcours',
      'Nicht übertragen, weil es keine Strecke gibt',
    ),
    (state: MacState.similar, at: _) => _text(
      'Not transferred: the Mac has a similar activity that day',
      'Non transférée\u00a0: le Mac a une activité similaire ce jour-là',
      'Nicht übertragen: Am Mac gibt es an dem Tag eine ähnliche Aktivität',
    ),
    (state: MacState.refused, at: _) => _text(
      'Not transferred: the Mac could not use it',
      'Non transférée\u00a0: le Mac n’a pas pu l’utiliser',
      'Nicht übertragen: Der Mac konnte damit nichts anfangen',
    ),
  };

  /// What the button beside the title did with the Mac.
  String syncOutcome(SyncOutcome outcome) => switch (outcome) {
    SyncDone(
      exchanged: (sent: 0, received: 0, deleted: 0, failed: 0),
      :final details,
      :final failed,
      :final isComplete,
      :final dailyValues,
    ) =>
      switch (_left(details, failed, dailyValues)) {
        [] => [
          isComplete ? allSynced : notAllSynced,
          ?_dailyValuesSent(dailyValues),
        ].join(_between),
        final left => _capitalized(left.join(', ')),
      },
    SyncDone(
      :final exchanged,
      :final details,
      :final failed,
      :final dailyValues,
    ) =>
      [
        _sent(exchanged.sent),
        _received(exchanged.received),
        if (exchanged.deleted > 0) _deleted(exchanged.deleted),
        if (exchanged.failed > 0) _failed(exchanged.failed),
        ?_dailyValuesSent(dailyValues),
        ..._left(details, failed, dailyValues),
      ].join(', '),
    final MacNotReached missed => whyNotReached(missed),
    DisconnectedByMac() => '$disconnectedByMac. $pairAgain',
    HealthNotRead() => readFailed,
    SyncFailed() => syncFailed,
  };

  /// Between the parts of what the button beside the title says.
  static const _between = ' · ';

  /// `daily values: 366 days`; null if none were sent or something is wrong with them, see [_left].
  String? _dailyValuesSent(DailyValuesOnMac dailyValues) =>
      dailyValues.state != DailyValuesState.sent || dailyValues.days == 0
      ? null
      : _text(
          'daily values: ${days(dailyValues.days)}',
          'valeurs du jour\u00a0: ${days(dailyValues.days)}',
          'Tageswerte: ${days(dailyValues.days)}',
        );

  String _sent(int count) {
    final n = number(count);
    return _plural(
      count,
      ('$n sent to the Mac', '$n sent to the Mac'),
      ('$n envoyée au Mac', '$n envoyées au Mac'),
      ('$n an den Mac gesendet', '$n an den Mac gesendet'),
    );
  }

  String _received(int count) {
    final n = number(count);
    return _plural(
      count,
      ('$n received', '$n received'),
      ('$n reçue', '$n reçues'),
      ('$n empfangen', '$n empfangen'),
    );
  }

  String _deleted(int count) {
    final n = number(count);
    return _plural(
      count,
      ('$n deleted', '$n deleted'),
      ('$n supprimée', '$n supprimées'),
      ('$n gelöscht', '$n gelöscht'),
    );
  }

  String _failed(int count) {
    final n = number(count);
    return _plural(
      count,
      ('$n failed', '$n failed'),
      ('$n a échoué', '$n ont échoué'),
      ('$n fehlgeschlagen', '$n fehlgeschlagen'),
    );
  }

  /// What did not work beside the activities.
  List<String> _left(
    DetailsMatch details,
    Set<SyncStep> failed,
    DailyValuesOnMac dailyValues,
  ) => [
    ?_detailsLeft(details),
    if (failed.contains(SyncStep.captions))
      _text(
        'titles, descriptions and corrected effect scores were not updated',
        'les titres, descriptions et scores d’effet corrigés n’ont pas été mis à jour',
        'Titel, Beschreibungen und korrigierte Effekt-Scores wurden nicht aktualisiert',
      ),
    if (failed.contains(SyncStep.gear))
      _text(
        'your shoes and bikes were not updated',
        'tes chaussures et vélos n’ont pas été mis à jour',
        'deine Schuhe und Räder wurden nicht aktualisiert',
      ),
    if (failed.contains(SyncStep.goals))
      _text(
        'your goals were not updated',
        'tes objectifs n’ont pas été mis à jour',
        'deine Ziele wurden nicht aktualisiert',
      ),
    if (failed.contains(SyncStep.training))
      _text(
        'your training plans were not updated',
        'tes plans d’entraînement n’ont pas été mis à jour',
        'deine Trainingspläne wurden nicht aktualisiert',
      ),
    if (failed.contains(SyncStep.segments))
      _text(
        'your segments were not updated',
        'tes segments n’ont pas été mis à jour',
        'deine Abschnitte wurden nicht aktualisiert',
      ),
    if (failed.contains(SyncStep.dailyValues))
      _text(
        'your daily values were not updated',
        'tes valeurs du jour n’ont pas été mises à jour',
        'deine Tageswerte wurden nicht aktualisiert',
      )
    else if (dailyValues.state == DailyValuesState.tooOld)
      _text(
        'your daily values were not sent, as RunningMate on the Mac is too old',
        'tes valeurs du jour n’ont pas été envoyées, car RunningMate sur le Mac est trop ancien',
        'deine Tageswerte wurden nicht gesendet, weil RunningMate auf dem Mac zu alt ist',
      ),
  ];

  /// Why the details are not matched; null if they are, or are not to be.
  String? _detailsLeft(DetailsMatch details) => switch (details) {
    DetailsMatch.off || DetailsMatch.done => null,
    DetailsMatch.differs => detailsDiffer,
    DetailsMatch.failed => _text(
      'your details were not matched',
      'tes données n’ont pas été comparées',
      'deine Angaben wurden nicht abgeglichen',
    ),
  };
  String get detailsDiffer => _text(
    'your details differ on iPhone and Mac',
    'tes données diffèrent sur l’iPhone et le Mac',
    'deine Angaben unterscheiden sich auf iPhone und Mac',
  );

  String get allSynced => _text(
    'Everything is synced',
    'Tout est synchronisé',
    'Alles abgeglichen',
  );

  /// Whether it was not there at all, or did not answer.
  String whyNotReached(MacNotReached missed) =>
      missed.wasFound ? macNotAnswering : macNotReached;
  String get macNotAnswering => _text(
    'The Mac does not answer',
    'Le Mac ne répond pas',
    'Der Mac antwortet nicht',
  );
  String get macNotReached => _text(
    'The Mac was not reached',
    'Le Mac n’a pas été trouvé',
    'Der Mac wurde nicht erreicht',
  );
  String get disconnectedByMac => _text(
    'This iPhone was disconnected on the Mac',
    'Cet iPhone a été déconnecté sur le Mac',
    'Dieses iPhone wurde am Mac getrennt',
  );
  String get pairAgain => _text(
    'Pair them again to go on syncing.',
    'Jumelle-les à nouveau pour continuer à synchroniser.',
    'Kopple beide neu, um weiter abzugleichen.',
  );
  String get healthNotRead => _text(
    'Apple Health could not be read',
    'Impossible de lire Apple Health',
    'Apple Health konnte nicht gelesen werden',
  );
  String get syncFailed => _text(
    'The sync did not work',
    'La synchronisation n’a pas fonctionné',
    'Die Synchronisierung hat nicht geklappt',
  );
  String get sync => _text('Sync', 'Synchroniser', 'Synchronisieren');
  String get keepAllInSync => _text(
    'Keep all in sync',
    'Tout garder synchronisé',
    'Alles abgeglichen halten',
  );
  String get keepAllInSyncHint => _text(
    'Also sync the services you are signed in to whenever you open the app',
    'Synchroniser aussi, à chaque ouverture de l’app, les services auxquels tu es connecté',
    'Beim Öffnen der App auch die Dienste abgleichen, bei denen du angemeldet bist',
  );

  /// After a sync of one provider that was started beside the title.
  String providerSynced(String name) =>
      _text('$name synced', '$name synchronisé', '$name abgeglichen');
  String providerFailed(String name, ProviderProblem problem) => _text(
    '$name: ${providerProblem(problem)}',
    '$name\u00a0: ${providerProblem(problem)}',
    '$name: ${providerProblem(problem)}',
  );

  String get syncNow =>
      _text('Sync now', 'Synchroniser', 'Jetzt synchronisieren');
  String get syncing =>
      _text('Syncing…', 'Synchronisation…', 'Synchronisiere…');

  /// `Activities 12 of 40`, or only the phase if there is nothing to count.
  String syncProgress(SyncProgress progress) {
    final (:phase, :done, :total) = progress;
    final name = switch (phase) {
      SyncPhase.details => _text(
        'Your details',
        'Tes données',
        'Deine Angaben',
      ),
      SyncPhase.activities => workouts,
      SyncPhase.gear => shoesAndBikes,
      SyncPhase.goals => goals,
      SyncPhase.training => training,
      SyncPhase.segments => segments,
      SyncPhase.dailyValues => dailyValues,
    };
    if (total == 0) return '$name…';
    final n = number(done);
    final all = number(total);
    if (phase != SyncPhase.dailyValues) {
      return _text(
        '$name $n of $all',
        '$name $n sur $all',
        '$name $n von $all',
      );
    }
    return _plural(
      total,
      ('$name $n of $all day', '$name $n of $all days'),
      ('$name $n sur $all jour', '$name $n sur $all jours'),
      ('$name $n von $all Tag', '$name $n von $all Tagen'),
    );
  }

  String get syncingBoth => _text(
    'iPhone and Mac are exchanging activities',
    'L’iPhone et le Mac échangent leurs activités',
    'iPhone und Mac gleichen sich ab',
  );
  String get notPaired =>
      _text('Not paired yet', 'Pas encore jumelé', 'Noch nicht gekoppelt');
  String get whyPair => _text(
    'Pair your Mac to have the same activities on both.',
    'Jumelle ton Mac pour avoir les mêmes activités sur les deux.',
    'Kopple deinen Mac, um auf beiden dieselben Aktivitäten zu haben.',
  );
  String get macPaired => _text(
    'Paired with your Mac',
    'Jumelé avec ton Mac',
    'Mit deinem Mac gekoppelt',
  );
  String get notAllSynced => _text(
    'Not everything was synced',
    'Tout n’a pas été synchronisé',
    'Nicht alles abgeglichen',
  );

  String _capitalized(String text) => toBeginningOfSentenceCase(text, _locale);

  /// After a complete exchange: `4 min ago · in the same Wi-Fi`.
  String syncedInWifi(DateTime at, DateTime now) {
    final ago = _capitalized(_ago(at, now));
    return _text(
      '$ago · in the same Wi-Fi',
      '$ago · sur le même réseau Wi-Fi',
      '$ago · im selben WLAN',
    );
  }

  /// [at] is null before the first complete exchange.
  String lastSync(DateTime? at, DateTime now) => at == null
      ? _text(
          'Not synced yet',
          'Pas encore synchronisé',
          'Noch nicht abgeglichen',
        )
      : _text(
          'Last synced ${_ago(at, now)}',
          'Dernière synchronisation ${_ago(at, now)}',
          'Zuletzt abgeglichen ${_ago(at, now)}',
        );

  String get pair => _text('Pair', 'Jumeler', 'Koppeln');
  String get disconnect => _text('Disconnect', 'Déconnecter', 'Trennen');
  String get disconnectTitle => _text(
    'Disconnect the Mac?',
    'Déconnecter le Mac\u00a0?',
    'Verbindung zum Mac trennen?',
  );
  String disconnectHint({required bool hasDailyValues}) => [
    _text(
      'Activities and details stay on both. To pair again, disconnect the iPhone on the Mac, too, under '
          'Connections.',
      'Les activités et les données restent sur les deux. Pour les jumeler à nouveau, '
          'déconnecte aussi l’iPhone sur le Mac, dans Connexions.',
      'Aktivitäten und Angaben bleiben auf beiden. Um neu zu koppeln, trenne das iPhone auch am Mac '
          'unter Verbindungen.',
    ),
    if (hasDailyValues)
      _text(
        'Your daily values stay on the Mac until you delete them there.',
        'Tes valeurs du jour restent sur le Mac jusqu’à ce que tu les y supprimes.',
        'Deine Tageswerte bleiben auf dem Mac, bis du sie dort löschst.',
      ),
  ].join(' ');
  String get disconnectFailed => _text(
    'The Mac could not be disconnected. Try again.',
    'Impossible de déconnecter le Mac. Réessaie.',
    'Der Mac konnte nicht getrennt werden. Versuche es noch einmal.',
  );
  String get cancel => _text('Cancel', 'Annuler', 'Abbrechen');

  String get sendDailyValues => _text(
    'Send daily values to the Mac',
    'Envoyer les valeurs du jour au Mac',
    'Tageswerte an den Mac senden',
  );
  String get sendDailyValuesHint => _text(
    'Steps, sleep, resting heart rate, HRV, weight and VO2max, at first for the last year, or '
        'since the start of an older steps goal. Directly in your Wi-Fi, and nowhere else.',
    'Pas, sommeil, FC au repos, VFC, poids et VO2max, d’abord de l’année passée, ou '
        'depuis le début d’un objectif de pas plus ancien. Directement sur ton réseau Wi-Fi, et nulle part ailleurs.',
    'Schritte, Schlaf, Ruhepuls, HRV, Gewicht und VO2max, zuerst die des letzten Jahres '
        'oder ab Beginn eines älteren Schrittziels. Direkt in deinem WLAN und nirgendwohin sonst.',
  );

  /// How the daily values on the Mac stand.
  String dailyValuesOnMac(DailyValuesOnMac dailyValues, DateTime now) {
    final (:state, days: count, :lastSentAt) = dailyValues;
    return switch (state) {
      DailyValuesState.off => _text('Off', 'Désactivé', 'Aus'),
      DailyValuesState.tooOld => _text(
        'Not sent: RunningMate on the Mac is too old. Update it.',
        'Non envoyées\u00a0: RunningMate sur le Mac est trop ancien. Mets-le à jour.',
        'Nicht gesendet: RunningMate auf dem Mac ist zu alt. Aktualisiere es.',
      ),
      DailyValuesState.failed => _text(
        'Not all sent. It is tried again with the next sync.',
        'Pas toutes envoyées. Nouvel essai à la prochaine synchronisation.',
        'Nicht alle gesendet. Die nächste Synchronisierung versucht es erneut.',
      ),
      DailyValuesState.sent when count == 0 => _text(
        'Not sent yet',
        'Pas encore envoyées',
        'Noch nicht gesendet',
      ),
      DailyValuesState.sent => [
        _text(
          'Sent: ${days(count)}',
          'Envoyées\u00a0: ${days(count)}',
          'Gesendet: ${days(count)}',
        ),
        if (lastSentAt != null) _lastSent(lastSentAt, now),
      ].join(', '),
    };
  }

  /// `last at 10:42 AM`, on another day `last on Dec 24`.
  String _lastSent(DateTime at, DateTime now) {
    if (dayOf(at) == dayOf(now)) {
      final time = atTime(at);
      return _text(
        'last at $time',
        'dernier envoi à $time',
        'zuletzt um $time',
      );
    }
    final date = dayAndMonth(at);
    return _text('last on $date', 'dernier envoi le $date', 'zuletzt am $date');
  }

  String get dailyValuesToDelete => _text(
    'Those on the Mac are deleted as soon as it is reached.',
    'Celles du Mac seront supprimées dès qu’il sera joignable.',
    'Die auf dem Mac werden gelöscht, sobald er erreicht wird.',
  );
  String get dailyValuesTitle => _text(
    'Send daily values to the Mac?',
    'Envoyer les valeurs du jour au Mac\u00a0?',
    'Tageswerte an den Mac senden?',
  );
  String get dailyValuesHint => _text(
    'Steps, sleep, resting heart rate, HRV, weight and VO2max for the last year, or since the '
        'start of an older steps goal, and from now on. The Mac stores them and counts them for your goals. You can change this under Connections.',
    'Pas, sommeil, FC au repos, VFC, poids et VO2max de l’année passée, ou depuis '
        'le début d’un objectif de pas plus ancien, et à partir de maintenant. Le Mac les enregistre et les compte pour tes objectifs. Tu peux changer cela dans Connexions.',
    'Schritte, Schlaf, Ruhepuls, HRV, Gewicht und VO2max des letzten Jahres oder ab '
        'Beginn eines älteren Schrittziels, und ab jetzt. Der Mac speichert sie und zählt sie für deine Ziele. Ändern kannst du das unter Verbindungen.',
  );
  String get send => _text('Send', 'Envoyer', 'Senden');
  String get doNotSend =>
      _text('Do not send', 'Ne pas envoyer', 'Nicht senden');
  String get deleteDailyValuesTitle => _text(
    'Delete the daily values on the Mac?',
    'Supprimer les valeurs du jour sur le Mac\u00a0?',
    'Tageswerte auf dem Mac löschen?',
  );
  String get deleteDailyValuesHint => _text(
    'Nothing more is sent. What the Mac already has can stay there or be deleted. It stays on the '
        'iPhone either way.',
    'Plus rien n’est envoyé. Ce que le Mac a déjà peut y rester ou être supprimé. Tout reste sur '
        'l’iPhone dans les deux cas.',
    'Es wird nichts mehr gesendet. Was der Mac schon hat, kann dort bleiben oder gelöscht werden. Auf '
        'dem iPhone bleibt es in jedem Fall.',
  );
  String get keep => _text('Keep', 'Conserver', 'Behalten');

  String get settings => _text('Settings', 'Réglages', 'Einstellungen');
  String get connected => _text('Connected', 'Connecté', 'Verbunden');
  String get add => _text('Add', 'Ajouter', 'Hinzufügen');
  String get choose => _text('Choose', 'Choisir', 'Wählen');
  String get files =>
      _text('TCX and GPX files', 'Fichiers TCX et GPX', 'TCX- und GPX-Dateien');
  String get import => _text('Import', 'Import', 'Import');
  String get export => _text('Export', 'Export', 'Export');

  /// Which way activities go with a provider.
  String directions({required bool canImport, required bool canExport}) =>
      switch ((canImport, canExport)) {
        (true, true) => _text(
          'Import and export',
          'Import et export',
          'Import und Export',
        ),
        (true, false) => import,
        (false, true) => export,
        (false, false) => '',
      };
  String get importFromFolder => _text(
    'Import from a folder',
    'Import depuis un dossier',
    'Import aus einem Ordner',
  );

  /// `Import · today, 9:20 AM`; [readAt] is null before the first read.
  String importedAt(String directions, DateTime? readAt, DateTime now) =>
      [directions, if (readAt != null) _when(readAt, now)].join(' · ');

  String get noHealthAccess =>
      _text('No access', 'Aucun accès', 'Kein Zugriff');
  String get healthAccessMayBeMissing => _text(
    'Access may be missing',
    'L’accès manque peut-être',
    'Vielleicht fehlt der Zugriff',
  );

  /// Where iOS has the access to Apple Health; its settings open at the page of the app.
  String get healthAccessPath => _text(
    'In Settings: Health > Data Access & Devices > RunningMate',
    'Dans Réglages\u00a0: Santé > Accès aux données et appareils > RunningMate',
    'In den Einstellungen: Health > Datenzugriff & Geräte > RunningMate',
  );

  /// Why nothing, or not everything, was exchanged with a provider, in a few words.
  String providerProblem(ProviderProblem problem) => switch (problem) {
    ProviderProblem.unreachable => _text(
      'Not reached',
      'Injoignable',
      'Nicht erreicht',
    ),
    ProviderProblem.unavailable => _text(
      'Unavailable at the moment',
      'Indisponible pour le moment',
      'Zurzeit nicht verfügbar',
    ),
    ProviderProblem.signInExpired => _text(
      'Sign-in expired',
      'Connexion expirée',
      'Anmeldung abgelaufen',
    ),
    ProviderProblem.keyRefused => _text(
      'Client ID or secret refused',
      'ID client ou secret refusé',
      'Client-ID oder Secret abgelehnt',
    ),
    ProviderProblem.permissionMissing => _text(
      'Permission missing',
      'Autorisation manquante',
      'Berechtigung fehlt',
    ),
    ProviderProblem.incomplete => _text(
      'Not everything was transferred',
      'Tout n’a pas été transféré',
      'Nicht alles übertragen',
    ),
    ProviderProblem.failed => _text(
      'Did not work',
      'N’a pas fonctionné',
      'Hat nicht geklappt',
    ),
  };

  /// What that means, and what to do about it.
  String providerProblemHint(
    ProviderProblem problem,
    String name,
  ) => switch (problem) {
    ProviderProblem.unreachable => _text(
      '$name was not reached or has trouble right now. Try again later.',
      '$name est injoignable ou rencontre un problème. Réessaie plus tard.',
      '$name wurde nicht erreicht oder hat gerade eine Störung. Versuche es später noch '
          'einmal.',
    ),
    ProviderProblem.unavailable => _text(
      '$name works differently at the moment from what RunningMate knows, so signing in or '
          'transferring is not possible. Everything else keeps working.',
      '$name fonctionne en ce moment autrement que ce que RunningMate connaît. Il est donc '
          'impossible de se connecter ou de transférer. Tout le reste continue de fonctionner.',
      '$name funktioniert zurzeit anders, als RunningMate es kennt. Anmelden oder '
          'Übertragen geht deshalb nicht. Alles andere läuft weiter.',
    ),
    ProviderProblem.signInExpired => _text(
      'Your sign-in at $name no longer counts. Sign in again to go on syncing.',
      'Ta connexion à $name n’est plus valable. Reconnecte-toi pour continuer à synchroniser.',
      'Deine Anmeldung bei $name gilt nicht mehr. Melde dich neu an, um weiter abzugleichen.',
    ),
    ProviderProblem.keyRefused => _text(
      '$name does not accept the client ID or secret. Sign in again and enter both anew.',
      '$name n’accepte pas l’ID client ou le secret. Reconnecte-toi et saisis à nouveau '
          'les deux.',
      '$name nimmt die Client-ID oder das Secret nicht an. Melde dich neu an und gib beides noch '
          'einmal ein.',
    ),
    ProviderProblem.permissionMissing => _text(
      'RunningMate may not do everything at $name that syncing needs. Sign in again and leave all '
          'boxes ticked there.',
      'RunningMate n’a pas toutes les autorisations nécessaires sur $name pour '
          'synchroniser. Reconnecte-toi et laisse toutes les cases cochées.',
      'RunningMate darf bei $name nicht alles, was der Abgleich braucht. Melde dich neu an und '
          'lass dort alle Häkchen gesetzt.',
    ),
    ProviderProblem.incomplete => _text(
      'Some activities could not be transferred, the others were.',
      'Certaines activités n’ont pas pu être transférées, les autres oui.',
      'Einige Aktivitäten konnten nicht übertragen werden, die anderen schon.',
    ),
    ProviderProblem.failed => _text(
      'Something did not work on this iPhone. Try again.',
      'Quelque chose n’a pas fonctionné sur cet iPhone. Réessaie.',
      'Auf diesem iPhone hat etwas nicht geklappt. Versuche es noch einmal.',
    ),
  };
  String get nothingTransferred => _text(
    'Nothing is transferred',
    'Rien n’est transféré',
    'Es wird nichts übertragen',
  );
  String get signIn => _text('Sign in', 'Se connecter', 'Anmelden');
  String get signOut => _text('Sign out', 'Se déconnecter', 'Abmelden');
  String signOutTitle(String name) => _text(
    'Sign out of $name?',
    'Se déconnecter de $name\u00a0?',
    'Bei $name abmelden?',
  );
  String signOutHint(String name) => _text(
    'Your activities stay on this iPhone and at $name. What you chose here is reset.',
    'Tes activités restent sur cet iPhone et sur $name. Tes choix ici sont réinitialisés.',
    'Deine Aktivitäten bleiben auf diesem iPhone und bei $name. Was du hier gewählt hast, wird '
        'zurückgesetzt.',
  );

  String connectProvider(String name) =>
      _text('Connect $name', 'Connecter $name', '$name verbinden');
  String get chooseTransfer => _text(
    'Choose what is transferred.',
    'Choisis ce qui est transféré.',
    'Wähle, was übertragen wird.',
  );
  String get whatIsTransferred => _text(
    'What is transferred.',
    'Ce qui est transféré.',
    'Was übertragen wird.',
  );
  String importFrom(String name) => _text(
    'Get new activities from $name',
    'Récupérer les nouvelles activités depuis $name',
    'Neue Aktivitäten aus $name holen',
  );
  String exportTo(String name) => _text(
    'Upload activities to $name',
    'Envoyer les activités vers $name',
    'Aktivitäten zu $name hochladen',
  );
  String get sports => _text('Sports', 'Sports', 'Sportarten');
  String get activitiesSince =>
      _text('Activities since', 'Activités depuis', 'Aktivitäten seit');
  String signInHint(String name) => _text(
    'RunningMate detects duplicate activities by start and distance. You only enter your password '
        'at $name.',
    'RunningMate reconnaît les activités en double au départ et à la distance. Tu ne '
        'saisis ton mot de passe que sur $name.',
    'Doppelte Aktivitäten erkennt RunningMate an Start und Distanz. Dein Passwort gibst du nur bei '
        '$name ein.',
  );

  /// Above Garmin's sign-in page, and below that bar.
  String get signInToGarmin => _text(
    'Sign in to Garmin Connect',
    'Se connecter à Garmin Connect',
    'Bei Garmin Connect anmelden',
  );
  String get credentialsOnlyToGarmin => _text(
    'Your sign-in details go only to Garmin.',
    'Tes identifiants ne sont envoyés qu’à Garmin.',
    'Deine Anmeldedaten gehen nur an Garmin.',
  );

  String signInAt(String name) =>
      _text('Sign in at $name', 'Se connecter à $name', 'Bei $name anmelden');

  String ownAppAt(String name) =>
      _text('Your app at $name', 'Ton app sur $name', 'Deine App bei $name');
  String ownAppHint(String name, String domain) => _text(
    '$name asks for an app of your own. Create one on its page, with “$domain” as the '
        'Authorization Callback Domain. Then enter its client ID and client secret here.',
    '$name demande une app à toi. Crée-la sur sa page, avec «\u00a0$domain\u00a0» comme '
        'Authorization Callback Domain. Saisis ensuite ici son ID client et son secret '
        'client.',
    '$name verlangt eine eigene App. Lege sie auf der Seite von $name an, mit „$domain“ als '
        'Authorization Callback Domain. Gib danach hier ihre Client-ID und ihr Client-Secret ein.',
  );
  String openPageOf(String name) => _text(
    'Open the page of $name',
    'Ouvrir la page de $name',
    'Seite von $name öffnen',
  );
  String get clientId => _text('Client ID', 'ID client', 'Client-ID');
  String get clientSecret =>
      _text('Client secret', 'Secret client', 'Client-Secret');
  String get enterBoth => _text(
    'Enter both the client ID and the client secret.',
    'Saisis l’ID client et le secret client.',
    'Gib die Client-ID und das Client-Secret ein.',
  );
  String get keyStaysHere => _text(
    'Both are kept in the keychain of this iPhone, and are only sent to sign in and stay signed in.',
    'Les deux sont conservés dans le trousseau de cet iPhone et ne sont envoyés que pour '
        'te connecter et te garder connecté.',
    'Beides liegt im Schlüsselbund dieses iPhones und wird nur gesendet, um dich anzumelden und '
        'angemeldet zu halten.',
  );
  String get keyStaysAfterSignOut => _text(
    'The client ID and secret stay in the keychain until you remove them.',
    'L’ID client et le secret restent dans le trousseau jusqu’à ce que tu les supprimes.',
    'Client-ID und Secret bleiben im Schlüsselbund, bis du sie entfernst.',
  );

  String get pairTitle =>
      _text('Pair with the Mac', 'Jumeler avec le Mac', 'Mit dem Mac koppeln');
  String get enterCode => _text(
    'Enter this code in RunningMate on the Mac.',
    'Saisis ce code dans RunningMate sur le Mac.',
    'Gib diesen Code in RunningMate am Mac ein.',
  );
  String codeSpoken(String code) {
    final digits = code.split('').join(' ');
    return _text('Code $digits', 'Code $digits', 'Code $digits');
  }

  List<String> get pairingSteps => [
    _text(
      'Open RunningMate on the Mac.',
      'Ouvre RunningMate sur le Mac.',
      'Öffne RunningMate am Mac.',
    ),
    _text(
      'Click Connections, and allow the connection with an iPhone.',
      'Clique sur Connexions et autorise la connexion avec un iPhone.',
      'Klicke auf Verbindungen und erlaube die Verbindung mit einem iPhone.',
    ),
    _text('Enter the code.', 'Saisis le code.', 'Gib den Code ein.'),
  ];
  String get newCode => _text('New code', 'Nouveau code', 'Neuer Code');
  String get done => _text('Done', 'Terminé', 'Fertig');

  /// The state of the pairing in a few words.
  String pairingStatus(PairingStatus status, int triesLeft) => switch (status) {
    PairingStatus.searching => _text(
      'Looking for your Mac…',
      'Recherche de ton Mac…',
      'Suche deinen Mac…',
    ),
    PairingStatus.notFound => _text(
      'Mac not found',
      'Mac introuvable',
      'Mac nicht gefunden',
    ),
    PairingStatus.waiting => _text(
      'Waiting for your Mac…',
      'En attente de ton Mac…',
      'Warte auf deinen Mac…',
    ),
    PairingStatus.wrongCode => switch (number(triesLeft)) {
      final n => _plural(
        triesLeft,
        ('Wrong code, $n try left', 'Wrong code, $n tries left'),
        ('Code incorrect, encore $n essai', 'Code incorrect, encore $n essais'),
        ('Falscher Code, noch $n Versuch', 'Falscher Code, noch $n Versuche'),
      ),
    },
    PairingStatus.taken => _text(
      'Mac is already paired',
      'Le Mac est déjà jumelé',
      'Mac ist schon gekoppelt',
    ),
    PairingStatus.tooManyTries => _text(
      'Wrong code too often',
      'Trop de codes incorrects',
      'Code zu oft falsch',
    ),
    PairingStatus.expired => _text(
      'The code has expired',
      'Le code a expiré',
      'Der Code ist abgelaufen',
    ),
    PairingStatus.notStored => _text(
      'Pairing did not work',
      'Le jumelage n’a pas fonctionné',
      'Koppeln hat nicht geklappt',
    ),
    PairingStatus.paired => macPaired,
  };

  /// What to do about it.
  String pairingHint(PairingStatus status) => switch (status) {
    PairingStatus.searching || PairingStatus.waiting => _text(
      'Both devices have to be in the same Wi-Fi. Your data goes directly from the iPhone to the '
          'Mac.',
      'Les deux appareils doivent être sur le même réseau Wi-Fi. Tes données vont '
          'directement de l’iPhone au Mac.',
      'Beide Geräte müssen im selben WLAN sein. Deine Daten gehen direkt vom iPhone zum Mac.',
    ),
    PairingStatus.notFound => _text(
      'Is RunningMate open on the Mac, the connection allowed there, and are both in the same '
          'Wi-Fi? The iPhone also needs access: Settings > Apps > RunningMate > Local Network. The '
          'search goes on.',
      'RunningMate est-il ouvert sur le Mac, la connexion y est-elle autorisée, et les '
          'deux sont-ils sur le même réseau Wi-Fi\u00a0? L’iPhone a aussi besoin d’un '
          'accès\u00a0: Réglages > Apps > RunningMate > Réseau local. La recherche continue.',
      'Ist RunningMate am Mac offen, die Verbindung dort erlaubt, und sind beide im selben WLAN? '
          'Auch das iPhone braucht Zugriff: Einstellungen > Apps > RunningMate > Lokales Netzwerk. '
          'Die Suche läuft weiter.',
    ),
    PairingStatus.wrongCode => _text(
      'Another code was entered on the Mac. Enter the one above there.',
      'Un autre code a été saisi sur le Mac. Saisis-y celui affiché ci-dessus.',
      'Am Mac wurde ein anderer Code eingegeben. Gib dort den von oben ein.',
    ),
    PairingStatus.taken => _text(
      'An iPhone is paired with it. Disconnect that on the Mac first, under Connections.',
      'Un iPhone est jumelé avec lui. Déconnecte-le d’abord sur le Mac, dans '
          'Connexions.',
      'Ein iPhone ist mit ihm gekoppelt. Trenne es zuerst am Mac unter Verbindungen.',
    ),
    PairingStatus.tooManyTries => _text(
      'For safety this code no longer counts. Create a new one.',
      'Par sécurité, ce code n’est plus valable. Crées-en un nouveau.',
      'Zur Sicherheit gilt dieser Code nicht mehr. Erzeuge einen neuen.',
    ),
    PairingStatus.expired => _text(
      'A code is valid for five minutes. Create a new one.',
      'Un code est valable cinq minutes. Crées-en un nouveau.',
      'Ein Code gilt fünf Minuten. Erzeuge einen neuen.',
    ),
    PairingStatus.notStored => _text(
      'This iPhone could not store the connection. Disconnect the iPhone on the Mac under '
          'Connections, then create a new code.',
      'Cet iPhone n’a pas pu enregistrer la connexion. Déconnecte l’iPhone sur le Mac '
          'dans Connexions, puis crée un nouveau code.',
      'Dieses iPhone konnte die Verbindung nicht speichern. Trenne das iPhone am Mac '
          'unter Verbindungen und erzeuge dann einen neuen Code.',
    ),
    PairingStatus.paired => _text(
      'Your activities and details are synced now and whenever you open the app. Where details '
          'differ, you choose first.',
      'Tes activités et tes données sont synchronisées maintenant et à chaque ouverture de '
          'l’app. Là où les données diffèrent, tu choisis d’abord.',
      'Deine Aktivitäten und Angaben werden jetzt und bei jedem Öffnen der App abgeglichen. Wo sich '
          'Angaben unterscheiden, wählst du zuerst.',
    ),
  };

  String get analysis => _text('Analysis', 'Analyse', 'Auswertung');
  String get course => _text('Curves', 'Courbes', 'Verlauf');
  String get speed => _text('Speed', 'Vitesse', 'Geschwindigkeit');
  String get gap => _text('GAP', 'GAP', 'GAP');
  String get paceAndGap =>
      _text('Pace and GAP', 'Allure et GAP', 'Tempo und GAP');
  String get fasterAtTop =>
      _text('faster at the top', 'plus rapide en haut', 'oben schneller');
  String get placeOnCourse => _text(
    'Position on the curves',
    'Position sur les courbes',
    'Stelle im Verlauf',
  );

  /// What the analysis of an activity shows: `Curves, zones, effect and fitness`. Without heart rate
  /// it need not have any training to show, only the effect score the user can give.
  String analysisParts(Recording recording) => !recording.hasHeartRate
      ? _text(
          'Curves and effect score',
          'Courbes et score d’effet',
          'Verlauf und Effekt-Score',
        )
      : recording.hasTrack
      ? _text(
          'Curves, zones, effect and fitness',
          'Courbes, zones, effet et condition',
          'Verlauf, Zonen, Effekt und Fitness',
        )
      : _text(
          'Curves, zones and effect',
          'Courbes, zones et effet',
          'Verlauf, Zonen und Effekt',
        );

  String curveName(CourseCurve curve) => switch (curve) {
    CourseCurve.elevation => elevation,
    CourseCurve.heartRate => heartRate,
    CourseCurve.pace => pace,
    CourseCurve.gap => gap,
    CourseCurve.speed => speed,
  };

  String curveUnit(CourseCurve curve) => switch (curve) {
    CourseCurve.elevation => 'm',
    CourseCurve.heartRate => bpmUnit,
    CourseCurve.pace || CourseCurve.gap => '/km',
    CourseCurve.speed => 'km/h',
  };

  /// A value of [curve] without its unit; a dash if there is none.
  String curveValue(CourseCurve curve, double? value) => switch (curve) {
    _ when value == null => '–',
    CourseCurve.elevation || CourseCurve.heartRate => number(value),
    CourseCurve.pace ||
    CourseCurve.gap => clock(Duration(seconds: (value * 60).round())),
    CourseCurve.speed => number(value, decimals: 1),
  };

  /// `12–58 m`; in words with a value below zero, whose minus would be lost among the dashes.
  String curveRange(CourseCurve curve, double lowest, double highest) =>
      lowest < 0
      ? curveRangeSpoken(curve, lowest, highest)
      : _curveRange(curve, lowest, highest, (from, to) => '$from–$to');

  /// `12 to 58 m`.
  String curveRangeSpoken(CourseCurve curve, double lowest, double highest) =>
      _curveRange(curve, lowest, highest, _fromTo);

  String _curveRange(
    CourseCurve curve,
    double lowest,
    double highest,
    String Function(String from, String to) between,
  ) {
    final from = curveValue(curve, lowest);
    final to = curveValue(curve, highest);
    return '${from == to ? to : between(from, to)} ${curveUnit(curve)}';
  }

  /// A curve for VoiceOver: `Elevation over 8.4 km: 12 to 58 m`.
  String curveSummary(Course course, CourseCurve curve) {
    final (:lowest, :highest) = course.ranges[curve]!;
    final axis = switch (course.meters) {
      final meters? => '${coursePlace(meters, meters)} km',
      null => clock(course.timeAt(1)),
    };
    final name = curveName(curve);
    final range = curveRangeSpoken(curve, lowest, highest);
    return _text(
      '$name over $axis: $range',
      '$name sur $axis\u00a0: $range',
      '$name über $axis: $range',
    );
  }

  /// Kilometres along a route of [length] metres, finer on a short one.
  String coursePlace(double meters, double length) =>
      number(meters / 1000, decimals: length < 1000 ? 2 : 1);

  String afterTime(Duration time) => _text(
    'after ${clock(time)}',
    'après ${clock(time)}',
    'nach ${clock(time)}',
  );

  /// Everything at [position] on the axis for VoiceOver:
  /// `Kilometer 3.6, after 19:33, Elevation 43 m`.
  String courseAt(Course course, double position) => [
    if (course.meters case final meters?)
      _kilometer(coursePlace(meters * position, meters)),
    afterTime(course.timeAt(position)),
    for (final curve in course.curves.keys)
      if (course.valueAt(curve, position) case final value?)
        '${curveName(curve)} ${curveValue(curve, value)} ${curveUnit(curve)}',
  ].join(', ');
  String _kilometer(String place) =>
      _text('Kilometer $place', 'Kilomètre $place', 'Kilometer $place');

  String get heartRateNeeded => _text(
    'Zones and training effect are only there for activities with heart rate.',
    'Les zones et l’effet d’entraînement n’existent que pour les activités avec '
        'fréquence cardiaque.',
    'Zonen und Trainingseffekt gibt es nur für Aktivitäten mit Herzfrequenz.',
  );

  /// If there is one, but only before or after the route.
  String get noHeartRateAlong => _text(
    'No heart rate along the route',
    'Aucune fréquence cardiaque sur le parcours',
    'Keine Herzfrequenz zur Strecke',
  );
  String get heartRateNeededAlong => _text(
    'No measurement fits the points of the route. Without one there are no zones and no training '
        'effect.',
    'Aucune mesure ne correspond aux points du parcours. Sans elle, il n’y a ni zones ni '
        'effet d’entraînement.',
    'Zu den Punkten der Strecke passt keine Messung. Ohne sie gibt es keine Zonen und keinen '
        'Trainingseffekt.',
  );

  /// While route and heart rate of earlier activities are read once, back to [from] so far.
  String readingTraining(DateTime from) => _text(
    'Reading your earlier activities with their heart rate once, back to ${month(from)} so far',
    'Lecture unique de tes activités passées avec leur fréquence cardiaque, jusqu’à '
        '${month(from)} pour l’instant',
    'Deine früheren Aktivitäten werden einmal mit ihrer Herzfrequenz gelesen, bisher zurück bis '
        '${month(from)}',
  );

  String averageBpm(double value) => '$average ${bpm(value)}';
  String get noZoneTimes => _text(
    'The heart rates are too far apart to count the time in each zone.',
    'Les mesures de fréquence cardiaque sont trop espacées pour compter le temps dans '
        'chaque zone.',
    'Die Herzfrequenzen liegen zu weit auseinander, um die Zeit in den Zonen zu zählen.',
  );

  String get trainingEffect =>
      _text('Training effect', 'Effet d’entraînement', 'Trainingseffekt');
  String get aerobic => _text('Aerobic', 'Aérobie', 'Aerob');
  String get anaerobic => _text('Anaerobic', 'Anaérobie', 'Anaerob');

  /// The usual wording of a training effect, by its [effectLevel].
  String effectLevelName(int level) => switch (level) {
    0 => _text('No effect', 'Aucun effet', 'Kein Effekt'),
    1 => _text('Minor', 'Faible', 'Gering'),
    2 => _text('Maintaining', 'Maintien', 'Erhaltend'),
    3 => _text('Improving', 'Amélioration', 'Verbessernd'),
    4 => _text('Highly improving', 'Forte amélioration', 'Stark verbessernd'),
    _ => _text('Overreaching', 'Surcharge', 'Überlastend'),
  };
  String effectSpoken(String name, String value, String level) => _text(
    '$name: $value of 5, $level',
    '$name\u00a0: $value sur 5, $level',
    '$name: $value von 5, $level',
  );
  String get recoveryTime =>
      _text('Recovery time', 'Temps de récupération', 'Erholungszeit');

  /// Whole hours, and whole days above one, as in the desktop app.
  String recovery(double hours) {
    if (hours > 24) return days(hours ~/ 24);
    return hours < 1
        ? _text('less than 1 h', 'moins de 1 h', 'unter 1 Std.')
        : '${number(hours.floor())} $hoursUnit';
  }

  String days(int count) {
    final n = number(count);
    return _plural(count, ('$n day', '$n days'), ('$n jour', '$n jours'), (
      '$n Tag',
      '$n Tage',
    ));
  }

  String get peakEpoc => _text('Peak EPOC', 'Pic d’EPOC', 'EPOC-Spitze');

  String get effectScore =>
      _text('Effect score', 'Score d’effet', 'Effekt-Score');
  String scoreSpoken(int score, int highest, {required bool isEdited}) => [
    _text(
      '$effectScore $score of $highest',
      '$effectScore $score sur $highest',
      '$effectScore $score von $highest',
    ),
    if (isEdited) editedMark,
  ].join(', ');

  /// On a score the user corrected.
  String get editedMark => _text('Edited', 'Modifié', 'Bearbeitet');
  String get correctEffectScore => _text(
    'Correct the effect score',
    'Corriger le score d’effet',
    'Effekt-Score korrigieren',
  );

  /// The choice that takes a correction back.
  String withoutCorrection(int? calculated) => calculated == null
      ? _text('No effect score', 'Aucun score d’effet', 'Kein Effekt-Score')
      : _text(
          'Calculated: $calculated',
          'Calculé\u00a0: $calculated',
          'Berechnet: $calculated',
        );

  /// Why none was calculated.
  String noEffectScore({required bool hasHeartRate}) => hasHeartRate
      ? _text(
          'The effect score needs a route with altitude.',
          'Le score d’effet nécessite un parcours avec altitude.',
          'Den Effekt-Score gibt es nur mit einer Strecke mit Höhe.',
        )
      : _text(
          'The effect score is only calculated with heart rate and a route with altitude.',
          'Le score d’effet n’est calculé qu’avec la fréquence cardiaque et un parcours avec altitude.',
          'Der Effekt-Score wird nur mit Herzfrequenz und einer Strecke mit Höhe berechnet.',
        );

  /// What a score from 1 to 12 means, as in the desktop app.
  String aboutScore(int score) => switch (score) {
    <= 1 => _text(
      'Recovery – minimal training stimulus, good for recovery.',
      'Récupération – stimulation minimale, idéal pour récupérer.',
      'Erholung – minimale Trainingsreize, gut zur Regeneration.',
    ),
    2 => _text(
      'Recovery – very light effort, maintains fitness but doesn’t improve it.',
      'Récupération – effort très léger, entretient la condition sans l’améliorer.',
      'Erholung – sehr leichte Belastung, erhält die Fitness, verbessert sie aber nicht.',
    ),
    3 => _text(
      'Base – light training, improves basic endurance.',
      'Base – entraînement léger, améliore l’endurance de base.',
      'Grundlage – leichtes Training, verbessert die Grundausdauer.',
    ),
    4 => _text(
      'Base – moderate training, beneficial for building endurance.',
      'Base – entraînement modéré, utile pour développer l’endurance.',
      'Grundlage – mäßiges Training, förderlich für den Ausdaueraufbau.',
    ),
    5 => _text(
      'Base – strong endurance training, prepares for harder sessions.',
      'Base – entraînement d’endurance soutenu, prépare à des séances plus dures.',
      'Grundlage – kräftiges Ausdauertraining, bereitet auf härtere Einheiten vor.',
    ),
    6 => _text(
      'Tempo – improves aerobic capacity and sustainable speed.',
      'Tempo – améliore la capacité aérobie et la vitesse que tu peux tenir.',
      'Tempo – verbessert die aerobe Kapazität und die dauerhaft haltbare Geschwindigkeit.',
    ),
    7 => _text(
      'Tempo – effective for increasing endurance performance.',
      'Tempo – efficace pour augmenter les performances d’endurance.',
      'Tempo – effektiv zur Steigerung der Ausdauerleistung.',
    ),
    8 => _text(
      'Threshold – high-intensity effort, enhances lactate threshold.',
      'Seuil – effort de haute intensité, améliore le seuil lactique.',
      'Schwelle – hochintensive Anstrengung, verbessert die Laktatschwelle.',
    ),
    9 => _text(
      'Threshold – very strong training effect, challenging but sustainable.',
      'Seuil – effet d’entraînement très fort, exigeant mais tenable.',
      'Schwelle – sehr starker Trainingseffekt, fordernd, aber durchhaltbar.',
    ),
    10 => _text(
      'VO2max – near-maximal effort, improves oxygen utilization.',
      'VO2max – effort presque maximal, améliore l’utilisation de l’oxygène.',
      'VO2max – nahezu maximale Anstrengung, verbessert die Sauerstoffverwertung.',
    ),
    11 => _text(
      'VO2max – very high intensity, excellent for performance gains.',
      'VO2max – intensité très élevée, excellent pour progresser.',
      'VO2max – sehr hohe Intensität, ausgezeichnet für Leistungssteigerungen.',
    ),
    _ => _text(
      'Anaerobic – extreme effort, boosts speed and explosive power.',
      'Anaérobie – effort extrême, augmente la vitesse et l’explosivité.',
      'Anaerob – extreme Anstrengung, steigert Geschwindigkeit und Explosivkraft.',
    ),
  };

  /// What the training effect was calculated with instead of a missing detail, and where the VO2max
  /// comes from.
  List<String> effectNotes(
    HeartRateBasis basis,
    Vo2max? vo2max, {
    required bool fromSplits,
  }) => [
    ?switch (basis.maximumSource) {
      HeartRangeSource.entered => null,
      HeartRangeSource.ageAndSex => _text(
        'Maximum heart rate estimated from age and sex: ${bpm(basis.maximum.toDouble())}.',
        'FC maximale estimée d’après l’âge et le sexe\u00a0: ${bpm(basis.maximum.toDouble())}.',
        'Maximalpuls aus Alter und Geschlecht geschätzt: ${bpm(basis.maximum.toDouble())}.',
      ),
      HeartRangeSource.fallback => _text(
        'Maximum heart rate assumed: ${bpm(basis.maximum.toDouble())}.',
        'FC maximale supposée\u00a0: ${bpm(basis.maximum.toDouble())}.',
        'Maximalpuls angenommen: ${bpm(basis.maximum.toDouble())}.',
      ),
    },
    if (!basis.restingIsKnown)
      _text(
        'Resting heart rate assumed: ${bpm(basis.resting.toDouble())}.',
        'FC au repos supposée\u00a0: ${bpm(basis.resting.toDouble())}.',
        'Ruhepuls angenommen: ${bpm(basis.resting.toDouble())}.',
      ),
    ?switch (vo2max) {
      (:final value, source: Vo2maxSource.appleHealth) => _text(
        'VO2max ${number(value, decimals: 1)} from Apple Health.',
        'VO2max ${number(value, decimals: 1)} d’Apple Health.',
        'VO2max ${number(value, decimals: 1)} aus Apple Health.',
      ),
      (:final value, source: Vo2maxSource.heartRate) => _text(
        'VO2max ${number(value, decimals: 1)}, estimated from heart rate.',
        'VO2max ${number(value, decimals: 1)}, estimée d’après la FC.',
        'VO2max ${number(value, decimals: 1)}, aus dem Puls geschätzt.',
      ),
      null => _text(
        'Rated for an average fitness, as there is no VO2max.',
        'Évalué pour une condition moyenne, car il n’y a pas de VO2max.',
        'Bewertet für eine durchschnittliche Fitness, weil es keine VO2max gibt.',
      ),
    },
    if (fromSplits)
      _text(
        'Calculated from averages per kilometre section, as the points of the route are too far '
            'apart.',
        'Calculé à partir de moyennes par kilomètre, car les points du parcours sont trop '
            'espacés.',
        'Berechnet aus Durchschnitten je Kilometerabschnitt, weil die Punkte der Strecke zu weit '
            'auseinander liegen.',
      ),
  ];

  String get fitnessTrend =>
      _text('Fitness trend', 'Tendance de la condition', 'Fitness-Trend');

  /// `90 days`, and with their end if that is not [today]: `90 days to Nov 3`.
  String trendDays(int days, DateTime end, DateTime today) {
    final count = this.days(days);
    if (end == today) return count;
    final last = _dayAndYear(end, today);
    return _text(
      '$count to $last',
      '$count jusqu’au $last',
      '$count bis $last',
    );
  }

  String _dayAndYear(DateTime day, DateTime today) => day.year == today.year
      ? dayAndMonth(day)
      : DateFormat.yMMMd(_locale).format(day);
  String get fitness => _text('Fitness', 'Condition', 'Fitness');
  String get fatigue => _text('Fatigue', 'Fatigue', 'Ermüdung');
  String get form => _text('Form', 'Forme', 'Form');

  /// `+12`, `−12` or `0`.
  String signed(double value) {
    final size = number(value.abs());
    return size == '0' ? size : '${value > 0 ? '+' : '−'}$size';
  }

  /// The charts of the trend for VoiceOver.
  String fitnessChart(int days) => _text(
    'Fitness and fatigue over ${this.days(days)}',
    'Condition et fatigue sur ${this.days(days)}',
    'Fitness und Ermüdung über ${this.days(days)}',
  );
  String formChart(int days) => _text(
    'Form over ${this.days(days)}',
    'Forme sur ${this.days(days)}',
    'Form über ${this.days(days)}',
  );
  String shortMonth(DateTime day) => DateFormat.MMM(_locale).format(day);

  String formZone(FormZone zone) => switch (zone) {
    FormZone.highRisk => _text('High risk', 'Risque élevé', 'Hohes Risiko'),
    FormZone.optimal => _text('Optimal', 'Optimale', 'Optimal'),
    FormZone.grey => _text('Grey zone', 'Zone grise', 'Graue Zone'),
    FormZone.fresh => _text('Fresh', 'Reposé', 'Frisch'),
    FormZone.transition => _text('Transition', 'Transition', 'Übergang'),
  };
  String aboutFormZone(FormZone zone) => switch (zone) {
    FormZone.highRisk => _text(
      'Your fatigue is far above your fitness.',
      'Ta fatigue dépasse largement ta condition.',
      'Deine Ermüdung liegt weit über deiner Fitness.',
    ),
    FormZone.optimal => _text(
      'Your fitness grows.',
      'Ta condition progresse.',
      'Deine Fitness wächst.',
    ),
    FormZone.grey => _text(
      'You are keeping your fitness.',
      'Tu maintiens ta condition.',
      'Du hältst deine Fitness.',
    ),
    FormZone.fresh => _text(
      'You are recovered and fit.',
      'Tu as bien récupéré et tu es en forme.',
      'Du bist erholt und fit.',
    ),
    FormZone.transition => _text(
      'You are well recovered. Without training your fitness drops.',
      'Tu as très bien récupéré. Sans entraînement, ta condition baisse.',
      'Du bist sehr erholt. Ohne Training sinkt deine Fitness.',
    ),
  };

  /// Why an activity is not in the trend.
  String get notInTrend => _text(
    'This activity does not count here, as it has no heart rate.',
    'Cette activité ne compte pas ici, car elle n’a pas de fréquence cardiaque.',
    'Diese Aktivität zählt hier nicht mit, weil sie keine Herzfrequenz hat.',
  );
  String get openMap => _text('Open map', 'Ouvrir la carte', 'Karte öffnen');

  String get mapData =>
      _text('Map data', 'Données cartographiques', 'Kartendaten');

  /// Who made the data of the map; its licence asks for this.
  String get openStreetMapContributors => _text(
    '© OpenStreetMap contributors',
    '© contributeurs d’OpenStreetMap',
    '© OpenStreetMap-Mitwirkende',
  );
  String get close => _text('Close', 'Fermer', 'Schließen');
  String get pageNotOpened => _text(
    'The page could not be opened.',
    'Impossible d’ouvrir la page.',
    'Die Seite konnte nicht geöffnet werden.',
  );
  String get about => _text('About', 'À propos', 'Über die App');
  String get version => _text('Version', 'Version', 'Version');
  String get font => _text('Font', 'Police', 'Schrift');
  String get openSourceLicences => _text(
    'Open-source licences',
    'Licences open source',
    'Open-Source-Lizenzen',
  );

  /// `Thu, Dec 24 · 7:12 AM`, in German without `Uhr`.
  String shortDayAndTime(DateTime time) =>
      '${shortDay(time)} · ${timeOfDay(time)}';
  String get climb => _text('Climb', 'Montée', 'Aufstieg');

  /// What the colours of a route go by.
  String routeValue(CourseCurve curve) => switch (curve) {
    CourseCurve.elevation => elevation,
    CourseCurve.heartRate => pulse,
    CourseCurve.pace || CourseCurve.gap || CourseCurve.speed => pace,
  };

  /// The ends of the colours of a route, from [low] to [high]: `slow 6:44` and `4:40 fast`, or
  /// `118 bpm` and `168 bpm`.
  (String, String) routeScale(CourseCurve curve, double low, double high) {
    String value(double end) => switch (curve) {
      CourseCurve.pace || CourseCurve.gap => curveValue(curve, end),
      _ => '${curveValue(curve, end)} ${curveUnit(curve)}',
    };
    return switch (curve) {
      CourseCurve.pace || CourseCurve.gap || CourseCurve.speed => (
        _text(
          'slow ${value(low)}',
          'lent ${value(low)}',
          'langsam ${value(low)}',
        ),
        _text(
          '${value(high)} fast',
          '${value(high)} rapide',
          '${value(high)} schnell',
        ),
      ),
      CourseCurve.elevation ||
      CourseCurve.heartRate => (value(low), value(high)),
    };
  }

  String get map => _text('Map', 'Carte', 'Karte');
  String get loadMap => _text(
    'Load the map from the internet',
    'Charger la carte depuis Internet',
    'Karte aus dem Internet laden',
  );
  String get loadMapHint => _text(
    'OpenFreeMap then sees which area you look at, not your route. Off, you only see what is stored.',
    'OpenFreeMap voit alors quelle région tu regardes, pas ton parcours. Si c’est '
        'désactivé, tu ne vois que ce qui est enregistré.',
    'OpenFreeMap sieht dann, welche Gegend du ansiehst, nicht deine Strecke. Ausgeschaltet siehst du '
        'nur, was schon gespeichert ist.',
  );
  String get loadMapTitle =>
      _text('Load the map?', 'Charger la carte\u00a0?', 'Karte laden?');
  String get loadMapQuestion => _text(
    'RunningMate would load the maps of your activities from OpenFreeMap, also for the previews. '
        'OpenFreeMap then sees your IP address and which area you look at, often the one around your '
        'home. Your route itself stays on this iPhone. You can change this at any time under '
        'More > Settings.',
    'RunningMate chargerait les cartes de tes activités depuis OpenFreeMap, aussi pour '
        'les aperçus. OpenFreeMap voit alors ton adresse IP et la région que tu regardes, '
        'souvent celle autour de chez toi. Ton parcours lui-même reste sur cet iPhone. Tu '
        'peux changer cela à tout moment sous Plus > Réglages.',
    'RunningMate würde die Karten zu deinen Aktivitäten von OpenFreeMap laden, auch für die '
        'Vorschaubilder. OpenFreeMap sieht dann deine IP-Adresse und welche Gegend du ansiehst, oft '
        'die um deine Wohnung. Die Strecke selbst bleibt auf diesem iPhone. Du kannst das jederzeit '
        'unter Mehr > Einstellungen ändern.',
  );
  String get loadMapYes =>
      _text('Load the map', 'Charger la carte', 'Karte laden');
  String get loadMapNo =>
      _text('Only the route', 'Parcours seul', 'Nur die Strecke');

  String get noActivity =>
      _text('No activity', 'Aucune activité', 'Keine Aktivität');
  String get noActivityThatDay => _text(
    'RunningMate found none in Apple Health for this day.',
    'RunningMate n’en a trouvé aucune dans Apple Health pour ce jour.',
    'RunningMate hat für diesen Tag keine in Apple Health gefunden.',
  );
  String maximum(double bpm) {
    final value = this.bpm(bpm);
    return _text('Max. $value', 'Max. $value', 'Max. $value');
  }

  /// The heart rate curve for VoiceOver.
  String heartRateCurve(Duration length, double lowest, double highest) {
    final (low, high) = (number(lowest), bpm(highest));
    final range = bpm(lowest) == high ? high : _fromTo(low, high);
    return _text(
      'Heart rate over ${clock(length)}: $range',
      'Fréquence cardiaque sur ${clock(length)}\u00a0: $range',
      'Herzfrequenz über ${clock(length)}: $range',
    );
  }

  String heartRateFrom(String source) => _text(
    'Heart rate measured by $source',
    'Fréquence cardiaque mesurée par $source',
    'Herzfrequenz gemessen von $source',
  );

  /// The drawing of a route for VoiceOver.
  /// [passes] are the segments marked on it.
  String routeShape(int points, int parts, {List<Passed> passes = const []}) {
    final marked = {
      for (final (:number, :segment, effort: _) in passes)
        '$number ${segment.title}',
    };
    final shape = _routeShape(points, parts);
    if (marked.isEmpty) return shape;
    final names = marked.join(', ');
    return _text(
      '$shape, segments: $names',
      '$shape, segments\u00a0: $names',
      '$shape, Abschnitte: $names',
    );
  }

  String _routeShape(int points, int parts) => points == 1
      ? _text(
          'Route with a single point',
          'Parcours avec un seul point',
          'Strecke mit nur einem Punkt',
        )
      : parts == 1
      ? _text('Shape of the route', 'Tracé du parcours', 'Verlauf der Strecke')
      : _text(
          'Shape of the route, with gaps in the recording',
          'Tracé du parcours, avec des interruptions dans l’enregistrement',
          'Verlauf der Strecke, mit Lücken in der Aufzeichnung',
        );

  /// A day of a calendar for VoiceOver: `Thursday, December 24, today, 1 activity`.
  /// [activities] is null while it is not known.
  String calendarDay(
    DateTime day,
    int? activities, {
    bool isToday = false,
    int distanceMeters = 0,
    bool hasNew = false,
    List<SessionStatus> sessions = const [],
  }) => [
    DateFormat.MMMMEEEEd(_locale).format(day),
    if (isToday) today,
    if (activities != null) activityCount(activities),
    if (distanceMeters > 0) '${totalDistance(distanceMeters)} km',
    if (hasNew) newMarkSpoken,
    ?trainingOfDay(sessions),
  ].join(', ');

  String kindName(HealthKind kind) => switch (kind) {
    HealthKind.workouts => workouts,
    HealthKind.routes => _text('Routes', 'Parcours', 'Strecken'),
    HealthKind.restingHeartRate => _text(
      'Resting heart rate',
      'FC au repos',
      'Ruhepuls',
    ),
    HealthKind.hrv => _text('HRV', 'VFC', 'HRV'),
    HealthKind.sleep => _text('Sleep', 'Sommeil', 'Schlaf'),
    HealthKind.weight => _text('Weight', 'Poids', 'Gewicht'),
    HealthKind.vo2max => _text('VO2max', 'VO2max', 'VO2max'),
    HealthKind.steps => _text('Steps', 'Pas', 'Schritte'),
    HealthKind.heartRate => heartRate,
  };

  String sport(String sport) {
    final (english, french, german) = sportNames[sport] ?? sportNames['other']!;
    return _text(english, french, german);
  }

  /// What the user calls the activity, else its sport.
  String titleOf(Workout activity) =>
      activity.caption[CaptionPart.title] ?? sport(activity.sport);

  /// The same where there is only a part of a line for it.
  String shortTitleOf(Workout activity) {
    const most = 28;
    final title = titleOf(activity).characters;
    return title.length > most
        ? '${title.take(most - 1).string.trimRight()}…'
        : title.string;
  }

  /// To tell the activities of a day apart: the title, else sport and distance, or duration without
  /// one.
  String activityName(Workout activity) =>
      activity.caption.containsKey(CaptionPart.title)
      ? shortTitleOf(activity)
      : [
          sport(activity.sport),
          switch (activity.distanceMeters) {
            final distance? => kilometers(distance),
            null => clock(activity.duration),
          },
        ].join(' · ');

  String get previousActivity =>
      _text('Previous activity', 'Activité précédente', 'Vorige Aktivität');
  String get nextActivity =>
      _text('Next activity', 'Activité suivante', 'Nächste Aktivität');

  /// A position as VoiceOver says it; written as `2/3` it would be read as a fraction.
  String positionOf(int position, int count) => _text(
    '$position of $count',
    '$position sur $count',
    '$position von $count',
  );

  String get titleAndDescription => _text(
    'Title and description',
    'Titre et description',
    'Titel und Beschreibung',
  );
  String get editTitleAndDescription => _text(
    'Edit title and description',
    'Modifier le titre et la description',
    'Titel und Beschreibung bearbeiten',
  );
  String captionPart(CaptionPart part) => switch (part) {
    CaptionPart.title => _text('Title', 'Titre', 'Titel'),
    CaptionPart.comment => _text('Description', 'Description', 'Beschreibung'),
    CaptionPart.effectScore => effectScore,
  };

  String number(num value, {int decimals = 0}) =>
      NumberFormat.decimalPatternDigits(
        locale: _locale,
        decimalDigits: decimals,
      ).format(value);

  /// A number with a point as it is typed in this language.
  String withDecimalSign(String number) => number.replaceFirst(
    '.',
    NumberFormat.decimalPattern(_locale).symbols.DECIMAL_SEP,
  );

  String dayAndTime(DateTime time) => '${shortDay(time)} · ${atTime(time)}';

  /// `45%`, in French and German with a space before the sign. [share] is from 0 to 1.
  String percent(double share) =>
      NumberFormat.percentPattern(_locale).format(share);

  /// `December 2026`, within a sentence.
  String month(DateTime day) => DateFormat.yMMMM(_locale).format(day);

  /// [month] as a title.
  String monthTitle(DateTime day) => _capitalized(month(day));

  /// `Mon`, in German `Mo`.
  String weekday(DateTime day) => DateFormat('ccc', _locale).format(day);
  String inKilometers(int meters) => number(meters / 1000, decimals: 2);
  String kilometers(int meters) => '${inKilometers(meters)} km';
  String get bpmUnit => _text('bpm', 'bpm', 'S/min');
  String bpm(double value) => '${number(value)} $bpmUnit';

  /// As a stopwatch shows it: `1:02:03` or `42:07`.
  String clock(Duration duration) {
    String two(int value) => value.toString().padLeft(2, '0');
    final minutes = duration.inMinutes.remainder(60);
    final seconds = two(duration.inSeconds.remainder(60));
    return duration.inHours > 0
        ? '${duration.inHours}:${two(minutes)}:$seconds'
        : '$minutes:$seconds';
  }

  String get steps => kindName(HealthKind.steps);
  String get sleep => kindName(HealthKind.sleep);
  String get everyday => _text('Everyday', 'Quotidien', 'Alltag');
  String get training => _text('Training', 'Entraînement', 'Training');
  String get usual => _text('usual', 'habituel', 'üblich');
  String get measures => _text('Measurements', 'Mesures', 'Messwerte');
  String get yourUsualRange =>
      _text('your usual range', 'ta plage habituelle', 'dein üblicher Bereich');
  String get usualRange =>
      _text('usual range', 'plage habituelle', 'üblicher Bereich');
  String get againstLastWeek => _text(
    'Average, against the week before',
    'Moyenne, par rapport à la semaine précédente',
    'Schnitt, gegen Vorwoche',
  );

  /// The usual steps next to those of a day: up to [until], or of the whole day if that is null.
  /// [isToday] calls it now.
  String usualStepsLabel(DateTime? until, {required bool isToday}) =>
      until == null
      ? _text('usual for a day', 'habituel sur un jour', 'üblich am Tag')
      : isToday
      ? _text('usual until now', 'habituel jusqu’ici', 'üblich bis jetzt')
      : _text(
          'usual until ${atTime(until)}',
          'habituel jusqu’à ${atTime(until)}',
          'üblich bis ${atTime(until)}',
        );

  /// The usual steps rounded to the next [to], as they are only an average.
  String rounded(double steps, {required int to}) =>
      number((steps / to).round() * to);

  /// `10.5k` steps above a bar.
  String thousands(int steps) => '${number(steps / 1000, decimals: 1)}k';

  String usualAbout(String steps) =>
      _text('usual $steps', 'habituel\u00a0: $steps', 'üblich $steps');
  String get stepsOnAverage =>
      _text('steps on average', 'pas en moyenne', 'Schritte im Schnitt');
  String get inTotal => _text('in total', 'au total', 'gesamt');

  static int _decimals(HealthKind kind) => switch (kind) {
    HealthKind.weight || HealthKind.vo2max => 1,
    _ => 0,
  };

  /// A value of [kind] as `DailyHistory` has it, without its unit: sleep as `7 h 05`.
  String measure(HealthKind kind, double value) {
    if (kind != HealthKind.sleep) {
      return number(value, decimals: _decimals(kind));
    }
    final minutes = value.round();
    return '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
  }

  /// Empty for a kind without one.
  String measureUnit(HealthKind kind) => switch (kind) {
    HealthKind.sleep => 'min',
    HealthKind.restingHeartRate => bpmUnit,
    HealthKind.hrv => 'ms',
    HealthKind.weight => 'kg',
    _ => '',
  };

  String measureWithUnit(HealthKind kind, double value) =>
      '${measure(kind, value)} ${measureUnit(kind)}'.trim();

  /// `+3`, `−9 min` or `same`.
  String change(HealthKind kind, double change) {
    final size = number(change.abs(), decimals: _decimals(kind));
    if (size == number(0, decimals: _decimals(kind))) {
      return _text('same', 'identique', 'gleich');
    }
    return '${change > 0 ? '+' : '−'}$size'
        '${kind == HealthKind.sleep ? ' min' : ''}';
  }

  String position(Position position) => switch (position) {
    Position.below => _text(
      'lower than usual',
      'plus bas que d’habitude',
      'niedriger als üblich',
    ),
    Position.within => _text('as usual', 'comme d’habitude', 'wie üblich'),
    Position.above => _text(
      'higher than usual',
      'plus haut que d’habitude',
      'höher als üblich',
    ),
  };
  String lastMeasured(DateTime day, DateTime today) => _text(
    'last ${dayTitle(day, today)}',
    'mesuré ${dayTitle(day, today)}',
    'zuletzt ${dayTitle(day, today)}',
  );

  String get noValuesHere => _text(
    'No values in this time',
    'Aucune valeur sur cette période',
    'Keine Werte in diesem Zeitraum',
  );
  String averageIn(DateTime month) {
    final name = DateFormat.MMMM(_locale).format(month);
    return _text('Average in $name', 'Moyenne en $name', 'Schnitt im $name');
  }

  String get average => _text('Average', 'Moyenne', 'Schnitt');
  String get highest => _text('Highest', 'Maximum', 'Höchster');
  String get lowest => _text('Lowest', 'Minimum', 'Niedrigster');
  String get changeLabel => _text('Change', 'Évolution', 'Veränderung');
  String get toMonthBefore => _text(
    'to the month before',
    'par rapport au mois précédent',
    'zum Vormonat',
  );
  String get showTrend =>
      _text('Show trend', 'Afficher la tendance', 'Trend anzeigen');
  String get trends => _text('Trends', 'Tendances', 'Trends');
  String get whatItMeans => _text(
    'What the value means',
    'Ce que signifie la valeur',
    'Was der Wert bedeutet',
  );
  String get valuesExplained =>
      _text('Values explained', 'Valeurs expliquées', 'Werte erklärt');

  String span(TrendSpan span) => switch (span) {
    TrendSpan.month => _text('1 month', '1 mois', '1 Monat'),
    TrendSpan.quarter => _text('3 months', '3 mois', '3 Monate'),
    TrendSpan.halfYear => _text('6 months', '6 mois', '6 Monate'),
    TrendSpan.year => _text('1 year', '1 an', '1 Jahr'),
  };

  /// `7 days to today` or `7 days to Nov 3`.
  String daysUpTo(int days, DateTime day, DateTime today) {
    final count = this.days(days);
    final last = dayAndMonth(day);
    return day == today
        ? _text(
            '$count to today',
            '$count jusqu’à aujourd’hui',
            '$count bis heute',
          )
        : _text('$count to $last', '$count jusqu’au $last', '$count bis $last');
  }

  String dayAndMonth(DateTime day) => DateFormat.MMMd(_locale).format(day);
  String averageOver(int days) => _text(
    '${number(days)}-day average',
    'Moyenne sur ${this.days(days)}',
    '${number(days)}-Tage-Schnitt',
  );
  String get singleDays =>
      _text('single days', 'jours individuels', 'einzelne Tage');
  String get onFoot =>
      _text('Running and walking', 'Course et marche', 'Laufen und Gehen');
  String get kilometersPerWeek =>
      _text('km per week', 'km par semaine', 'km pro Woche');
  String get dayOfTrend =>
      _text('Day of the trend', 'Jour de la tendance', 'Tag im Verlauf');

  /// The steps of a day for VoiceOver: `12,669 steps, 640 everyday, 12,029 training`.
  String stepsSpoken(DaySteps steps, {required bool isSplit}) => [
    stepCount(steps.total),
    if (isSplit) ...[
      '$everyday ${number(steps.everyday)}',
      '$training ${number(steps.training)}',
    ],
  ].join(', ');

  String stepCount(int count) {
    final n = number(count);
    return _plural(count, ('$n step', '$n steps'), ('$n pas', '$n pas'), (
      '$n Schritt',
      '$n Schritte',
    ));
  }

  /// The course of a day for VoiceOver; [asleep] is null without sleep.
  String courseOfDay(
    String? steps,
    double? asleep,
    List<(Workout, TimeRange)> activities,
  ) => [
    ?steps,
    if (asleep != null) '$sleep ${measureWithUnit(HealthKind.sleep, asleep)}',
    for (final (activity, (:from, :to)) in activities)
      _during(activity, from, to),
  ].join(', ');

  /// A day with its value for VoiceOver; [value] is null without one.
  String dayWithValue(DateTime day, String? value, {bool isToday = false}) => [
    DateFormat.MMMMEEEEd(_locale).format(day),
    if (isToday) today,
    ?value,
  ].join(', ');

  /// The curve of a trend for VoiceOver.
  String trendSummary(HealthKind kind, double lowest, double highest) =>
      '${kindName(kind)} '
      '${_fromTo(measure(kind, lowest), measureWithUnit(kind, highest))}';

  String get goals => _text('Goals', 'Objectifs', 'Ziele');
  String get goalsSynced => _text(
    'Synced with your Mac',
    'Synchronisés avec ton Mac',
    'Mit deinem Mac abgeglichen',
  );
  String get noGoals =>
      _text('No goals yet', 'Pas encore d’objectifs', 'Noch keine Ziele');
  String get noGoalsHint => _text(
    'You set your goals yourself: distance, time, climb, activities or steps, in the period that '
        'suits you.',
    'Tu fixes toi-même tes objectifs\u00a0: distance, temps, dénivelé, activités ou pas, sur la '
        'période qui te convient.',
    'Du setzt dir deine Ziele selbst: Distanz, Zeit, Höhenmeter, Aktivitäten oder Schritte, in dem '
        'Zeitraum, der zu dir passt.',
  );
  String get newGoal => _text('New goal', 'Nouvel objectif', 'Neues Ziel');
  String get editGoal =>
      _text('Edit goal', 'Modifier l’objectif', 'Ziel bearbeiten');
  String get createGoal =>
      _text('Create goal', 'Créer l’objectif', 'Ziel anlegen');
  String get deleteGoal =>
      _text('Delete goal', 'Supprimer l’objectif', 'Ziel löschen');
  String get deleteGoalQuestion =>
      _text('Delete goal?', 'Supprimer l’objectif\u00a0?', 'Ziel löschen?');

  /// What deleting does. Steps have no stars, and only a Mac that keeps the goals, too, loses it.
  String deleteGoalHint({required bool hasStars, required bool isShared}) =>
      switch ((hasStars, isShared)) {
        (true, true) => _text(
          'The goal and its stars go, on the Mac, too. Your activities stay.',
          'L’objectif et ses étoiles disparaissent, sur le Mac aussi. Tes activités restent.',
          'Das Ziel und seine Sterne verschwinden, auch auf dem Mac. Deine Aktivitäten bleiben.',
        ),
        (true, false) => _text(
          'The goal and its stars go. Your activities stay.',
          'L’objectif et ses étoiles disparaissent. Tes activités restent.',
          'Das Ziel und seine Sterne verschwinden. Deine Aktivitäten bleiben.',
        ),
        (false, true) => _text(
          'The goal goes, on the Mac, too. Your steps stay.',
          'L’objectif disparaît, sur le Mac aussi. Tes pas restent.',
          'Das Ziel verschwindet, auch auf dem Mac. Deine Schritte bleiben.',
        ),
        (false, false) => _text(
          'The goal goes. Your steps stay.',
          'L’objectif disparaît. Tes pas restent.',
          'Das Ziel verschwindet. Deine Schritte bleiben.',
        ),
      };
  String get delete => _text('Delete', 'Supprimer', 'Löschen');
  String get save => _text('Save', 'Enregistrer', 'Speichern');
  String get edit => _text('Edit', 'Modifier', 'Bearbeiten');
  String get restore => _text('Restore', 'Restaurer', 'Wiederherstellen');
  String get showArchived => _text(
    'Show archived',
    'Afficher les objectifs archivés',
    'Archivierte zeigen',
  );
  String get yourGoal => _text('Your goal', 'Ton objectif', 'Dein Ziel');

  /// What to enter next for a goal.
  String goalGap(GoalGap gap) => switch (gap) {
    GoalGap.metric => _text(
      'What do you want to reach?',
      'Que veux-tu atteindre\u00a0?',
      'Was möchtest du erreichen?',
    ),
    GoalGap.target => _text(
      'Enter a target',
      'Indique une valeur cible',
      'Gib einen Zielwert ein',
    ),
    GoalGap.span => _text(
      'Choose a period',
      'Choisis une période',
      'Wähle einen Zeitraum',
    ),
    GoalGap.days => _text(
      'Enter 1 to ${number(GoalDraft.mostDays)} days',
      'Indique de 1 à ${number(GoalDraft.mostDays)} jours',
      'Gib 1 bis ${number(GoalDraft.mostDays)} Tage ein',
    ),
  };
  String get goalFor => _text('Goal for', 'Objectif pour', 'Ziel für');
  String goalMetric(GoalMetric metric) => switch (metric) {
    GoalMetric.distance => distance,
    GoalMetric.duration => _text('Time', 'Temps', 'Zeit'),
    GoalMetric.elevation => elevationGain,
    GoalMetric.count => workouts,
    GoalMetric.steps => steps,
  };

  /// Beside the value while it is entered; times are in hours.
  String goalUnit(GoalMetric metric) => switch (metric) {
    GoalMetric.distance => 'km',
    GoalMetric.duration => _text('h', 'h', 'Std.'),
    GoalMetric.elevation => 'm',
    GoalMetric.count || GoalMetric.steps => '',
  };
  String get goalSport => _text('Sport', 'Sport', 'Sportart');
  String goalSportName(GoalSport sport) => switch (sport) {
    GoalSport.all => _text('All', 'Tous', 'Alle'),
    GoalSport.running => this.sport('running'),
    GoalSport.cycling => this.sport('biking'),
    GoalSport.walking => this.sport('walking'),
  };
  String get target => _text('Target', 'Valeur cible', 'Zielwert');
  String get counted => _text('Counted', 'Décompte', 'Gezählt');
  String get allTogether =>
      _text('All together', 'Toutes ensemble', 'Alle zusammen');
  String get inOneActivity =>
      _text('In one activity', 'En une activité', 'In einer Aktivität');
  String get timeLimit => _text('Time limit', 'Temps limite', 'Zeitlimit');
  String get optional => _text('Optional', 'Facultatif', 'Freiwillig');
  String get noLimit => _text('none', 'aucun', 'ohne');
  String goalSpan(GoalSpan span) => switch (span) {
    GoalSpan.day => dayPeriod,
    GoalSpan.week => weekPeriod,
    GoalSpan.month => monthPeriod,
    GoalSpan.year => _text('Year', 'Année', 'Jahr'),
    GoalSpan.days => _text('Number of days', 'Nombre de jours', 'Anzahl Tage'),
    GoalSpan.open => _text('No period', 'Sans période', 'Kein Zeitraum'),
  };
  String get repeat => _text('Repeat', 'Répéter', 'Wiederholen');
  String get repeatHint => _text(
    'Starts over in every period',
    'Recommence à chaque période',
    'Beginnt in jedem Zeitraum neu',
  );
  String get goalStart => _text('Start', 'Début', 'Start');
  String get goalEnd => _text('End', 'Fin', 'Ende');
  String get noEndDate =>
      _text('No end date', 'Sans date de fin', 'Kein Enddatum');

  /// `Today`, `Mon, Oct 5` or `Oct 5, 2025`.
  String goalDay(DateTime day, DateTime today) => day == today
      ? _text('Today', 'Aujourd’hui', 'Heute')
      : day.year == today.year
      ? shortDay(day)
      : _dayAndYear(day, today);

  /// For VoiceOver: a button beside the value of [name].
  String lessOf(String name) =>
      _text('Decrease: $name', 'Diminuer\u00a0: $name', '$name verringern');
  String moreOf(String name) =>
      _text('Increase: $name', 'Augmenter\u00a0: $name', '$name erhöhen');

  /// Below a goal that was reached in the day, week or month on the screen.
  String reachedOn(DateTime? day) => day == null
      ? periodsReached
      : _text(
          'Reached on ${shortDay(day)}',
          'Atteint le ${shortDay(day)}',
          'Erreicht am ${shortDay(day)}',
        );

  /// Below a goal an activity of [sport] reached.
  String reachedWith(String sport) => switch (sportFamily(sport)) {
    SportFamily.running => _text(
      'Reached with this run',
      'Atteint avec cette course',
      'Mit diesem Lauf erreicht',
    ),
    SportFamily.cycling => _text(
      'Reached with this ride',
      'Atteint avec cette sortie à vélo',
      'Mit dieser Radfahrt erreicht',
    ),
    SportFamily.walking => _text(
      'Reached with this walk',
      'Atteint avec cette marche',
      'Mit diesem Spaziergang erreicht',
    ),
    SportFamily.other => _text(
      'Reached with this activity',
      'Atteint avec cette activité',
      'Mit dieser Aktivität erreicht',
    ),
  };

  /// For VoiceOver: the star of an activity.
  String starFor(List<Goal> goals) {
    final names = [for (final goal in goals) goalName(goal)].join(', ');
    return _text(
      'Goal reached: $names',
      'Objectif atteint\u00a0: $names',
      'Ziel erreicht: $names',
    );
  }

  /// How the goals stand, in one line: [count] of them, [reached] in a running period.
  String goalsState(int count, {required int reached}) {
    if (count == 0) {
      return noGoals;
    }
    final n = '$count';
    final goals = _plural(
      count,
      ('$n goal', '$n goals'),
      ('$n objectif', '$n objectifs'),
      ('$n Ziel', '$n Ziele'),
    );
    final standing = count == 1
        ? reached == 0
              ? _text(
                  'not reached right now',
                  'pas atteint en ce moment',
                  'gerade nicht erreicht',
                )
              : _text(
                  'reached right now',
                  'atteint en ce moment',
                  'gerade erreicht',
                )
        : reached == 0
        ? _text(
            'none reached right now',
            'aucun atteint en ce moment',
            'keines gerade erreicht',
          )
        : _plural(
            reached,
            (
              '$reached of them reached right now',
              '$reached of them reached right now',
            ),
            ('$reached atteint en ce moment', '$reached atteints en ce moment'),
            (
              '$reached davon gerade erreicht',
              '$reached davon gerade erreicht',
            ),
          );
    return '$goals, $standing';
  }

  /// What the settings have to say under "More".
  String get settingsState =>
      _text('Details and zones', 'Données et zones', 'Angaben und Zonen');

  /// If there are goals, but none for the [period] on the screen.
  String noGoalIn(PeriodKind period) => switch (period) {
    PeriodKind.day => _text(
      'No daily goal on this day',
      'Aucun objectif quotidien ce jour-là',
      'Kein Tagesziel an diesem Tag',
    ),
    PeriodKind.week => _text(
      'No weekly goal in this week',
      'Aucun objectif hebdomadaire cette semaine',
      'Kein Wochenziel in dieser Woche',
    ),
    PeriodKind.month => _text(
      'No monthly goal in this month',
      'Aucun objectif mensuel ce mois-ci',
      'Kein Monatsziel in diesem Monat',
    ),
  };

  String goalValue(GoalMetric metric, double value) =>
      goalValueIn(_locale, metric, value);

  /// `150 km`, and for a number of activities `3 runs`.
  String goalTarget(Goal goal) {
    final n = goalValue(goal.metric, goal.target);
    if (goal.metric != GoalMetric.count) return n;
    final count = goal.target.round();
    return switch (goal.sport) {
      GoalSport.all => _plural(
        count,
        ('$n activity', '$n activities'),
        ('$n activité', '$n activités'),
        ('$n Aktivität', '$n Aktivitäten'),
      ),
      GoalSport.running => _plural(
        count,
        ('$n run', '$n runs'),
        ('$n course', '$n courses'),
        ('$n Lauf', '$n Läufe'),
      ),
      GoalSport.cycling => _plural(
        count,
        ('$n ride', '$n rides'),
        ('$n sortie à vélo', '$n sorties à vélo'),
        ('$n Radfahrt', '$n Radfahrten'),
      ),
      GoalSport.walking => _plural(
        count,
        ('$n walk', '$n walks'),
        ('$n marche', '$n marches'),
        ('$n Spaziergang', '$n Spaziergänge'),
      ),
    };
  }

  /// The name of a goal: the one the user gave it, else what it asks for in the language of the app,
  /// such as `3 runs a week`.
  String goalName(Goal goal) => switch (goalNaming(goal)) {
    GoalNaming.typed => goal.name,
    GoalNaming.target => goalInWords(goal),
    GoalNaming.race => _raceInWords(goal.target, goal.maxDuration),
    GoalNaming.shape => trainingTarget(TrainingTarget.shape),
    GoalNaming.fitness => trainingTarget(TrainingTarget.fitness),
  };

  /// What a goal asks for, whatever its name is.
  String goalInWords(Goal goal) =>
      goal.perActivity ? _bestInWords(goal) : _totalInWords(goal);

  /// `Half marathon in 1:45:00`.
  String _raceInWords(double kilometers, num? seconds) {
    final distance = switch (Race.of(kilometers)) {
      Race.half => _text('Half marathon', 'Semi-marathon', 'Halbmarathon'),
      Race.marathon => _text('Marathon', 'Marathon', 'Marathon'),
      null => goalValue(GoalMetric.distance, kilometers),
    };
    if (seconds == null) return distance;
    final time = _paceClock(seconds.toDouble());
    return _text(
      '$distance in $time',
      '$distance en $time',
      '$distance in $time',
    );
  }

  /// The sport a total is for. In one activity it is part of the template, see [_bestInWords].
  static GoalSport _sportOfTotal(Goal goal) =>
      goal.perActivity ? GoalSport.all : goal.sport;

  /// [goalTarget], and what it is of.
  String _targetInWords(Goal goal) {
    final target = goalTarget(goal);
    return switch (goal.metric) {
      GoalMetric.elevation => switch (_sportOfTotal(goal)) {
        GoalSport.all => _text(
          '$target climbed',
          '$target de dénivelé',
          '$target Anstieg',
        ),
        GoalSport.running => _text(
          '$target climbed running',
          '$target de dénivelé en course',
          '$target Anstieg beim Laufen',
        ),
        GoalSport.cycling => _text(
          '$target climbed cycling',
          '$target de dénivelé à vélo',
          '$target Anstieg beim Radfahren',
        ),
        GoalSport.walking => _text(
          '$target climbed walking',
          '$target de dénivelé en marche',
          '$target Anstieg beim Gehen',
        ),
      },
      GoalMetric.steps => _plural(
        goal.target.round(),
        ('$target step', '$target steps'),
        ('$target pas', '$target pas'),
        ('$target Schritt', '$target Schritte'),
      ),
      GoalMetric.distance || GoalMetric.duration => switch (_sportOfTotal(
        goal,
      )) {
        GoalSport.all => target,
        GoalSport.running => _text(
          '$target of running',
          '$target de course',
          '$target Laufen',
        ),
        GoalSport.cycling => _text(
          '$target of cycling',
          '$target de vélo',
          '$target Radfahren',
        ),
        GoalSport.walking => _text(
          '$target of walking',
          '$target de marche',
          '$target Gehen',
        ),
      },
      GoalMetric.count => target,
    };
  }

  /// `150 km a month`.
  String _totalInWords(Goal goal) {
    final target = _targetInWords(goal);
    if (!goal.repeats) return _onceInWords(goal, target);
    final n = number(goal.days);
    return switch (goal.period) {
      GoalPeriod.open => target,
      GoalPeriod.week => _text(
        '$target a week',
        '$target par semaine',
        '$target pro Woche',
      ),
      GoalPeriod.month => _text(
        '$target a month',
        '$target par mois',
        '$target im Monat',
      ),
      GoalPeriod.year => _text(
        '$target a year',
        '$target par an',
        '$target im Jahr',
      ),
      GoalPeriod.days when goal.days == 1 => _text(
        '$target a day',
        '$target par jour',
        '$target am Tag',
      ),
      GoalPeriod.days => _text(
        '$target every $n days',
        '$target tous les $n jours',
        '$target alle $n Tage',
      ),
    };
  }

  /// `15 km in one run every week`.
  String _bestInWords(Goal goal) {
    final target = _targetInWords(goal);
    final seconds = goal.maxDuration;
    final time = seconds == null ? null : clock(Duration(seconds: seconds));
    final best = switch ((goal.sport, time)) {
      (GoalSport.all, null) => _text(
        '$target in one activity',
        '$target en une activité',
        '$target in einer Aktivität',
      ),
      (GoalSport.all, final time?) => _text(
        '$target in under $time in one activity',
        '$target en moins de $time en une activité',
        '$target in unter $time in einer Aktivität',
      ),
      (GoalSport.running, null) => _text(
        '$target in one run',
        '$target en une course',
        '$target in einem Lauf',
      ),
      (GoalSport.running, final time?) => _text(
        '$target in under $time in one run',
        '$target en moins de $time en une course',
        '$target in unter $time in einem Lauf',
      ),
      (GoalSport.cycling, null) => _text(
        '$target in one ride',
        '$target en une sortie à vélo',
        '$target in einer Radfahrt',
      ),
      (GoalSport.cycling, final time?) => _text(
        '$target in under $time in one ride',
        '$target en moins de $time en une sortie à vélo',
        '$target in unter $time in einer Radfahrt',
      ),
      (GoalSport.walking, null) => _text(
        '$target in one walk',
        '$target en une marche',
        '$target in einem Spaziergang',
      ),
      (GoalSport.walking, final time?) => _text(
        '$target in under $time in one walk',
        '$target en moins de $time en une marche',
        '$target in unter $time in einem Spaziergang',
      ),
    };
    if (!goal.repeats) return _onceInWords(goal, best);
    final n = number(goal.days);
    return switch (goal.period) {
      GoalPeriod.open => best,
      GoalPeriod.week => _text(
        '$best every week',
        '$best chaque semaine',
        '$best jede Woche',
      ),
      GoalPeriod.month => _text(
        '$best every month',
        '$best chaque mois',
        '$best jeden Monat',
      ),
      GoalPeriod.year => _text(
        '$best every year',
        '$best chaque année',
        '$best jedes Jahr',
      ),
      GoalPeriod.days when goal.days == 1 => _text(
        '$best every day',
        '$best chaque jour',
        '$best jeden Tag',
      ),
      GoalPeriod.days => _text(
        '$best every $n days',
        '$best tous les $n jours',
        '$best alle $n Tage',
      ),
    };
  }

  /// [what] in the only period of a goal.
  String _onceInWords(Goal goal, String what) {
    final n = number(goal.days);
    return switch (goal.period) {
      GoalPeriod.open => what,
      GoalPeriod.week => _text(
        '$what in a week',
        '$what en une semaine',
        '$what in einer Woche',
      ),
      GoalPeriod.month => _text(
        '$what in a month',
        '$what en un mois',
        '$what in einem Monat',
      ),
      GoalPeriod.year => _text(
        '$what in a year',
        '$what en un an',
        '$what in einem Jahr',
      ),
      GoalPeriod.days when goal.days == 1 => _text(
        '$what in a day',
        '$what en un jour',
        '$what an einem Tag',
      ),
      GoalPeriod.days => _plural(
        goal.days,
        ('$what in $n day', '$what in $n days'),
        ('$what en $n jour', '$what en $n jours'),
        ('$what in $n Tag', '$what in $n Tagen'),
      ),
    };
  }

  String get goalReached => _text('reached', 'atteint', 'erreicht');

  /// How [window] stands: that of the goal for its current period, else whether it was reached.
  /// Empty if there is nothing to say.
  String goalState(GoalProgress progress, GoalWindow window) {
    final goal = progress.goal;
    // On a single day it says more what is missing than that a day is left.
    final missing = goal.shownIn == PeriodKind.day && !goal.perActivity
        ? goalValue(goal.metric, goal.target - window.value)
        : null;
    final missed = missing == null
        ? _text('missed', 'manqué', 'verpasst')
        : _text(
            '$missing short',
            'il manquait $missing',
            'es fehlten $missing',
          );
    if (!identical(window, progress.current)) {
      return window.reached ? goalReached : missed;
    }
    final now = progress.now;
    return switch (progress.status) {
      GoalStatus.upcoming => _text(
        'starts ${_dayAndYear(goal.start, now)}',
        'commence le ${_dayAndYear(goal.start, now)}',
        'beginnt am ${_dayAndYear(goal.start, now)}',
      ),
      GoalStatus.missed => missed,
      GoalStatus.ended => _text('ended', 'terminé', 'beendet'),
      GoalStatus.achieved => goalReached,
      GoalStatus.active when window.reached => goalReached,
      GoalStatus.active when missing != null => _text(
        '$missing to go',
        'encore $missing',
        'noch $missing',
      ),
      GoalStatus.active => [
        if (goal.perActivity && window.value > 0)
          _text('best so far', 'meilleur jusqu’ici', 'bisher bester'),
        if (window.daysLeft(now) case final left?)
          _text(
            '${days(left)} left',
            'encore ${days(left)}',
            'noch ${days(left)}',
          ),
      ].join(' · '),
    };
  }

  /// For VoiceOver: the bars of the [earlier] periods.
  String goalHistory(Goal goal, List<GoalWindow> earlier) {
    final values = [
      for (final window in earlier)
        switch (goalValue(goal.metric, window.value)) {
          final value when window.reached => _text(
            '$value reached',
            '$value atteint',
            '$value erreicht',
          ),
          final value => value,
        },
    ].join(', ');
    return _text(
      'Earlier periods, the oldest first: $values',
      'Périodes précédentes, de la plus ancienne à la plus récente\u00a0: $values',
      'Frühere Zeiträume, der älteste zuerst: $values',
    );
  }

  String get periodsReached => _text('Reached', 'Atteint', 'Erreicht');
  String reachedOf(int reached, int periods) => _text(
    '${number(reached)} of ${number(periods)}',
    '${number(reached)} sur ${number(periods)}',
    '${number(reached)} von ${number(periods)}',
  );
  String get inARow => _text('In a row', 'D’affilée', 'In Folge');

  /// `2 weeks`.
  String streak(Goal goal, int count) {
    if (goal.shownIn == PeriodKind.day) return days(count);
    final n = number(count);
    return switch (goal.period) {
      GoalPeriod.week => _plural(
        count,
        ('$n week', '$n weeks'),
        ('$n semaine', '$n semaines'),
        ('$n Woche', '$n Wochen'),
      ),
      GoalPeriod.month => _plural(
        count,
        ('$n month', '$n months'),
        ('$n mois', '$n mois'),
        ('$n Monat', '$n Monate'),
      ),
      GoalPeriod.year => _plural(
        count,
        ('$n year', '$n years'),
        ('$n an', '$n ans'),
        ('$n Jahr', '$n Jahre'),
      ),
      GoalPeriod.days || GoalPeriod.open => _plural(
        count,
        ('$n period', '$n periods'),
        ('$n période', '$n périodes'),
        ('$n Zeitraum', '$n Zeiträume'),
      ),
    };
  }

  String get status => _text('Status', 'Statut', 'Status');

  /// Of a goal that does not repeat.
  String goalStatus(GoalStatus status) => switch (status) {
    GoalStatus.upcoming => _text(
      'Not started yet',
      'Pas encore commencé',
      'Noch nicht begonnen',
    ),
    GoalStatus.active => _text(
      'Not reached yet',
      'Pas encore atteint',
      'Noch nicht erreicht',
    ),
    GoalStatus.achieved => _text('Reached', 'Atteint', 'Erreicht'),
    GoalStatus.missed => _text('Missed', 'Manqué', 'Verpasst'),
    GoalStatus.ended => _text('Ended', 'Terminé', 'Beendet'),
  };
  String get goalPeriod => _text('Period', 'Période', 'Zeitraum');

  /// When the one period of a goal is: `Dec 1 – Dec 31`, `2026` or `No end`.
  String goalDates(Goal goal, GoalWindow window, DateTime now) {
    final end = window.end;
    if (end == null) return _text('No end', 'Sans fin', 'Ohne Ende');
    if (goal.period == GoalPeriod.year) return '${window.start.year}';
    final dates = {window.start, daysAfter(end, -1)};
    return [for (final day in dates) _dayAndYear(day, now)].join(' – ');
  }

  String get allOptional => _text(
    'All details are optional',
    'Toutes les données sont facultatives',
    'Alle Angaben sind freiwillig',
  );
  String get aboutYou => _text('About you', 'À propos de toi', 'Über dich');
  String get enterDetail => _text('Enter', 'Indiquer', 'Angeben');
  String get remove => _text('Remove', 'Supprimer', 'Entfernen');
  String get less => _text('Less', 'Moins', 'Weniger');
  String get more => _text('More', 'Plus', 'Mehr');
  String get closeUnchanged => _text(
    'Close without changing',
    'Fermer sans modifier',
    'Schließen, ohne zu ändern',
  );
  String get notSaved => _text(
    'The change could not be saved. Try again.',
    'Impossible d’enregistrer la modification. Réessaie.',
    'Die Änderung konnte nicht gespeichert werden. Versuche es noch einmal.',
  );

  String detailName(Detail detail) => switch (detail) {
    Detail.birthday => _text('Birthday', 'Date de naissance', 'Geburtstag'),
    Detail.sex => _text('Sex', 'Sexe', 'Geschlecht'),
    Detail.weight => kindName(HealthKind.weight),
    Detail.maximumHeartRate => _text(
      'Maximum heart rate',
      'FC maximale',
      'Maximalpuls',
    ),
    Detail.minimumHeartRate => _text(
      'Minimum heart rate',
      'FC minimale',
      'Minimalpuls',
    ),
  };

  /// Of a detail that is a number.
  String detailUnit(Detail detail) => detail == Detail.weight ? 'kg' : bpmUnit;

  String sexName(Sex? sex) => switch (sex) {
    Sex.female => _text('Female', 'Féminin', 'Weiblich'),
    Sex.male => _text('Male', 'Masculin', 'Männlich'),
    Sex.other || null => _text('Not specified', 'Non précisé', 'Keine Angabe'),
  };

  /// `Jun 12, 1984`, in French `12/06/1984`, in German `12.06.1984`.
  String numericDate(DateTime day) => _text(
    DateFormat.yMMMd(_locale),
    DateFormat('dd/MM/yyyy', _locale),
    DateFormat('dd.MM.yyyy', _locale),
  ).format(day);

  /// A birthday as [numericDate]; `72.1 kg`.
  String detailValue(Detail detail, Object value) => switch (value) {
    final DateTime day => numericDate(day),
    final Sex sex => sexName(sex),
    final double weight =>
      '${number(weight, decimals: 1)} ${detailUnit(detail)}',
    _ => '${number(value as num)} ${detailUnit(detail)}',
  };

  /// Below the name of a detail: the age, that it is from Apple Health, which heart rate counts in its
  /// place, or what it is good for.
  String detailNote(Profile profile, Detail detail) {
    final notes = [
      if (detail == Detail.birthday)
        if (profile.age case final age?) _years(age),
      if (profile.filled(detail) case final filled?)
        _fromAppleHealth(filled.day, profile.today),
      ?_inItsPlace(profile, detail),
    ];
    return notes.isEmpty ? _goodFor(detail) : notes.join(' · ');
  }

  /// The heart rate that counts instead of [detail], and where it comes from; null if its own does.
  String? _inItsPlace(Profile profile, Detail detail) {
    final (:min, :max, :source) = profile.range;
    final (least, most) = (bpm(min.toDouble()), bpm(max.toDouble()));
    return switch ((detail, source)) {
      (Detail.maximumHeartRate, HeartRangeSource.ageAndSex) => _text(
        '$most, from age and sex',
        '$most, selon l’âge et le sexe',
        '$most, aus Alter und Geschlecht',
      ),
      (Detail.maximumHeartRate, HeartRangeSource.fallback) => _text(
        '$most, assumed',
        '$most, supposée',
        '$most, angenommen',
      ),
      (Detail.minimumHeartRate, _) when profile.minimumHeartRate == null =>
        _text(
          '$least, half of the maximum',
          '$least, moitié de la FC maximale',
          '$least, Hälfte des Maximalpulses',
        ),
      (Detail.minimumHeartRate, _) when profile.minimumHeartRate != min =>
        _text(
          'Not below the maximum: $least counts',
          'Pas inférieure à la FC maximale\u00a0: $least compte',
          'Nicht unter dem Maximalpuls: Es zählt $least',
        ),
      _ => null,
    };
  }

  String _years(int count) {
    final n = number(count);
    return _plural(count, ('$n year', '$n years'), ('$n an', '$n ans'), (
      '$n Jahr',
      '$n Jahre',
    ));
  }

  /// `Apple Health, Dec 21`, with the [day] it was measured, if it was.
  String _fromAppleHealth(DateTime? day, DateTime today) =>
      ['Apple Health', if (day != null) _dayAndYear(day, today)].join(', ');

  String _goodFor(Detail detail) => switch (detail) {
    Detail.birthday => _text(
      'For zones and VO2max',
      'Pour les zones et la VO2max',
      'Für Zonen und VO2max',
    ),
    Detail.sex => _text(
      'For zones and VO2max',
      'Pour les zones et la VO2max',
      'Für Zonen und VO2max',
    ),
    Detail.weight => _text(
      'For calories and power',
      'Pour les calories et la puissance',
      'Für Kalorien und Leistung',
    ),
    Detail.maximumHeartRate => _text(
      'For zones and training effect',
      'Pour les zones et l’effet d’entraînement',
      'Für Zonen und Trainingseffekt',
    ),
    Detail.minimumHeartRate => _text(
      'For the start of zone 1',
      'Pour le début de la zone 1',
      'Für den Beginn von Zone 1',
    ),
  };

  String whyDetail(Detail detail) => switch (detail) {
    Detail.birthday => _text(
      'For estimating your maximum heart rate and comparing your VO2max.',
      'Pour estimer ta FC maximale et comparer ta VO2max.',
      'Zum Schätzen deines Maximalpulses und für den Vergleich deiner VO2max.',
    ),
    Detail.sex => _text(
      'For estimating your maximum heart rate and comparing your VO2max. Both are only possible '
          'for women and men.',
      'Pour estimer ta FC maximale et comparer ta VO2max. Les deux ne sont possibles que pour '
          'les femmes et les hommes.',
      'Zum Schätzen deines Maximalpulses und für den Vergleich deiner VO2max. Beides geht nur '
          'für Frauen und Männer.',
    ),
    Detail.weight => _text(
      'For calories and power of new activities.',
      'Pour les calories et la puissance des nouvelles activités.',
      'Für Kalorien und Leistung neuer Aktivitäten.',
    ),
    Detail.maximumHeartRate => _text(
      'For your zones and the training effect.',
      'Pour tes zones et l’effet d’entraînement.',
      'Für deine Zonen und den Trainingseffekt.',
    ),
    Detail.minimumHeartRate => _text(
      'Zone 1 starts here, except with Karvonen. This is not your resting heart rate, which comes '
          'from Apple Health.',
      'La zone 1 commence ici, sauf avec Karvonen. Ce n’est pas ta FC au repos, qui vient '
          'd’Apple Health.',
      'Hier beginnt Zone 1, außer bei Karvonen. Das ist nicht dein Ruhepuls, der aus Apple Health '
          'kommt.',
    ),
  };

  /// Which numbers can be entered, and why if the other heart rate narrows them.
  String detailLimits(Profile profile, Detail detail) {
    final (:lowest, :highest) = profile.limits(detail);
    final alone = Profile(today: profile.today).limits(detail);
    final from = number(lowest);
    final to = '${number(highest)} ${detailUnit(detail)}';
    // Only the maximum has a lowest value that depends on the other one, and the other way round.
    if (lowest != alone.lowest) {
      return _text(
        'Between $from and $to, above your minimum heart rate',
        'Entre $from et $to, au-dessus de ta FC minimale',
        'Zwischen $from und $to, über deinem Minimalpuls',
      );
    }
    return highest != alone.highest
        ? _text(
            'Between $from and $to, below your maximum heart rate',
            'Entre $from et $to, en dessous de ta FC maximale',
            'Zwischen $from und $to, unter deinem Maximalpuls',
          )
        : _text(
            'Between $from and $to',
            'Entre $from et $to',
            'Zwischen $from und $to',
          );
  }

  String takeFromHealth(String value) => _text(
    'Use $value from Apple Health',
    'Reprendre $value d’Apple Health',
    '$value aus Apple Health übernehmen',
  );

  String get routes => _text('Routes', 'Parcours', 'Strecken');
  String get segments => _text('Segments', 'Segments', 'Abschnitte');
  String _segmentCount(int count) {
    final n = number(count);
    return _plural(
      count,
      ('$n segment', '$n segments'),
      ('$n segment', '$n segments'),
      ('$n Abschnitt', '$n Abschnitte'),
    );
  }

  /// How the segments stand, in one line. [trophies] of the new passes are among the fastest three.
  String segmentsState(int count, {required int trophies}) => count == 0
      ? noSegments
      : [
          _segmentCount(count),
          if (trophies > 0)
            _plural(
              trophies,
              ('$trophies new podium place', '$trophies new podium places'),
              (
                '$trophies nouvelle place sur le podium',
                '$trophies nouvelles places sur le podium',
              ),
              ('$trophies neuer Podestplatz', '$trophies neue Podestplätze'),
            ),
        ].join(', ');
  String segmentsOfMac(int count) {
    final segments = _segmentCount(count);
    return _text(
      '$segments from your Mac',
      '$segments de ton Mac',
      '$segments von deinem Mac',
    );
  }

  /// `4 segments, as of Dec 24`.
  String segmentsAsOf(int count, DateTime at, DateTime now) {
    final segments = _segmentCount(count);
    final day = _dayAndYear(at, now);
    return _text(
      '$segments, as of $day',
      '$segments, état du $day',
      '$segments, Stand $day',
    );
  }

  String get allSports => _text('All', 'Tous', 'Alle');
  String get aboutSegments => _text(
    'You mark new segments in RunningMate on the Mac, where you also rename and delete them.',
    'Tu marques les nouveaux segments dans RunningMate sur le Mac, où tu peux aussi les renommer '
        'et les supprimer.',
    'Neue Abschnitte markierst du in RunningMate am Mac, dort benennst und löschst du sie auch.',
  );

  /// After disconnecting.
  String get segmentsStay => _text(
    'They stay as they are. Pair your Mac to update them.',
    'Ils restent tels quels. Jumelle ton Mac pour les mettre à jour.',
    'Sie bleiben auf diesem Stand. Kopple deinen Mac, um sie zu aktualisieren.',
  );

  /// Until the paired Mac hands over its own.
  String get segmentsOfEarlierMac => _text(
    'After the next sync you see the segments of your Mac here. RunningMate has to be up to date '
        'there.',
    'Après la prochaine synchronisation, tu verras ici les segments de ton Mac. RunningMate doit y '
        'être à jour.',
    'Nach dem nächsten Abgleich stehen hier die Abschnitte deines Macs. RunningMate muss dort '
        'aktuell sein.',
  );
  String get noSegments => _text(
    'No segments yet',
    'Pas encore de segments',
    'Noch keine Abschnitte',
  );
  String get noSegmentsWithoutMac => _text(
    'You mark segments on the map in RunningMate on the Mac. Pair your Mac, and they appear here '
        'and in your activities.',
    'Tu marques les segments sur la carte dans RunningMate sur le Mac. Jumelle ton Mac et ils '
        'apparaîtront ici et dans tes activités.',
    'Abschnitte markierst du in RunningMate am Mac auf der Karte. Kopple deinen Mac, dann '
        'erscheinen sie hier und in deinen Aktivitäten.',
  );
  String get noSegmentsOnMac => _text(
    'You mark segments on the map in RunningMate on the Mac. After the next sync they appear here '
        'and in your activities. RunningMate has to be up to date there.',
    'Tu marques les segments sur la carte dans RunningMate sur le Mac. Après la prochaine '
        'synchronisation, ils apparaîtront ici et dans tes activités. RunningMate doit y être à jour.',
    'Abschnitte markierst du in RunningMate am Mac auf der Karte. Nach dem nächsten Abgleich '
        'erscheinen sie hier und in deinen Aktivitäten. RunningMate muss dort aktuell sein.',
  );
  String get pairMac => _text('Pair Mac', 'Jumeler le Mac', 'Mac koppeln');
  String get segmentGone => _text(
    'This segment is no longer on your Mac.',
    'Ce segment n’est plus sur ton Mac.',
    'Diesen Abschnitt gibt es auf deinem Mac nicht mehr.',
  );

  String get segmentLength => _text('Length', 'Longueur', 'Länge');
  String get grade => _text('Grade', 'Pente', 'Steigung');

  /// The average in percent: `3.9`, downhill `−1.1`.
  String gradeValue(double percent) {
    final size = number(percent.abs(), decimals: 1);
    return percent < 0 && size != number(0, decimals: 1) ? '−$size' : size;
  }

  String _percents(String value) =>
      _text('$value%', '$value\u00a0%', '$value\u00a0%');

  /// `1.05 km · +3.9%`.
  String lengthAndGrade(Segment segment) {
    final size = gradeValue(segment.grade);
    final isUp = segment.grade > 0 && size != number(0, decimals: 1);
    return '${kilometers(segment.meters.round())} · '
        '${_percents(isUp ? '+$size' : size)}';
  }

  String tries(int count) {
    final n = number(count);
    return _plural(count, ('$n try', '$n tries'), ('$n essai', '$n essais'), (
      '$n Versuch',
      '$n Versuche',
    ));
  }

  /// `7 tries since October`, with the year if it is not that of [now].
  String triesSince(int count, DateTime first, DateTime now) {
    final month = first.year == now.year
        ? DateFormat.MMMM(_locale).format(first)
        : this.month(first);
    final tries = this.tries(count);
    return count == 1
        ? _text('$tries in $month', '$tries en $month', '$tries im $month')
        : _text(
            '$tries since $month',
            '$tries depuis $month',
            '$tries seit $month',
          );
  }

  String get noTries => _text(
    'There are no tries on this segment yet.',
    'Il n’y a pas encore d’essai sur ce segment.',
    'Auf diesem Abschnitt gibt es noch keine Versuche.',
  );
  String get bestTime => _text('Best', 'Record', 'Bestzeit');
  String get latest => _text('latest', 'dernier', 'zuletzt');

  /// The [place] among [all] tries: `2 of 7`.
  String placeOf(int place, int all) => _text(
    '$place of $all',
    '${_frenchPlace(place)} sur $all',
    '$place. von $all',
  );
  String placeSpoken(int place) =>
      _text('Place $place', '${_frenchPlace(place)} place', '$place. Platz');
  String _frenchPlace(int place) => place == 1 ? '1re' : '${place}e';

  String get elevationProfile =>
      _text('Elevation profile', 'Profil altimétrique', 'Höhenprofil');

  /// `13–54 m, steepest part 8%`; without the latter if it does not climb.
  String profileRange(Segment segment) {
    final range = curveRange(
      CourseCurve.elevation,
      segment.lowest,
      segment.highest,
    );
    final steepest = segment.steepest.round();
    if (steepest <= 0) return range;
    final percent = _percents('$steepest');
    return _text(
      '$range, steepest part $percent',
      '$range, pente max. $percent',
      '$range, steilste Stelle $percent',
    );
  }

  String get progress => _text('Progress', 'Progression', 'Verlauf');

  /// The chart of the [passes], oldest first, for VoiceOver.
  String progressSpoken(List<Effort> passes, DateTime now) {
    String time(Effort effort) =>
        '${clock(effort.time)} (${_dayAndYear(effort.start, now)})';
    final first = time(passes.first);
    return passes.length == 1
        ? first
        : '${tries(passes.length)}: ${_fromTo(first, time(passes.last))}';
  }

  /// Below the start, the middle and the end of a chart from [first] to [last]: months, or days
  /// within one. None twice.
  List<String> progressLabels(DateTime first, DateTime last) {
    final format = first.year != last.year
        ? DateFormat.yMMM(_locale)
        : first.month != last.month
        ? DateFormat.MMM(_locale)
        : DateFormat.MMMd(_locale);
    final (from, to) = (format.format(first), format.format(last));
    final middle = format.format(
      first.add(Duration(seconds: last.difference(first).inSeconds ~/ 2)),
    );
    return [
      from,
      if (middle != from && middle != to) middle,
      if (to != from) to,
    ];
  }

  String get ranking => _text('Ranking', 'Classement', 'Rangliste');

  /// Below a try whose activity only the Mac has.
  String get notOnIphone => _text(
    'Not on this iPhone',
    'Pas sur cet iPhone',
    'Nicht auf diesem iPhone',
  );

  String get equipmentAndApp =>
      _text('Equipment and app', 'Équipement et app', 'Ausrüstung und App');
  String get shoesAndBikes =>
      _text('Shoes and bikes', 'Chaussures et vélos', 'Schuhe und Räder');
  String get chooseForActivities => _text(
    'Choose for activities',
    'À choisir pour les activités',
    'Für Aktivitäten auswählen',
  );
  String gearCount(int count) =>
      count == 0 ? _text('None', 'Aucun', 'Keine') : number(count);
  String gearKind(GearKind kind) => switch (kind) {
    GearKind.shoes => _text('Shoes', 'Chaussures', 'Schuhe'),
    GearKind.bikes => _text('Bikes', 'Vélos', 'Räder'),
  };

  /// What one activity is done with.
  String gearOfActivity(GearKind kind) => switch (kind) {
    GearKind.shoes => gearKind(kind),
    GearKind.bikes => _text('Bike', 'Vélo', 'Rad'),
  };
  String get chooseGear => _text('Choose', 'Choisir', 'Auswählen');
  String get noGearChosen => sexName(null);

  /// Instead of a list with nothing to choose.
  String noGearOffered(GearKind kind) => switch (kind) {
    GearKind.shoes => _text(
      'You have no shoes in use. You keep them in the settings under “$shoesAndBikes”.',
      'Tu n’as pas de chaussures en service. Tu les gères dans les réglages, sous '
          '«\u00a0$shoesAndBikes\u00a0».',
      'Du hast keine Schuhe in Gebrauch. Du pflegst sie in den Einstellungen unter '
          '„$shoesAndBikes“.',
    ),
    GearKind.bikes => _text(
      'You have no bike in use. You keep them in the settings under “$shoesAndBikes”.',
      'Tu n’as pas de vélo en service. Tu les gères dans les réglages, sous '
          '«\u00a0$shoesAndBikes\u00a0».',
      'Du hast kein Rad in Gebrauch. Räder pflegst du in den Einstellungen unter '
          '„$shoesAndBikes“.',
    ),
  };
  String noGear(GearKind kind) => switch (kind) {
    GearKind.shoes => _text(
      'No shoes yet',
      'Pas encore de chaussures',
      'Noch keine Schuhe',
    ),
    GearKind.bikes => _text(
      'No bikes yet',
      'Pas encore de vélos',
      'Noch keine Räder',
    ),
  };

  /// `In use · 8.4 kg`.
  String gearState(Gear gear) => [
    gear.isInUse
        ? inUse
        : _text(
            'No longer in use',
            'Plus en service',
            'Nicht mehr in Gebrauch',
          ),
    if (gear.weight case final weight?) '${number(weight, decimals: 1)} kg',
  ].join(' · ');
  String get inUse => _text('In use', 'En service', 'In Gebrauch');
  String get inUseHint => _text(
    'Offered for new activities',
    'Proposé pour les nouvelles activités',
    'Wird bei neuen Aktivitäten angeboten',
  );
  String get aboutGear => _text(
    'You choose them for each activity. The kilometres count along by themselves. What is no longer '
        'in use keeps its kilometres.',
    'Tu les choisis pour chaque activité. Les kilomètres s’ajoutent tout seuls. Ce qui n’est plus en '
        'service garde ses kilomètres.',
    'Du wählst sie bei jeder Aktivität aus. Die Kilometer zählen von selbst mit. Was nicht mehr in '
        'Gebrauch ist, behält seine Kilometer.',
  );
  String addGear(GearKind kind) => switch (kind) {
    GearKind.shoes => _text(
      'Add shoes',
      'Ajouter des chaussures',
      'Schuhe hinzufügen',
    ),
    GearKind.bikes => _text('Add a bike', 'Ajouter un vélo', 'Rad hinzufügen'),
  };
  String newGear(GearKind kind) => switch (kind) {
    GearKind.shoes => _text('New shoes', 'Nouvelles chaussures', 'Neue Schuhe'),
    GearKind.bikes => _text('New bike', 'Nouveau vélo', 'Neues Rad'),
  };
  String editGear(GearKind kind) => switch (kind) {
    GearKind.shoes => _text(
      'Edit shoes',
      'Modifier les chaussures',
      'Schuhe bearbeiten',
    ),
    GearKind.bikes => _text('Edit bike', 'Modifier le vélo', 'Rad bearbeiten'),
  };
  String get gearName => _text('Name', 'Nom', 'Name');
  String gearNameHint(GearKind kind) => switch (kind) {
    GearKind.shoes => _text(
      'For example: blue running shoes',
      'Par exemple\u00a0: chaussures bleues',
      'Zum Beispiel: Laufschuh blau',
    ),
    GearKind.bikes => _text(
      'For example: road bike',
      'Par exemple\u00a0: vélo de route',
      'Zum Beispiel: Rennrad',
    ),
  };

  /// Below the weight of a bike that is too heavy.
  String weightBelow(double most) => _text(
    'Less than ${number(most)} kg',
    'Moins de ${number(most)} kg',
    'Weniger als ${number(most)} kg',
  );
  String deleteGearQuestion(String name) => _text(
    'Delete “$name”?',
    'Supprimer «\u00a0$name\u00a0»\u00a0?',
    '„$name“ löschen?',
  );
  String deleteGearHint(GearKind kind, {required bool isShared}) => [
    switch (kind) {
      GearKind.shoes => _text(
        'Your activities with these shoes will have none any more. To keep the kilometres, turn off '
            '“$inUse” instead.',
        'Tes activités avec ces chaussures n’en auront plus. Pour garder les kilomètres, désactive '
            'plutôt «\u00a0$inUse\u00a0».',
        'Deine Aktivitäten mit diesen Schuhen haben danach keine mehr. Um die Kilometer zu behalten, '
            'schalte stattdessen „$inUse“ aus.',
      ),
      GearKind.bikes => _text(
        'Your activities with this bike will have none any more. To keep the kilometres, turn off '
            '“$inUse” instead.',
        'Tes activités avec ce vélo n’en auront plus. Pour garder les kilomètres, désactive plutôt '
            '«\u00a0$inUse\u00a0».',
        'Deine Aktivitäten mit diesem Rad haben danach keines mehr. Um die Kilometer zu behalten, '
            'schalte stattdessen „$inUse“ aus.',
      ),
    },
    if (isShared)
      _text(
        'This applies on the Mac, too.',
        'Cela vaut aussi sur le Mac.',
        'Das gilt auch am Mac.',
      ),
  ].join(' ');
  String get language => _text('Language', 'Langue', 'Sprache');

  /// The name of the [language], in itself.
  String get languageName => _text('English', 'Français', 'Deutsch');
  String get opensIosSettings => _text(
    'Opens the settings of iOS',
    'Ouvre les réglages d’iOS',
    'Öffnet die Einstellungen von iOS',
  );

  String get matching => _text('Matching', 'Mise en commun', 'Abgleich');
  String get fillFromHealth => _text(
    'Fill in from Apple Health',
    'Compléter depuis Apple Health',
    'Aus Apple Health ergänzen',
  );
  String get fillFromHealthHint => _text(
    'Only fills what you do not enter yourself',
    'Ne complète que ce que tu n’indiques pas toi-même',
    'Füllt nur, was du nicht selbst angibst',
  );
  String get matchWithMac => _text(
    'Match with your Mac',
    'Partager avec ton Mac',
    'Mit deinem Mac abgleichen',
  );
  String get notMatched => _text(
    'Off. Details stay on this iPhone.',
    'Désactivé. Les données restent sur cet iPhone.',
    'Aus. Angaben bleiben auf diesem iPhone.',
  );

  /// Below [matchWithMac]: when it was, or why it was not. [differing] is in how many details the
  /// user has to choose.
  String matchState(
    Matching matching, {
    required int differing,
    required DetailsMatch details,
    required DateTime now,
  }) {
    if (!matching.isOn) return notMatched;
    if (differing > 0) {
      final n = number(differing);
      return _plural(
        differing,
        ('$n detail differs', '$n details differ'),
        ('$n donnée diffère', '$n données diffèrent'),
        ('$n Angabe unterscheidet sich', '$n Angaben unterscheiden sich'),
      );
    }
    if (matching.at case final at?) {
      return _text(
        'Last matched ${_ago(at, now)}',
        'Dernière mise en commun ${_ago(at, now)}',
        'Zuletzt ${_ago(at, now)}',
      );
    }
    return details == DetailsMatch.failed
        ? _text(
            'Not matched yet. Is RunningMate up to date on the Mac?',
            'Pas encore partagé. RunningMate est-il à jour sur le Mac\u00a0?',
            'Noch nicht abgeglichen. Ist RunningMate am Mac aktuell?',
          )
        : _text(
            'Not matched yet',
            'Pas encore partagé',
            'Noch nicht abgeglichen',
          );
  }

  String get appliesToBoth => _text(
    'If you change something on one device, it applies to both.',
    'Si tu modifies quelque chose sur un appareil, cela vaut pour les deux.',
    'Änderst du etwas auf einem Gerät, gilt es auf beiden.',
  );
  String get untilChosen => _text(
    'Until you choose, each device keeps its details.',
    'Tant que tu n’as pas choisi, chaque appareil garde ses données.',
    'Bis du wählst, behält jedes Gerät seine Angaben.',
  );
  String get chooseDetails => _text(
    'Choose what applies',
    'Choisir ce qui s’applique',
    'Auswählen, was gilt',
  );

  String get whatApplies => _text(
    'What should apply?',
    'Que faut-il garder\u00a0?',
    'Was soll gelten?',
  );

  /// `Three details differ between iPhone and Mac.`
  String howManyDiffer(int count) {
    final number = _text(
      const ['One', 'Two', 'Three', 'Four', 'Five', 'Six'],
      const ['Une', 'Deux', 'Trois', 'Quatre', 'Cinq', 'Six'],
      const ['Eine', 'Zwei', 'Drei', 'Vier', 'Fünf', 'Sechs'],
    )[count - 1];
    return _plural(
      count,
      (
        '$number detail differs between iPhone and Mac.',
        '$number details differ between iPhone and Mac.',
      ),
      (
        '$number donnée diffère entre l’iPhone et le Mac.',
        '$number données diffèrent entre l’iPhone et le Mac.',
      ),
      (
        '$number Angabe unterscheidet sich zwischen iPhone und Mac.',
        '$number Angaben unterscheiden sich zwischen iPhone und Mac.',
      ),
    );
  }

  String matchedName(Matched matched) => switch (matched.detail) {
    final detail? => detailName(detail),
    null => heartRateZones,
  };

  /// The value of one side, and below it where it is from. [profile] is the one
  /// of the iPhone that was compared.
  (String, String) sideOf(
    Matched matched,
    Difference between,
    Side side,
    Profile profile,
  ) {
    final (value, other) = side == Side.iphone
        ? (between.iphone, between.mac)
        : (between.mac, between.iphone);
    return switch ((value, other)) {
      (final ZoneChoice zones, final ZoneChoice others) => _zonesOf(
        zones,
        isSameMethod: zones.method == others.method,
      ),
      _ => (
        detailValue(matched.detail!, value),
        switch (profile.filled(matched.detail!)) {
          (value: final filled, :final day) when filled == value =>
            _fromAppleHealth(day, profile.today),
          _ => _text('Entered', 'Saisi', 'Eingegeben'),
        },
      ),
    };
  }

  (String, String) _zonesOf(ZoneChoice zones, {required bool isSameMethod}) {
    final bounds = zones.bounds?.join(', ') ?? '';
    return switch (zones.method) {
      ZoneMethod.custom => (zoneMethod(zones.method), bounds),
      // Then only the own limits differ, which stay for later.
      final method when isSameMethod => (
        method == ZoneMethod.percentMax
            ? _text('Percent', 'Pourcentage', 'Prozent')
            : zoneMethod(method),
        _text(
          'Own limits: $bounds',
          'Limites personnelles\u00a0: $bounds',
          'Eigene Grenzen: $bounds',
        ),
      ),
      ZoneMethod.percentMax => (
        _text('Percent', 'Pourcentage', 'Prozent'),
        _text('Of maximum heart rate', 'De la FC maximale', 'Vom Maximalpuls'),
      ),
      ZoneMethod.karvonen => (
        zoneMethod(zones.method),
        _text('With resting heart rate', 'Avec la FC au repos', 'Mit Ruhepuls'),
      ),
    };
  }

  /// `Birthday and sex are only on the Mac. They will be taken over.`
  String onlyOn(Side side, List<Matched> matched) {
    final names = [for (final one in matched) matchedName(one)];
    final german = _list(names);
    final list = _list([for (final name in names) _withinSentence(name)]);
    final isOne = names.length == 1;
    return switch (side) {
      Side.mac when isOne => _text(
        'Only on the Mac: $list. It will be taken over.',
        'Uniquement sur le Mac\u00a0: $list. Cette donnée sera reprise.',
        '$german hast du nur auf dem Mac angegeben. Diese Angabe wird übernommen.',
      ),
      Side.mac => _text(
        '${_capitalized(list)} are only on the Mac. They will be taken over.',
        'Uniquement sur le Mac\u00a0: $list. Ces données seront reprises.',
        '$german hast du nur auf dem Mac angegeben. Sie werden übernommen.',
      ),
      // On the iPhone it can also be from Apple Health.
      Side.iphone when isOne => _text(
        'Only on the iPhone: $list. It will be taken over.',
        'Uniquement sur l’iPhone\u00a0: $list. Cette donnée sera reprise.',
        '$german gibt es nur auf dem iPhone. Diese Angabe wird übernommen.',
      ),
      Side.iphone => _text(
        '${_capitalized(list)} are only on the iPhone. They will be taken over.',
        'Uniquement sur l’iPhone\u00a0: $list. Ces données seront reprises.',
        '$german gibt es nur auf dem iPhone. Sie werden übernommen.',
      ),
    };
  }

  /// An English or French [name] in lower case, unless it begins with an abbreviation: `FC au repos`.
  static String _withinSentence(String name) =>
      name.startsWith(RegExp('[A-Z]{2}'))
      ? name
      : '${name[0].toLowerCase()}${name.substring(1)}';

  String get heartRatesDoNotFit => _text(
    'The maximum heart rate has to be above the minimum. Choose another one.',
    'La FC maximale doit être supérieure à la FC minimale. Choisis autrement.',
    'Der Maximalpuls muss über dem Minimalpuls liegen. Wähle anders.',
  );
  String get applyToBoth => _text(
    'Apply on both devices',
    'Appliquer aux deux appareils',
    'Auf beiden Geräten übernehmen',
  );
  String get changedMeanwhile => _text(
    'Something changed meanwhile. Please check again.',
    'Quelque chose a changé entre-temps. Vérifie à nouveau.',
    'Inzwischen hat sich etwas geändert. Sieh noch einmal nach.',
  );
  String get notMatchedNow => _text(
    'Your details could not be matched. Try again.',
    'Impossible de partager tes données. Réessaie.',
    'Deine Angaben konnten nicht abgeglichen werden. Versuche es noch einmal.',
  );

  String get noMac =>
      _text('No Mac paired', 'Aucun Mac jumelé', 'Kein Mac gekoppelt');
  String get detailsStayHere => _text(
    'Your details stay on this iPhone.',
    'Tes données restent sur cet iPhone.',
    'Deine Angaben bleiben auf diesem iPhone.',
  );

  String get deleteDetails => _text(
    'Delete all details',
    'Supprimer toutes les données',
    'Alle Angaben löschen',
  );
  String get deleteDetailsTitle => _text(
    'Delete all details?',
    'Supprimer toutes les données\u00a0?',
    'Alle Angaben löschen?',
  );
  String deleteDetailsHint(Matching matching, {required bool isPaired}) => [
    _text(
      'This deletes your details and your own zone limits on this iPhone, and turns off filling in '
          'from Apple Health. Your activities and Apple Health stay as they are.',
      'Cela supprime tes données et tes limites de zones personnelles sur cet iPhone, et '
          'arrête de compléter depuis Apple Health. Tes activités et Apple Health restent '
          'inchangés.',
      'Das löscht deine Angaben und deine eigenen Zonengrenzen auf diesem iPhone und schaltet das '
          'Ergänzen aus Apple Health aus. Deine Aktivitäten und Apple Health bleiben, wie sie sind.',
    ),
    if (isPaired)
      switch (matching) {
        Matching(isOn: false) => _text(
          'Nothing changes on the Mac.',
          'Rien ne change sur le Mac.',
          'Am Mac ändert sich nichts.',
        ),
        Matching(agreed: null) => _text(
          'Details on the Mac stay there and come to this iPhone with the next sync.',
          'Les données du Mac y restent et arrivent sur cet iPhone à la prochaine synchronisation.',
          'Angaben am Mac bleiben dort und kommen mit dem nächsten Abgleich auf dieses iPhone.',
        ),
        _ => _text(
          'With the next sync they are deleted on the Mac, too.',
          'À la prochaine synchronisation, elles sont aussi supprimées sur le Mac.',
          'Mit dem nächsten Abgleich verschwinden sie auch am Mac.',
        ),
      },
  ].join(' ');

  String get heartRateZones => _text(
    'Heart rate zones',
    'Zones de fréquence cardiaque',
    'Herzfrequenzzonen',
  );
  String get method => _text('Method', 'Méthode', 'Methode');
  String zoneMethod(ZoneMethod method) => switch (method) {
    ZoneMethod.percentMax => _text(
      'Percent of maximum heart rate',
      'Pourcentage de la FC maximale',
      'Prozent vom Maximalpuls',
    ),
    ZoneMethod.karvonen => _text('Karvonen', 'Karvonen', 'Karvonen'),
    ZoneMethod.custom => _text(
      'Own limits',
      'Limites personnelles',
      'Eigene Grenzen',
    ),
  };
  String aboutMethod(ZoneMethod method) => switch (method) {
    ZoneMethod.percentMax => _text(
      '60, 70, 80, 90 and ${percent(1)}',
      '60, 70, 80, 90 et ${percent(1)}',
      '60, 70, 80, 90 und ${percent(1)}',
    ),
    ZoneMethod.karvonen => _text(
      'Takes your resting heart rate into account',
      'Tient compte de ta FC au repos',
      'Rechnet deinen Ruhepuls mit ein',
    ),
    ZoneMethod.custom => _text(
      'For example from a performance test',
      'Par exemple d’un test d’effort',
      'Zum Beispiel aus einem Leistungstest',
    ),
  };
  String zone(int number) =>
      _text('Zone $number', 'Zone $number', 'Zone $number');

  /// `92–111`.
  String zoneRange(int from, int to) => '$from–$to';
  String moveBound(int zone, {required bool up}) {
    final name = this.zone(zone);
    return up
        ? _text(
            '$name: raise the upper limit',
            '$name\u00a0: augmenter la limite supérieure',
            '$name: Obergrenze erhöhen',
          )
        : _text(
            '$name: lower the upper limit',
            '$name\u00a0: réduire la limite supérieure',
            '$name: Obergrenze senken',
          );
  }

  /// Where the zones come from.
  String zonesNote(Profile profile) {
    if (profile.method == ZoneMethod.custom) {
      return _text(
        'Your limits stay stored, also when you change the method.',
        'Tes limites restent enregistrées, même si tu changes de méthode.',
        'Deine Grenzen bleiben gespeichert, auch wenn du die Methode wechselst.',
      );
    }
    final (:max, :source, min: _) = profile.range;
    final (:bpm, :isMeasured) = profile.resting;
    final assumed = _text('assumed', 'supposée', 'angenommen');
    final maximum = switch (source) {
      HeartRangeSource.entered => '$max',
      HeartRangeSource.ageAndSex => _text(
        '$max (from age and sex)',
        '$max (selon l’âge et le sexe)',
        '$max (aus Alter und Geschlecht)',
      ),
      HeartRangeSource.fallback => '$max ($assumed)',
    };
    final resting = isMeasured ? '$bpm (Apple Health)' : '$bpm ($assumed)';
    return profile.method == ZoneMethod.karvonen
        ? _text(
            'Calculated from maximum heart rate $maximum and resting heart rate $resting. If these '
                'values change, the zones change with them.',
            'Calculées à partir de la FC maximale $maximum et de la FC au repos $resting. Si ces '
                'valeurs changent, les zones changent aussi.',
            'Berechnet aus Maximalpuls $maximum und Ruhepuls $resting. Ändern sich diese Werte, '
                'ändern sich die Zonen mit.',
          )
        : _text(
            'Calculated from maximum heart rate $maximum. If this value changes, the zones change '
                'with it.',
            'Calculées à partir de la FC maximale $maximum. Si cette valeur change, les zones '
                'changent aussi.',
            'Berechnet aus Maximalpuls $maximum. Ändert sich dieser Wert, ändern sich die Zonen mit.',
          );
  }

  // Training.

  String get trainingSynced => _text(
    'Synced with your Mac',
    'Synchronisé avec ton Mac',
    'Mit deinem Mac abgeglichen',
  );
  String get showPlan => _text('Show plan', 'Afficher le plan', 'Plan zeigen');
  String get trainingPlanned =>
      _text('Training planned', 'Entraînement prévu', 'Training geplant');
  String get trainingRated =>
      _text('Training rated', 'Entraînement évalué', 'Training bewertet');
  String get noActivityYet =>
      _text('No activity yet', 'Pas encore d’activité', 'Noch keine Aktivität');

  String sessionKind(SessionKind kind) => switch (kind) {
    SessionKind.easy => _text('Easy run', 'Course facile', 'Lockerer Lauf'),
    SessionKind.recovery => _text(
      'Recovery run',
      'Course de récupération',
      'Regenerationslauf',
    ),
    SessionKind.long => _text('Long run', 'Sortie longue', 'Langer Lauf'),
    SessionKind.tempo => _text('Tempo run', 'Course au seuil', 'Tempolauf'),
    SessionKind.intervals => _text('Intervals', 'Fractionné', 'Intervalle'),
    SessionKind.race => _text('Race', 'Compétition', 'Wettkampf'),
  };

  /// Null for a session that cannot be rated yet.
  String verdict(Verdict? verdict) => switch (verdict) {
    Verdict.planned => _text('Planned', 'Prévu', 'Geplant'),
    Verdict.done => _text('As planned', 'Comme prévu', 'Wie geplant'),
    Verdict.partial => _text('Partly done', 'Fait en partie', 'Teilweise'),
    Verdict.tooHard => _text(
      'Harder than planned',
      'Plus dur que prévu',
      'Härter als geplant',
    ),
    Verdict.tooEasy => _text(
      'Easier than planned',
      'Plus facile que prévu',
      'Leichter als geplant',
    ),
    Verdict.missed => _text('Missed', 'Manqué', 'Verpasst'),
    Verdict.skipped => _text('Skipped', 'Sauté', 'Ausgelassen'),
    null => _text('Not rated', 'Non évalué', 'Nicht bewertet'),
  };

  /// `Training: as planned`, for the sign beside an activity.
  String trainingSign(Verdict verdict) {
    final sign = _uncapitalized(this.verdict(verdict));
    return _text(
      'Training: $sign',
      'Entraînement\u00a0: $sign',
      'Training: $sign',
    );
  }

  static String _uncapitalized(String text) =>
      text.substring(0, 1).toLowerCase() + text.substring(1);

  /// Planned kilometres: `6.5` or `5`.
  String plannedKilometers(double kilometers) =>
      NumberFormat('#,##0.#', _locale).format(kilometers);

  String _paceClock(double seconds) =>
      clock(Duration(seconds: seconds.round()));

  /// `5:35–6:10`, without the unit.
  String paceRange(PaceRange pace) =>
      '${_paceClock(pace.fast)}–${_paceClock(pace.slow)}';
  String paceRangeWithUnit(PaceRange pace) => '${paceRange(pace)} /km';
  String paceWithUnit(double seconds) => '${_paceClock(seconds)} /km';

  /// What a session asks for: `5:35–6:10 /km`, `3 × 10 min, 4:38–4:46` or `Target 45:00`; null if
  /// it only has a distance.
  String? sessionTask(TrainingSession session, TrainingPlan plan) {
    if ((session.kind, plan.targetTime) case (SessionKind.race, final time?)
        when plan.target == TrainingTarget.race) {
      final wanted = _paceClock(time);
      return _text('Target $wanted', 'Objectif $wanted', 'Ziel $wanted');
    }
    final pace = session.pace;
    final work = switch (session.structure) {
      null => null,
      final structure => switch (_repetition(structure)) {
        null => null,
        final each =>
          structure.reps == 1 ? each : '${number(structure.reps)} × $each',
      },
    };
    return work == null
        ? pace == null
              ? null
              : paceRangeWithUnit(pace)
        : [work, if (pace != null) paceRange(pace)].join(', ');
  }

  /// `1600 m` or `10 min`.
  String? _repetition(Structure structure) =>
      switch ((structure.metres, structure.seconds)) {
        (final metres?, _) => '$metres m',
        (null, final seconds?) =>
          seconds % 60 == 0
              ? '${number(seconds ~/ 60)} min'
              : '${clock(Duration(seconds: seconds))} min',
        _ => null,
      };

  /// How a session went, in short and behind its kilometres: `6.05 run`, `planned`.
  String sessionResult(SessionStatus status) => switch (status.run) {
    final run? => _runSoFar(number(run.kilometers, decimals: 2)),
    null => _uncapitalized(verdict(status.verdict)),
  };
  String _runSoFar(String kilometers) =>
      _text('$kilometers run', '$kilometers courus', '$kilometers gelaufen');

  /// `Easy run, week 4`.
  String sessionInWeek(TrainingSession session) {
    final kind = sessionKind(session.kind);
    final n = number(session.week + 1);
    return _text('$kind, week $n', '$kind, semaine $n', '$kind, Woche $n');
  }

  String get planned => _text('planned', 'prévu', 'geplant');
  String get wasRun => _text('run', 'couru', 'gelaufen');

  /// For VoiceOver: whether a value of a run is as planned.
  String get fits => _text('as planned', 'comme prévu', 'passt');
  String get differs => _text('not as planned', 'écart', 'weicht ab');

  /// The heart rate an easy session stays below.
  String upToZoneTwo(int bpm) =>
      _text('up to $bpm, zone 2', 'jusqu’à $bpm, zone 2', 'bis $bpm, Zone 2');

  /// Of the fastest kilometres of a session with fast parts.
  String get fastestPace => _text('Fastest km', 'Km rapides', 'Schnellste km');

  /// Why a run was not as planned, and what helps.
  String whyDifferent(TrainingSession session, SessionCheck check) {
    if (check.verdict == Verdict.partial) {
      return session.kind == SessionKind.race
          ? _text(
              'The run was shorter than the race.',
              'La course était plus courte que la compétition.',
              'Der Lauf war kürzer als der Wettkampf.',
            )
          : _text(
              'You ran less than ${percent(0.8)} of the planned distance.',
              'Tu as couru moins de ${percent(0.8)} de la distance prévue.',
              'Du bist weniger als ${percent(0.8)} der geplanten Distanz gelaufen.',
            );
    }
    if (check.verdict == Verdict.tooEasy) {
      return _text(
        'Your fastest kilometers were slower than planned.',
        'Tes kilomètres les plus rapides étaient plus lents que prévu.',
        'Deine schnellsten Kilometer waren langsamer als geplant.',
      );
    }
    return [
      if (check.isAboveZoneTwo)
        _text(
          'Your average heart rate was above zone 2.',
          'Ta fréquence cardiaque moyenne était au-dessus de la zone 2.',
          'Dein Durchschnittspuls lag über Zone 2.',
        ),
      if (check.isTooFast)
        _text(
          'You ran faster than planned.',
          'Tu as couru plus vite que prévu.',
          'Du bist schneller gelaufen als geplant.',
        ),
      if (check.isTooLong)
        _text(
          'You ran much farther than planned.',
          'Tu as couru bien plus loin que prévu.',
          'Du bist deutlich weiter gelaufen als geplant.',
        ),
      if (check.isAboveZoneTwo || check.isTooFast)
        _text(
          'Run easy sessions so calmly that you can still hold a conversation.',
          'Cours les séances faciles assez calmement pour pouvoir encore parler.',
          'Lauf lockere Einheiten so ruhig, dass du dich noch unterhalten kannst.',
        ),
    ].join(' ');
  }

  String get openSession =>
      _text('Open session', 'Ouvrir la séance', 'Einheit öffnen');

  /// What there is of a day for VoiceOver, behind [calendarDay].
  String? trainingOfDay(List<SessionStatus> sessions) => sessions.isEmpty
      ? null
      : [
          for (final status in sessions)
            '${sessionKind(status.session.kind)}: '
                '${_uncapitalized(verdict(status.verdict))}',
        ].join(', ').replaceAll(': ', _text(': ', '\u00a0: ', ': '));

  String get noPlan => _text(
    'No training plan yet',
    'Pas encore de plan d’entraînement',
    'Noch kein Trainingsplan',
  );
  String get noPlanHint => _text(
    'Pick a race or a fitness target. RunningMate plans the sessions from your recent runs.',
    'Choisis une compétition ou un objectif de forme. RunningMate planifie les séances à partir de '
        'tes dernières courses.',
    'Wähle einen Wettkampf oder ein Fitnessziel. RunningMate plant die Einheiten aus deinen '
        'letzten Läufen.',
  );
  String get createPlan => _text(
    'Create training plan',
    'Créer un plan d’entraînement',
    'Trainingsplan erstellen',
  );
  String get newPlan => _text(
    'New training plan',
    'Nouveau plan d’entraînement',
    'Neuer Trainingsplan',
  );

  /// The name of a plan: the one the user gave it, else what it is for in the language of the app.
  String planName(TrainingPlan plan) => isMacPlanName(plan)
      ? planTarget(plan.target, plan.kilometers, plan.targetTime)
      : plan.name;

  /// `10 km in 45:00`, or `Get in shape`.
  String planTarget(TrainingTarget target, double? kilometers, num? seconds) =>
      target == TrainingTarget.race && kilometers != null
      ? _raceInWords(kilometers, seconds)
      : trainingTarget(target);

  // Making a plan.

  /// `Step 1 of 3`; [step] is from 0 on.
  String stepOf(int step, int steps) {
    final (n, all) = (number(step + 1), number(steps));
    return _text('Step $n of $all', 'Étape $n sur $all', 'Schritt $n von $all');
  }

  String get back => _text('Back', 'Retour', 'Zurück');
  String get next => _text('Next', 'Suivant', 'Weiter');
  String get createThisPlan =>
      _text('Create plan', 'Créer le plan', 'Plan erstellen');
  String get trainingFor =>
      _text('Training for', 'Entraînement pour', 'Training für');
  String trainingTarget(TrainingTarget target) => switch (target) {
    TrainingTarget.race => sessionKind(SessionKind.race),
    TrainingTarget.shape => _text(
      'Get in shape',
      'Retrouver la forme',
      'In Form kommen',
    ),
    TrainingTarget.fitness => _text(
      'More fitness',
      'Améliorer sa condition',
      'Mehr Fitness',
    ),
  };
  String planRace(PlanRace race) => switch (race.kilometers) {
    final kilometers? => _raceInWords(kilometers, null),
    null => _text('Other distance', 'Autre distance', 'Andere Distanz'),
  };

  /// `1 to 100 km`.
  String kilometersFromTo(double from, double to) =>
      '${_fromTo(number(from), number(to))} km';
  String get targetTime => _text('Target time', 'Temps visé', 'Zielzeit');
  String get weeks => _text('Weeks', 'Semaines', 'Wochen');

  /// `1 to 52`.
  String weeksFromTo(int from, int to) => _fromTo(number(from), number(to));
  String get trainingDays =>
      _text('Training days', 'Jours d’entraînement', 'Trainingstage');
  String get longRunOn =>
      _text('Long run on', 'Sortie longue le', 'Langer Lauf am');

  /// `Monday` for 0.
  String weekdayName(int weekday) =>
      _capitalized(DateFormat.EEEE(_locale).format(_dayOnWeekday(weekday)));

  /// `Mon` for 0.
  String weekdayInShort(int weekday) => this.weekday(_dayOnWeekday(weekday));

  // January 1, 2024, was a Monday.
  static DateTime _dayOnWeekday(int weekday) => DateTime(2024, 1, 1 + weekday);

  String get readingRuns => _text(
    'Reading your runs of the last 6 months',
    'Lecture de tes courses des 6 derniers mois',
    'Deine Läufe der letzten 6 Monate werden gelesen',
  );
  String get runsNotAllRead => _text(
    'Not all of your runs could be read. The plan starts from those that are known.',
    'Toutes tes courses n’ont pas pu être lues. Le plan part de celles qui sont connues.',
    'Nicht alle deine Läufe ließen sich lesen. Der Plan geht von den bekannten aus.',
  );
  String get lastSixMonths => _text(
    'Your last 6 months',
    'Tes 6 derniers mois',
    'Deine letzten 6 Monate',
  );
  String get perWeek => _text('a week', 'par semaine', 'pro Woche');
  String get longestRun => _text('longest', 'la plus longue', 'längster');

  /// `2.6 runs`.
  String runsOnAverage(double runs) {
    final rounded = (runs * 10).round() / 10;
    final isOne = _text(rounded == 1, rounded < 2, rounded == 1);
    final n = plannedKilometers(rounded);
    return '$n ${isOne ? _text('run', 'course', 'Lauf') : _text('runs', 'courses', 'Läufe')}';
  }

  /// `24 sessions until Sun, January 24`.
  String sessionsUntil(int sessions, DateTime end) {
    final all = '${number(sessions)} ${sessionsUnit(sessions)}';
    final day = weekdayAndDate(end);
    return _text('$all until $day', '$all jusqu’au $day', '$all bis $day');
  }

  /// For VoiceOver: `Week 1, Base, 3 sessions, 21 km`.
  String weekInWords(PlanWeek week) {
    final n = number(week.number + 1);
    final sessions = week.sessions.length;
    return [
      _text('Week $n', 'Semaine $n', 'Woche $n'),
      phaseOfWeek(week),
      '${number(sessions)} ${sessionsUnit(sessions)}',
      '${plannedKilometers(week.plannedKilometers)} km',
    ].join(', ');
  }

  String get easySessions => _text('easy', 'facile', 'locker');
  String get hardSessions => _text(
    'Tempo, intervals, race',
    'Seuil, fractionné, compétition',
    'Tempo, Intervalle, Wettkampf',
  );
  String get alsoAsGoal => _text(
    'Also create as a goal',
    'Créer aussi comme objectif',
    'Auch als Ziel anlegen',
  );

  /// The [goal] that goes with a plan: `10 km in under 45:00 by January 24`.
  String goalOfPlan(Goal goal) {
    final km = '${plannedKilometers(goal.target)} km';
    final date = DateFormat.MMMMd(_locale).format(goal.end!);
    if (!goal.perActivity) {
      return _text(
        '$km every week until $date',
        '$km chaque semaine jusqu’au $date',
        '$km jede Woche bis $date',
      );
    }
    final seconds = goal.maxDuration;
    if (seconds == null) {
      return _text(
        '$km in one run by $date',
        '$km en une course d’ici le $date',
        '$km in einem Lauf bis $date',
      );
    }
    final time = clock(Duration(seconds: seconds));
    return _text(
      '$km in under $time by $date',
      '$km en moins de $time d’ici le $date',
      '$km in unter $time bis $date',
    );
  }

  /// What a [warning] about [plan] says, and what its button does; null without one.
  ({String title, String text, String? button}) planWarning(
    PlanWarning warning,
    NewPlan plan,
  ) {
    final NewPlan(:input, :baseline) = plan;
    final race = '${plannedKilometers(input.kilometers ?? 0)} km';
    final changeTime = _text(
      'Change target time',
      'Modifier le temps visé',
      'Zielzeit ändern',
    );
    switch (warning) {
      case TooShort(:final weeks):
        final usual = '${number(weeks)} ${weeksUnit(weeks)}';
        final own = number(input.weeks);
        return (
          title: _text('Short plan', 'Plan court', 'Kurzer Plan'),
          text: _text(
            'Plans for $race usually take $usual or more. Yours has $own.',
            'Un plan pour $race dure en général $usual ou plus. Le tien en a $own.',
            'Pläne für $race dauern üblicherweise $usual oder länger. Deiner hat $own.',
          ),
          button: _text(
            'Change weeks',
            'Modifier les semaines',
            'Wochen ändern',
          ),
        );
      case LowVolume(:final kilometers):
        final usual = number(kilometers);
        final own = number(baseline.weekly);
        final start = input.weeks == 1
            // The week of the race.
            ? ''
            : plan.buildsOnEarlierRuns
            ? _text(
                ' Before that you ran more, and the plan builds on it.',
                ' Avant, tu courais plus, et le plan part de là.',
                ' Davor bist du mehr gelaufen, darauf baut der Plan auf.',
              )
            : _text(
                ' The plan starts gently.',
                ' Le plan commence en douceur.',
                ' Der Plan beginnt sanft.',
              );
        return (
          title: _text('Little running', 'Peu couru', 'Wenig gelaufen'),
          text: _text(
            '$race usually build on about $usual km a week, you run $own at the moment.$start',
            '$race se préparent en général sur environ $usual km par semaine, tu en cours $own en '
                'ce moment.$start',
            '$race bauen meist auf etwa $usual km pro Woche auf, du läufst zurzeit $own.$start',
          ),
          button: null,
        );
      case NoPaces():
        final (text, button) = input.target != TrainingTarget.race
            ? (
                _text(
                  'There are too few runs for paces, so the sessions only have distances. Only for a '
                      'race can you set a target time that gives them paces.',
                  'Il y a trop peu de courses pour des allures, les séances n’ont donc que des '
                      'distances. Seule une compétition peut avoir un temps visé, qui leur en donne.',
                  'Für Tempi gibt es zu wenige Läufe. Die Einheiten haben deshalb nur Distanzen. Nur '
                      'für einen Wettkampf kannst du eine Zielzeit angeben, mit der sie Tempi bekommen.',
                ),
                _text('Change target', 'Modifier l’objectif', 'Ziel ändern'),
              )
            : input.targetSeconds == null
            ? (
                _text(
                  'There are too few runs for paces, so the sessions only have distances. With a '
                      'target time they get paces.',
                  'Il y a trop peu de courses pour des allures, les séances n’ont donc que des '
                      'distances. Avec un temps visé, elles auront des allures.',
                  'Für Tempi gibt es zu wenige Läufe. Die Einheiten haben deshalb nur Distanzen. Mit '
                      'einer Zielzeit bekommen sie Tempi.',
                ),
                _text(
                  'Set target time',
                  'Indiquer un temps visé',
                  'Zielzeit angeben',
                ),
              )
            : (
                _text(
                  'There are too few runs for paces, and this target time gives none, either. Easy '
                      'and long runs only have distances.',
                  'Il y a trop peu de courses pour des allures, et ce temps visé n’en donne pas non '
                      'plus. Les courses faciles et longues n’ont que des distances.',
                  'Für Tempi gibt es zu wenige Läufe, und auch aus dieser Zielzeit ergeben sich keine. '
                      'Lockere und lange Läufe haben nur Distanzen.',
                ),
                changeTime,
              );
        return (
          title: _text(
            'No paces yet',
            'Pas encore d’allures',
            'Noch keine Tempi',
          ),
          text: text,
          button: button,
        );
      case Ambitious(:final vo2max):
        final time = clock(Duration(seconds: input.targetSeconds!));
        final (wants, has) = (number(vo2max), number(baseline.vo2max!));
        return (
          title: _text(
            'Ambitious target time',
            'Temps visé ambitieux',
            'Ehrgeizige Zielzeit',
          ),
          text: _text(
            '$time needs a VO2max of about $wants, yours is $has. The training starts where you are.',
            '$time demande une VO2max d’environ $wants, la tienne est de $has. L’entraînement '
                'commence à ton niveau actuel.',
            '$time braucht eine VO2max von etwa $wants, deine liegt bei $has. Das Training beginnt '
                'dort, wo du stehst.',
          ),
          button: changeTime,
        );
    }
  }

  String planState(PlanState state) => switch (state) {
    PlanState.planned => _text('Planned', 'Prévu', 'Geplant'),
    PlanState.active => _text('Active', 'Actif', 'Aktiv'),
    PlanState.finished => _text('Ended', 'Terminé', 'Beendet'),
  };

  /// `Week 4 of 8`; [week] is from 0 on.
  String weekOfPlan(int week, int weeks) {
    final (n, all) = (number(week + 1), number(weeks));
    return _text('Week $n of $all', 'Semaine $n sur $all', 'Woche $n von $all');
  }

  /// Where a plan stands: `Week 4 of 8`, `from Mon, Feb 1` or the day it ended.
  String _planStand(PlanProgress progress) {
    final plan = progress.plan;
    final start = shortDay(plan.start);
    return switch (progress.state) {
      PlanState.active => weekOfPlan(progress.week, plan.weeks),
      PlanState.planned => _text('from $start', 'dès $start', 'ab $start'),
      PlanState.finished => _dayInYear(progress.end, progress.today),
    };
  }

  String _dayInYear(DateTime day, DateTime today) => day.year == today.year
      ? dayAndMonth(day)
      : DateFormat.yMMMd(_locale).format(day);

  /// `Active · Week 4 of 8`.
  String planInShort(PlanProgress progress) =>
      '${planState(progress.state)} · ${_planStand(progress)}';

  /// The plans in one line, by the one that is shown first; null without any.
  String trainingState(PlanProgress? first) => first == null
      ? noPlan
      : '${planName(first.plan)} · '
            '${first.state == PlanState.active ? _planStand(first) : planInShort(first)}';

  /// `Sun, January 24`.
  String weekdayAndDate(DateTime day) {
    final date = DateFormat.MMMMd(_locale).format(day);
    return _text(
      '${weekday(day)}, $date',
      '${weekday(day)} $date',
      '${weekday(day)}, $date',
    );
  }

  /// When a plan is: `Sun, January 24 · in 31 days`, once it ended `Aug 31 to Oct 25 · 8 weeks`.
  String planDates(PlanProgress progress) {
    final PlanProgress(:end, today: now, :plan) = progress;
    if (progress.state == PlanState.finished) {
      final dates = _fromTo(_dayInYear(plan.start, now), _dayInYear(end, now));
      return '$dates · ${planWeeks(plan.weeks)}';
    }
    final day = weekdayAndDate(end);
    final left = daysBetween(end, now);
    if (left == 0) return '$day · $today';
    final n = number(left);
    final inDays = _plural(
      left,
      ('in $n day', 'in $n days'),
      ('dans $n jour', 'dans $n jours'),
      ('in $n Tag', 'in $n Tagen'),
    );
    return '$day · $inDays';
  }

  /// `8 weeks`.
  String planWeeks(int count) => '${number(count)} ${weeksUnit(count)}';
  String weeksUnit(int count) => _plural(
    count,
    ('week', 'weeks'),
    ('semaine', 'semaines'),
    ('Woche', 'Wochen'),
  );
  String sessionsUnit(int count) => _plural(
    count,
    ('session', 'sessions'),
    ('séance', 'séances'),
    ('Einheit', 'Einheiten'),
  );

  String phase(Phase phase) => switch (phase) {
    Phase.base => _text('Base', 'Base', 'Grundlage'),
    Phase.build => _text('Build', 'Développement', 'Aufbau'),
    Phase.peak => _text('Peak', 'Pic', 'Spitze'),
    Phase.taper => _text('Taper', 'Affûtage', 'Tapering'),
    Phase.recovery => _text('easier', 'allégé', 'leichter'),
  };

  /// `Build, easier`.
  String phaseOfWeek(PlanWeek week) => [
    if (week.phase == Phase.recovery)
      _capitalized(phase(Phase.recovery))
    else ...[
      phase(week.phase),
      if (week.isEasier) phase(Phase.recovery),
    ],
  ].join(', ');

  /// The phases of a plan and where it is, for VoiceOver.
  String phases(List<PlanWeek> weeks, int? current) {
    final names = <String>[];
    for (final week in weeks) {
      final name = phase(week.phase);
      if (names.lastOrNull != name) names.add(name);
    }
    final list = names.join(', ');
    return [
      _text('Phases: $list', 'Phases\u00a0: $list', 'Phasen: $list'),
      if (current != null) weekOfPlan(current, weeks.length),
    ].join('. ');
  }

  String get asPlanned => _text('as planned', 'comme prévu', 'wie geplant');
  String get differently => _text('differently', 'avec écart', 'abweichend');
  String get missed => _text('missed', 'manquées', 'verpasst');

  /// `of 193.5`, behind what was run.
  String ofKilometers(double kilometers) {
    final km = plannedKilometers(kilometers);
    return _text('of $km', 'sur $km', 'von $km');
  }

  String get easyPace => _text('Easy', 'Facile', 'Locker');
  String get thresholdPace => _text('Threshold', 'Seuil', 'Schwelle');
  String get intervalPace => _text('Intervals', 'Fractionné', 'Intervalle');
  String get racePace => _text('Race', 'Compétition', 'Wettkampf');

  /// `Dec 21–27` in short.
  String shortWeek(DateTime monday, DateTime sunday) {
    if (monday.month != sunday.month) {
      return '${dayAndMonth(monday)} – ${dayAndMonth(sunday)}';
    }
    return _text(
      '${dayAndMonth(monday)}–${sunday.day}',
      '${monday.day}–${dayAndMonth(sunday)}',
      '${monday.day}.–${dayAndMonth(sunday)}',
    );
  }

  String get addSession =>
      _text('Add session', 'Ajouter une séance', 'Einheit hinzufügen');

  /// `14.5 of 19.0 km`; [kilometers] is null while it is not known.
  String kilometersOfWeek(double? kilometers, double planned) {
    final done = kilometers == null ? '–' : number(kilometers, decimals: 1);
    final all = number(planned, decimals: 1);
    return _text('$done of $all km', '$done sur $all km', '$done von $all km');
  }

  String get adaptPlan =>
      _text('Adapt plan', 'Adapter le plan', 'Plan anpassen');
  String adaptPlanHint(PlanState state) => state == PlanState.planned
      ? _text(
          'Plans again from your recent runs',
          'Recalcule à partir de tes dernières courses',
          'Rechnet mit deinen letzten Läufen neu',
        )
      : _text(
          'Plans again from today on, changed sessions stay',
          'Recalcule à partir d’aujourd’hui, les séances modifiées restent',
          'Rechnet ab heute neu, geänderte Einheiten bleiben',
        );
  String get rename => _text('Rename', 'Renommer', 'Umbenennen');
  String get archive => _text('Archive', 'Archiver', 'Archivieren');
  String get archiveHint => _text(
    'Hides it without deleting anything',
    'Le masque sans rien supprimer',
    'Ausblenden, ohne etwas zu löschen',
  );
  String get restorePlanHint => _text(
    'Shows it among the others again',
    'L’affiche à nouveau avec les autres',
    'Wieder bei den anderen zeigen',
  );
  String get archivedState => _text('Archived', 'Archivé', 'Archiviert');
  String get deletePlan =>
      _text('Delete plan', 'Supprimer le plan', 'Plan löschen');
  String get deletePlanQuestion =>
      _text('Delete plan?', 'Supprimer le plan\u00a0?', 'Plan löschen?');

  /// What deleting does; only a Mac that keeps the plans, too, loses it.
  String deletePlanHint(int sessions, {required bool isShared}) {
    final n = number(sessions);
    final goes = sessions == 0
        ? _text(
            'The plan is deleted',
            'Le plan est supprimé',
            'Der Plan wird gelöscht',
          )
        : _plural(
            sessions,
            (
              'The plan and its session are deleted',
              'The plan and its $n sessions are deleted',
            ),
            (
              'Le plan et sa séance sont supprimés',
              'Le plan et ses $n séances sont supprimés',
            ),
            (
              'Der Plan und seine Einheit werden gelöscht',
              'Der Plan und seine $n Einheiten werden gelöscht',
            ),
          );
    final onMac = isShared
        ? _text(', on the Mac, too', ', sur le Mac aussi', ', auch auf dem Mac')
        : '';
    return _text(
      '$goes$onMac. Your runs and your goals stay.',
      '$goes$onMac. Tes courses et tes objectifs restent.',
      '$goes$onMac. Deine Läufe und deine Ziele bleiben.',
    );
  }

  String get showArchivedPlans => _text(
    'Show archived',
    'Afficher les plans archivés',
    'Archivierte zeigen',
  );
  String planCount(int count) {
    final n = number(count);
    return _plural(count, ('$n plan', '$n plans'), ('$n plan', '$n plans'), (
      '$n Plan',
      '$n Pläne',
    ));
  }

  // Changing a session or a plan.

  String get newSession =>
      _text('New session', 'Nouvelle séance', 'Neue Einheit');
  String get kindOfSession => _text('Kind', 'Type', 'Art');

  /// `Easy`, where it is clear that it is a run.
  String kindInShort(SessionKind kind) => switch (kind) {
    SessionKind.easy => easyPace,
    SessionKind.recovery => _text('Recovery', 'Récupération', 'Regeneration'),
    SessionKind.long => _text('Long', 'Longue', 'Lang'),
    SessionKind.tempo => _text('Tempo', 'Seuil', 'Tempolauf'),
    SessionKind.intervals || SessionKind.race => sessionKind(kind),
  };
  String get task => _text('Task', 'Consigne', 'Aufgabe');
  String get date => _text('Date', 'Date', 'Datum');

  /// The faster end of a pace.
  String get paceFrom => _text('Pace from', 'Allure de', 'Tempo von');
  String get paceTo => _text('Pace to', 'Allure à', 'Tempo bis');

  /// Of a value that has to be entered.
  String get stillMissing =>
      _text('Still missing', 'Manque encore', 'Fehlt noch');
  String atMostKilometers(double most) {
    final km = '${number(most)} km';
    return _text('At most $km', '$km au plus', 'Höchstens $km');
  }

  /// The fast parts of a session.
  String get structure => _text('Structure', 'Structure', 'Aufbau');
  String get repetitions =>
      _text('Repetitions', 'Répétitions', 'Wiederholungen');
  String get timeEach => _text('Time each', 'Durée chacune', 'Dauer je');
  String get distanceEach =>
      _text('Distance each', 'Distance chacune', 'Distanz je');
  String get rest => _text('Rest', 'Pause', 'Pause');
  String get note => _text('Note', 'Note', 'Notiz');
  String get noteHint => _text(
    'For example: a lap in the park',
    'Par exemple\u00a0: un tour au parc',
    'Zum Beispiel: Runde im Park',
  );
  String get skipSession => _text('Skip', 'Sauter', 'Auslassen');
  String get notSkipped =>
      _text('Not skipped', 'Ne pas sauter', 'Nicht ausgelassen');
  String get deleteSession =>
      _text('Delete session', 'Supprimer la séance', 'Einheit löschen');
  String get deleteSessionQuestion => _text(
    'Delete session?',
    'Supprimer la séance\u00a0?',
    'Einheit löschen?',
  );

  /// As [deletePlanHint].
  String deleteSessionHint({required bool isShared}) => isShared
      ? _text(
          'It disappears from the plan, on the Mac, too. Your runs stay.',
          'Elle disparaît du plan, sur le Mac aussi. Tes courses restent.',
          'Sie verschwindet aus dem Plan, auch auf dem Mac. Deine Läufe bleiben.',
        )
      : _text(
          'It disappears from the plan. Your runs stay.',
          'Elle disparaît du plan. Tes courses restent.',
          'Sie verschwindet aus dem Plan. Deine Läufe bleiben.',
        );

  /// The run that did a session.
  String get sessionRun => _text('Run', 'Course', 'Lauf');
  String get matchAutomatically => _text(
    'Match automatically',
    'Associer automatiquement',
    'Automatisch zuordnen',
  );

  /// `Run of Dec 24, 8.42 km`.
  String runOf(DateTime day, double kilometers) {
    final run = '${dayAndMonth(day)}, ${number(kilometers, decimals: 2)} km';
    return _text('Run of $run', 'Course du $run', 'Lauf vom $run');
  }

  String get noMatchingRun => _text(
    'No matching run',
    'Aucune course correspondante',
    'Kein passender Lauf',
  );

  /// `Mon, Dec 21 · 6.05 km`.
  String runOnDay(DateTime day, double kilometers) =>
      '${shortDay(day)} · ${number(kilometers, decimals: 2)} km';

  /// Of a run that did the session of another [day].
  String belongsTo(DateTime day) {
    final other = shortDay(day);
    return _text(
      'Already belongs to $other',
      'Déjà pour la séance du $other',
      'Gehört schon zu $other',
    );
  }

  String get noRunForSession => _text(
    'No run for this session',
    'Aucune course pour cette séance',
    'Kein Lauf für diese Einheit',
  );
  String noRunHint({required bool isOver}) => isOver
      ? _text(
          'Then counts as missed',
          'Compte alors comme manquée',
          'Zählt dann als verpasst',
        )
      : _text(
          'Counts as missed after its day',
          'Compte comme manquée après ce jour',
          'Zählt nach diesem Tag als verpasst',
        );

  String get renamePlan =>
      _text('Rename plan', 'Renommer le plan', 'Plan umbenennen');
  String get adaptPlanQuestion =>
      _text('Adapt plan?', 'Adapter le plan\u00a0?', 'Plan anpassen?');
  String adaptPlanText(PlanState state) {
    final what = state == PlanState.planned
        ? _text(
            'The sessions are planned again from your recent runs.',
            'Les séances sont recalculées à partir de tes dernières courses.',
            'Die Einheiten werden aus deinen letzten Läufen neu geplant.',
          )
        : _text(
            'The sessions from today on are planned again from your recent runs.',
            'Les séances à partir d’aujourd’hui sont recalculées à partir de tes dernières courses.',
            'Die Einheiten ab heute werden aus deinen letzten Läufen neu geplant.',
          );
    return '$what ${_text('Those you changed, skipped or matched with a run yourself stay.', 'Celles que tu as modifiées, sautées ou associées toi-même à une course restent.', 'Die du geändert, ausgelassen oder selbst einem Lauf zugeordnet hast, bleiben.')}';
  }

  String get planAdapted => _text(
    'Plan adapted to your recent runs',
    'Plan adapté à tes dernières courses',
    'Plan an deine letzten Läufe angepasst',
  );
}

class _TextsDelegate extends LocalizationsDelegate<Texts> {
  const _TextsDelegate();

  @override
  bool isSupported(Locale locale) => Texts._isKnown(locale);

  @override
  Future<Texts> load(Locale locale) => SynchronousFuture(Texts(locale));

  @override
  bool shouldReload(_TextsDelegate old) => false;
}
