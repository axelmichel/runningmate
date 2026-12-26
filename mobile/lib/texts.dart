import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'goals/goals.dart';
import 'health/course.dart';
import 'health/daily.dart';
import 'health/fitness.dart';
import 'health/model.dart';
import 'health/period.dart';
import 'health/recording.dart';
import 'health/training_effect.dart';
import 'mac/mac_controller.dart';
import 'mac/mac_pairing.dart';
import 'profile/matching.dart';
import 'profile/profile.dart';
import 'profile/training.dart';
import 'profile/zones.dart';
import 'providers.dart';
import 'providers/provider_controller.dart';
import 'sport_names.dart';

/// Every text of the app in English and German, and how it writes values.
class Texts {
  Texts(Locale locale)
    : _german = locale.languageCode == 'de',
      _locale = locale.languageCode;

  final bool _german;
  final String _locale;

  static const supportedLocales = [Locale('en'), Locale('de')];
  static const LocalizationsDelegate<Texts> delegate = _TextsDelegate();

  static Texts of(BuildContext context) =>
      Localizations.of<Texts>(context, Texts)!;

  String _text(String english, String german) => _german ? german : english;

  String get workouts => _text('Activities', 'Aktivitäten');
  String get dailyValues => _text('Daily values', 'Tageswerte');
  String get connections => _text('Connections', 'Verbindungen');
  String get readAgain =>
      _text('Read Apple Health again', 'Apple Health neu lesen');
  String updated(int activities) => _text(
    'Updated: ${activityCount(activities)}',
    'Aktualisiert: ${activityCount(activities)}',
  );

  /// While all activities are read for the first time, back to [from] so far.
  String firstRead(DateTime from) => _text(
    'Reading all your activities once, back to ${month(from)} so far',
    'Alle deine Aktivitäten werden einmal gelesen, bisher zurück bis ${month(from)}',
  );

  String get noWorkouts =>
      _text('No activities found', 'Keine Aktivitäten gefunden');
  String get noDailyValues =>
      _text('No daily values found', 'Keine Tageswerte gefunden');
  String get valuesUpdated =>
      _text('Daily values updated', 'Tageswerte aktualisiert');

  /// While all daily values are read for the first time, back to [from] so far.
  String firstReadOfValues(DateTime from) => _text(
    'Reading all your daily values once, back to ${month(from)} so far',
    'Alle deine Tageswerte werden einmal gelesen, bisher zurück bis ${month(from)}',
  );

  /// `From Apple Health · 4 min ago`.
  String valuesReadAgo(DateTime readAt, DateTime now) =>
      '${_text('From Apple Health', 'Aus Apple Health')} · ${_ago(readAt, now)}';
  String get accessHint => _text(
    'RunningMate may not have access to your health data. To allow it, open the Health app, tap your '
        'profile picture, then Privacy > Apps > RunningMate, and turn everything on. You can also do this in '
        'the Settings app under Apps > Health (before iOS 18: Health) > Data Access & Devices > RunningMate. '
        'Then pull down here to read again.',
    'Vielleicht darf RunningMate deine Gesundheitsdaten nicht lesen. Um es zu erlauben, öffne die App '
        'Health, tippe auf dein Profilbild, dann auf Datenschutz > Apps > RunningMate und schalte alles ein. '
        'Das geht auch in der App Einstellungen unter Apps > Health (vor iOS 18: Health) > Datenzugriff & '
        'Geräte > RunningMate. Zieh danach hier nach unten, um neu zu lesen.',
  );
  String get readFailed => _text(
    'Apple Health could not be read. Pull down to try again.',
    'Apple Health konnte nicht gelesen werden. Zieh nach unten, um es erneut zu versuchen.',
  );

  String get requestFailed => _text(
    'Apple Health could not be asked for access. Some devices do not have it, such as older iPads. '
        'Pull down to try again.',
    'Apple Health konnte nicht um Zugriff gebeten werden. Manche Geräte haben es nicht, zum Beispiel '
        'ältere iPads. Zieh nach unten, um es erneut zu versuchen.',
  );

  String get previousMonth => _text('Previous month', 'Voriger Monat');
  String get nextMonth => _text('Next month', 'Nächster Monat');
  String get previousWeek => _text('Previous week', 'Vorige Woche');
  String get nextWeek => _text('Next week', 'Nächste Woche');
  String get showAll => _text('Show all', 'Alle zeigen');
  String get today => _text('today', 'heute');
  String get newMark => _text('New', 'Neu');
  String get newMarkSpoken => _text('new', 'neu');
  String newCount(int count) =>
      _text('${number(count)} new', '${number(count)} neu');
  String get hoursUnit => _text('h', 'Std.');

  String activityCount(int count) => switch (count) {
    0 => _text('no activity', 'keine Aktivität'),
    1 => _text('1 activity', '1 Aktivität'),
    _ => _text('${number(count)} activities', '${number(count)} Aktivitäten'),
  };
  String activeDays(int count) => count == 1
      ? _text('active day', 'aktiver Tag')
      : _text('active days', 'aktive Tage');

  /// How long ago Apple Health was read, seen at [now].
  String readAgo(DateTime readAt, DateTime now) =>
      now.difference(readAt).inMinutes < 1
      ? _text('Updated just now', 'Gerade abgeglichen')
      : _text(
          'Updated ${_ago(readAt, now)}',
          'Abgeglichen ${_ago(readAt, now)}',
        );

  /// `4 min ago`, and after a day `on Dec 24`.
  String _ago(DateTime time, DateTime now) {
    final ago = now.difference(time);
    if (ago.inMinutes < 1) return _text('just now', 'gerade eben');
    if (ago.inHours < 1) {
      return _text('${ago.inMinutes} min ago', 'vor ${ago.inMinutes} Min.');
    }
    if (ago.inDays < 1) {
      return _text('${ago.inHours} h ago', 'vor ${ago.inHours} Std.');
    }
    final date = DateFormat.MMMd(_locale).format(time);
    return _text('on $date', 'am $date');
  }

  /// `today, 9:20 AM` or `Thu, Dec 24, 9:20 AM`.
  String _when(DateTime time, DateTime now) =>
      '${dayOf(time) == dayOf(now) ? today : dayTitle(time, now)}, '
      '${timeOfDay(time)}';

  /// `Thu, Dec 24`, in German `Do, 24. Dez.`.
  String shortDay(DateTime day) =>
      DateFormat.MMMEd(_locale).format(day).replaceFirst('.,', ',');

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
    return _text(
      '$month ${monday.day}–${sunday.day}${withYear ? ', ${sunday.year}' : ''}',
      '${monday.day}.–${sunday.day}. $month${withYear ? ' ${sunday.year}' : ''}',
    );
  }

  /// [shortDay], with the year if it is not that of [today].
  String dayTitle(DateTime day, DateTime today) =>
      day.year == today.year ? shortDay(day) : '${shortDay(day)} ${day.year}';

  /// `7:12 AM`, in German `07:12 Uhr`.
  String atTime(DateTime time) {
    final clock = timeOfDay(time);
    return _text(clock, '$clock Uhr');
  }

  /// A full [hour] below the timeline of a day, 24 for its end: `6 AM`, in German `6 Uhr` at the
  /// ends and `10` between them.
  String hourOfDay(int hour, {required bool atEnd}) => _text(
    DateFormat.j(_locale).format(DateTime(2000, 1, 1, hour)),
    atEnd ? '$hour Uhr' : '$hour',
  );

  /// The timeline of a day for VoiceOver.
  String timeline(int from, int to, List<Workout> activities) {
    String end(int hour) => hourOfDay(hour, atEnd: true);
    final list = [
      for (final activity in activities)
        '${sport(activity.sport)} ${atTime(activity.start)} '
            '${_text('to', 'bis')} ${atTime(activity.end)}',
    ].join(', ');
    return _text(
      'Timeline from ${end(from)} to ${end(to)}: $list',
      'Tagesverlauf von ${end(from)} bis ${end(to)}: $list',
    );
  }

  /// A total time in hours and minutes: `13:11`.
  String totalTime(Duration duration) =>
      '${duration.inHours}:${duration.inMinutes.remainder(60).toString().padLeft(2, '0')}';

  String get dayPeriod => _text('Day', 'Tag');
  String get weekPeriod => _text('Week', 'Woche');
  String get monthPeriod => _text('Month', 'Monat');

  String get pace => _text('Pace', 'Tempo');
  String get pulse => _text('Heart rate', 'Puls');
  String get elevation => _text('Elevation', 'Höhe');

  String get noRoute => _text('No route', 'Keine Strecke');
  String get heartRate => _text('Heart rate', 'Herzfrequenz');
  String get noHeartRate => _text('No heart rate', 'Keine Herzfrequenz');

  String get distance => _text('Distance', 'Distanz');
  String get duration => _text('Duration', 'Dauer');
  String get energy => _text('Energy', 'Energie');
  String get source => _text('Source', 'Quelle');
  String get averageSpeed => _text('Speed (average)', 'Tempo (Schnitt)');
  String get elevationGain => _text('Elevation gain', 'Höhenmeter');
  String get syncedWith => _text('Synced with', 'Synchronisiert mit');
  String get runningMateOnMac =>
      _text('RunningMate on the Mac', 'RunningMate am Mac');
  String get connect => _text('Connect', 'Verbinden');

  /// Who wrote an activity to Apple Health, which need not be who recorded it.
  String from(String source) => _text('From $source', 'Von $source');

  /// The source of an activity, by its name in [Origin]; one that is not known by that name.
  String sourceName(String source, List<ActivityProvider> providers) =>
      switch (source) {
        Origin.file => _text('File', 'Datei'),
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
      'Hochgeladen ${_when(at, now)}',
    ),
    (AtProvider.uploaded || AtProvider.there, _) => _text(
      'Is there, too',
      'Auch dort vorhanden',
    ),
    (AtProvider.refused, _) => _text(
      'Not uploaded: $name could not use it',
      'Nicht hochgeladen: $name konnte damit nichts anfangen',
    ),
    (AtProvider.waiting, _) => _text(
      'Not uploaded yet',
      'Noch nicht hochgeladen',
    ),
    (AtProvider.leftOut, _) => _text(
      'Is not uploaded',
      'Wird nicht hochgeladen',
    ),
  };

  /// What an activity has to do with the paired Mac; [mac] is null before the exchange.
  String onMac(MacCopy? mac, DateTime now) => switch (mac) {
    null => _text('Not transferred yet', 'Noch nicht übertragen'),
    (state: MacState.there, at: final at?) => _text(
      'Transferred ${_when(at, now)}',
      'Übertragen ${_when(at, now)}',
    ),
    (state: MacState.there, at: _) => _text(
      'Already on the Mac',
      'War schon am Mac',
    ),
    (state: MacState.needsRoute, at: _) => _text(
      'Waits on the Mac for its route to be drawn',
      'Wartet am Mac darauf, dass du die Strecke zeichnest',
    ),
    (state: MacState.noRoute, at: _) => _text(
      'Not transferred, as it has no route',
      'Nicht übertragen, weil es keine Strecke gibt',
    ),
    (state: MacState.similar, at: _) => _text(
      'Not transferred: the Mac has a similar activity that day',
      'Nicht übertragen: Am Mac gibt es an dem Tag eine ähnliche Aktivität',
    ),
    (state: MacState.refused, at: _) => _text(
      'Not transferred: the Mac could not use it',
      'Nicht übertragen: Der Mac konnte damit nichts anfangen',
    ),
  };

  /// What the button beside the title did with the Mac.
  String syncOutcome(SyncOutcome outcome) => switch (outcome) {
    SyncDone(
      exchanged: (sent: 0, received: 0, deleted: 0, failed: 0),
      :final details,
      :final hasGoals,
    ) =>
      switch (_left(details, hasGoals: hasGoals)) {
        [] => allSynced,
        final left => _capitalized(left.join(', ')),
      },
    SyncDone(:final exchanged, :final details, :final hasGoals) => [
      _text(
        '${number(exchanged.sent)} sent to the Mac',
        '${number(exchanged.sent)} an den Mac gesendet',
      ),
      _text(
        '${number(exchanged.received)} received',
        '${number(exchanged.received)} empfangen',
      ),
      if (exchanged.deleted > 0)
        _text(
          '${number(exchanged.deleted)} deleted',
          '${number(exchanged.deleted)} gelöscht',
        ),
      if (exchanged.failed > 0)
        _text(
          '${number(exchanged.failed)} failed',
          '${number(exchanged.failed)} fehlgeschlagen',
        ),
      ..._left(details, hasGoals: hasGoals),
    ].join(', '),
    MacNotReached() => macNotReached,
    DisconnectedByMac() => '$disconnectedByMac. $pairAgain',
    HealthNotRead() => readFailed,
    SyncFailed() => syncFailed,
  };

  /// What the button beside the title says: [message], and the providers it did not work with. With
  /// one of them not everything is synced.
  String? withProviders(
    String? message,
    Iterable<(String name, ProviderProblem problem)> failing,
  ) {
    final parts = [
      if (message != null && (failing.isEmpty || message != allSynced)) message,
      for (final (name, problem) in failing)
        '$name: ${providerProblem(problem)}',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// What did not work beside the activities.
  List<String> _left(DetailsMatch details, {required bool hasGoals}) => [
    ?_detailsLeft(details),
    if (!hasGoals)
      _text(
        'your goals were not updated',
        'deine Ziele wurden nicht aktualisiert',
      ),
  ];

  /// Why the details are not matched; null if they are, or are not to be.
  String? _detailsLeft(DetailsMatch details) => switch (details) {
    DetailsMatch.off || DetailsMatch.done => null,
    DetailsMatch.differs => detailsDiffer,
    DetailsMatch.failed => _text(
      'your details were not matched',
      'deine Angaben wurden nicht abgeglichen',
    ),
  };
  String get detailsDiffer => _text(
    'your details differ on iPhone and Mac',
    'deine Angaben unterscheiden sich auf iPhone und Mac',
  );

  String get allSynced => _text('Everything is synced', 'Alles abgeglichen');
  String get macNotReached =>
      _text('The Mac was not reached', 'Der Mac wurde nicht erreicht');
  String get disconnectedByMac => _text(
    'This iPhone was disconnected on the Mac',
    'Dieses iPhone wurde am Mac getrennt',
  );
  String get pairAgain => _text(
    'Pair them again to go on syncing.',
    'Kopple beide neu, um weiter abzugleichen.',
  );
  String get healthNotRead => _text(
    'Apple Health could not be read',
    'Apple Health konnte nicht gelesen werden',
  );
  String get syncFailed =>
      _text('The sync did not work', 'Die Synchronisierung hat nicht geklappt');
  String get syncNow => _text('Sync now', 'Jetzt synchronisieren');
  String get syncing => _text('Syncing…', 'Synchronisiere…');
  String get syncingBoth => _text(
    'iPhone and Mac are exchanging activities',
    'iPhone und Mac gleichen sich ab',
  );
  String get notPaired => _text('Not paired yet', 'Noch nicht gekoppelt');
  String get whyPair => _text(
    'Pair your Mac to have the same activities on both.',
    'Kopple deinen Mac, um auf beiden dieselben Aktivitäten zu haben.',
  );
  String get macPaired =>
      _text('Paired with your Mac', 'Mit deinem Mac gekoppelt');
  String get notAllSynced =>
      _text('Not everything was synced', 'Nicht alles abgeglichen');

  static String _capitalized(String text) =>
      '${text[0].toUpperCase()}${text.substring(1)}';

  /// After a complete exchange: `4 min ago · in the same Wi-Fi`.
  String syncedInWifi(DateTime at, DateTime now) {
    final ago = _ago(at, now);
    return '${_capitalized(ago)} · '
        '${_text('in the same Wi-Fi', 'im selben WLAN')}';
  }

  /// [at] is null before the first complete exchange.
  String lastSync(DateTime? at, DateTime now) => at == null
      ? _text('Not synced yet', 'Noch nicht abgeglichen')
      : _text(
          'Last synced ${_ago(at, now)}',
          'Zuletzt abgeglichen ${_ago(at, now)}',
        );

  String get pair => _text('Pair', 'Koppeln');
  String get disconnect => _text('Disconnect', 'Trennen');
  String get disconnectTitle =>
      _text('Disconnect the Mac?', 'Verbindung zum Mac trennen?');
  String get disconnectHint => _text(
    'Activities and details stay on both. To pair again, disconnect the iPhone on the Mac, too: Sync > '
        'iPhone.',
    'Aktivitäten und Angaben bleiben auf beiden. Um neu zu koppeln, trenne das iPhone auch am Mac: '
        'Synchronisieren > iPhone.',
  );
  String get disconnectFailed => _text(
    'The Mac could not be disconnected. Try again.',
    'Der Mac konnte nicht getrennt werden. Versuche es noch einmal.',
  );
  String get cancel => _text('Cancel', 'Abbrechen');

  String get settings => _text('Settings', 'Einstellungen');
  String get connected => _text('Connected', 'Verbunden');
  String get add => _text('Add', 'Hinzufügen');
  String get choose => _text('Choose', 'Wählen');
  String get files => _text('TCX and GPX files', 'TCX- und GPX-Dateien');
  String get import => 'Import';
  String get export => 'Export';

  /// Which way activities go with a provider.
  String directions({required bool canImport, required bool canExport}) => [
    if (canImport) import,
    // Lower case within the English sentence.
    if (canExport) canImport ? _text('export', 'Export') : export,
  ].join(_text(' and ', ' und '));
  String get importFromFolder =>
      _text('Import from a folder', 'Import aus einem Ordner');

  /// `Import · today, 9:20 AM`; [readAt] is null before the first read.
  String importedAt(String directions, DateTime? readAt, DateTime now) =>
      [directions, if (readAt != null) _when(readAt, now)].join(' · ');

  String get noHealthAccess => _text('No access', 'Kein Zugriff');
  String get healthAccessMayBeMissing =>
      _text('Access may be missing', 'Vielleicht fehlt der Zugriff');

  /// Where iOS has the access to Apple Health; its settings open at the page of the app.
  String get healthAccessPath => _text(
    'In Settings: Health > Data Access & Devices > RunningMate',
    'In den Einstellungen: Health > Datenzugriff & Geräte > RunningMate',
  );

  /// Why nothing, or not everything, was exchanged with a provider, in a few words.
  String providerProblem(ProviderProblem problem) => switch (problem) {
    ProviderProblem.unreachable => _text('Not reached', 'Nicht erreicht'),
    ProviderProblem.unavailable => _text(
      'Unavailable at the moment',
      'Zurzeit nicht verfügbar',
    ),
    ProviderProblem.signInExpired => _text(
      'Sign-in expired',
      'Anmeldung abgelaufen',
    ),
    ProviderProblem.keyRefused => _text(
      'Client ID or secret refused',
      'Client-ID oder Secret abgelehnt',
    ),
    ProviderProblem.permissionMissing => _text(
      'Permission missing',
      'Berechtigung fehlt',
    ),
    ProviderProblem.incomplete => _text(
      'Not everything was transferred',
      'Nicht alles übertragen',
    ),
    ProviderProblem.failed => _text('Did not work', 'Hat nicht geklappt'),
  };

  /// What that means, and what to do about it.
  String providerProblemHint(
    ProviderProblem problem,
    String name,
  ) => switch (problem) {
    ProviderProblem.unreachable => _text(
      '$name was not reached or has trouble right now. Try again later.',
      '$name wurde nicht erreicht oder hat gerade eine Störung. Versuche es später noch '
          'einmal.',
    ),
    ProviderProblem.unavailable => _text(
      '$name works differently at the moment from what RunningMate knows, so signing in or '
          'transferring is not possible. Everything else keeps working.',
      '$name funktioniert zurzeit anders, als RunningMate es kennt. Anmelden oder '
          'Übertragen geht deshalb nicht. Alles andere läuft weiter.',
    ),
    ProviderProblem.signInExpired => _text(
      'Your sign-in at $name no longer counts. Sign in again to go on syncing.',
      'Deine Anmeldung bei $name gilt nicht mehr. Melde dich neu an, um weiter abzugleichen.',
    ),
    ProviderProblem.keyRefused => _text(
      '$name does not accept the client ID or secret. Sign in again and enter both anew.',
      '$name nimmt die Client-ID oder das Secret nicht an. Melde dich neu an und gib beides noch '
          'einmal ein.',
    ),
    ProviderProblem.permissionMissing => _text(
      'RunningMate may not do everything at $name that syncing needs. Sign in again and leave all '
          'boxes ticked there.',
      'RunningMate darf bei $name nicht alles, was der Abgleich braucht. Melde dich neu an und '
          'lass dort alle Häkchen gesetzt.',
    ),
    ProviderProblem.incomplete => _text(
      'Some activities could not be transferred, the others were.',
      'Einige Aktivitäten konnten nicht übertragen werden, die anderen schon.',
    ),
    ProviderProblem.failed => _text(
      'Something did not work on this iPhone. Try again.',
      'Auf diesem iPhone hat etwas nicht geklappt. Versuche es noch einmal.',
    ),
  };
  String get nothingTransferred =>
      _text('Nothing is transferred', 'Es wird nichts übertragen');
  String get signIn => _text('Sign in', 'Anmelden');
  String get signOut => _text('Sign out', 'Abmelden');
  String signOutTitle(String name) =>
      _text('Sign out of $name?', 'Bei $name abmelden?');
  String signOutHint(String name) => _text(
    'Your activities stay on this iPhone and at $name. What you chose here is reset.',
    'Deine Aktivitäten bleiben auf diesem iPhone und bei $name. Was du hier gewählt hast, wird '
        'zurückgesetzt.',
  );

  String connectProvider(String name) =>
      _text('Connect $name', '$name verbinden');
  String get chooseTransfer =>
      _text('Choose what is transferred.', 'Wähle, was übertragen wird.');
  String get whatIsTransferred =>
      _text('What is transferred.', 'Was übertragen wird.');
  String importFrom(String name) => _text(
    'Get new activities from $name',
    'Neue Aktivitäten aus $name holen',
  );
  String exportTo(String name) =>
      _text('Upload activities to $name', 'Aktivitäten zu $name hochladen');
  String get sports => _text('Sports', 'Sportarten');
  String get activitiesSince => _text('Activities since', 'Aktivitäten seit');
  String signInHint(String name) => _text(
    'RunningMate detects duplicate activities by start and distance. You only enter your password '
        'at $name.',
    'Doppelte Aktivitäten erkennt RunningMate an Start und Distanz. Dein Passwort gibst du nur bei '
        '$name ein.',
  );

  /// Above Garmin's sign-in page, and below that bar.
  String get signInToGarmin =>
      _text('Sign in to Garmin Connect', 'Bei Garmin Connect anmelden');
  String get credentialsOnlyToGarmin => _text(
    'Your sign-in details go only to Garmin.',
    'Deine Anmeldedaten gehen nur an Garmin.',
  );

  String signInAt(String name) =>
      _text('Sign in at $name', 'Bei $name anmelden');

  String ownAppAt(String name) =>
      _text('Your app at $name', 'Deine App bei $name');
  String ownAppHint(String name, String domain) => _text(
    '$name asks for an app of your own. Create one on its page, with “$domain” as the '
        'Authorization Callback Domain. Then enter its client ID and client secret here.',
    '$name verlangt eine eigene App. Lege sie auf der Seite von $name an, mit „$domain“ als '
        'Authorization Callback Domain. Gib danach hier ihre Client-ID und ihr Client-Secret ein.',
  );
  String openPageOf(String name) =>
      _text('Open the page of $name', 'Seite von $name öffnen');
  String get clientId => _text('Client ID', 'Client-ID');
  String get clientSecret => _text('Client secret', 'Client-Secret');
  String get enterBoth => _text(
    'Enter both the client ID and the client secret.',
    'Gib die Client-ID und das Client-Secret ein.',
  );
  String get keyStaysHere => _text(
    'Both are kept in the keychain of this iPhone, and are only sent to sign in and stay signed in.',
    'Beides liegt im Schlüsselbund dieses iPhones und wird nur gesendet, um dich anzumelden und '
        'angemeldet zu halten.',
  );
  String get keyStaysAfterSignOut => _text(
    'The client ID and secret stay in the keychain until you remove them.',
    'Client-ID und Secret bleiben im Schlüsselbund, bis du sie entfernst.',
  );

  String get pairTitle => _text('Pair with the Mac', 'Mit dem Mac koppeln');
  String get enterCode => _text(
    'Enter this code in RunningMate on the Mac.',
    'Gib diesen Code in RunningMate am Mac ein.',
  );
  String codeSpoken(String code) => 'Code ${code.split('').join(' ')}';
  List<String> get pairingSteps => [
    _text('Open RunningMate on the Mac.', 'Öffne RunningMate am Mac.'),
    _text(
      'Click Sync, then iPhone, and allow the connection.',
      'Klicke auf Synchronisieren, dann auf iPhone, und erlaube die Verbindung.',
    ),
    _text('Enter the code.', 'Gib den Code ein.'),
  ];
  String get newCode => _text('New code', 'Neuer Code');
  String get done => _text('Done', 'Fertig');

  /// The state of the pairing in a few words.
  String pairingStatus(PairingStatus status, int triesLeft) => switch (status) {
    PairingStatus.searching => _text(
      'Looking for your Mac…',
      'Suche deinen Mac…',
    ),
    PairingStatus.notFound => _text('Mac not found', 'Mac nicht gefunden'),
    PairingStatus.waiting => _text(
      'Waiting for your Mac…',
      'Warte auf deinen Mac…',
    ),
    PairingStatus.wrongCode => _text(
      'Wrong code, ${triesLeft == 1 ? '1 try' : '$triesLeft tries'} left',
      'Falscher Code, noch ${triesLeft == 1 ? '1 Versuch' : '$triesLeft Versuche'}',
    ),
    PairingStatus.taken => _text(
      'Mac is already paired',
      'Mac ist schon gekoppelt',
    ),
    PairingStatus.tooManyTries => _text(
      'Wrong code too often',
      'Code zu oft falsch',
    ),
    PairingStatus.expired => _text(
      'The code has expired',
      'Der Code ist abgelaufen',
    ),
    PairingStatus.notStored => _text(
      'Pairing did not work',
      'Koppeln hat nicht geklappt',
    ),
    PairingStatus.paired => macPaired,
  };

  /// What to do about it.
  String pairingHint(PairingStatus status) => switch (status) {
    PairingStatus.searching || PairingStatus.waiting => _text(
      'Both devices have to be in the same Wi-Fi. Your data goes directly from the iPhone to the '
          'Mac.',
      'Beide Geräte müssen im selben WLAN sein. Deine Daten gehen direkt vom iPhone zum Mac.',
    ),
    PairingStatus.notFound => _text(
      'Is RunningMate open on the Mac, the connection allowed there, and are both in the same '
          'Wi-Fi? The iPhone also needs access: Settings > Apps > RunningMate > Local Network. The '
          'search goes on.',
      'Ist RunningMate am Mac offen, die Verbindung dort erlaubt, und sind beide im selben WLAN? '
          'Auch das iPhone braucht Zugriff: Einstellungen > Apps > RunningMate > Lokales Netzwerk. '
          'Die Suche läuft weiter.',
    ),
    PairingStatus.wrongCode => _text(
      'Another code was entered on the Mac. Enter the one above there.',
      'Am Mac wurde ein anderer Code eingegeben. Gib dort den von oben ein.',
    ),
    PairingStatus.taken => _text(
      'An iPhone is paired with it. Disconnect that on the Mac first: Sync > iPhone.',
      'Ein iPhone ist mit ihm gekoppelt. Trenne es zuerst am Mac: Synchronisieren > iPhone.',
    ),
    PairingStatus.tooManyTries => _text(
      'For safety this code no longer counts. Create a new one.',
      'Zur Sicherheit gilt dieser Code nicht mehr. Erzeuge einen neuen.',
    ),
    PairingStatus.expired => _text(
      'A code is valid for five minutes. Create a new one.',
      'Ein Code gilt fünf Minuten. Erzeuge einen neuen.',
    ),
    PairingStatus.notStored => _text(
      'This iPhone could not store the connection. Disconnect the iPhone on the Mac (Sync > '
          'iPhone), then create a new code.',
      'Dieses iPhone konnte die Verbindung nicht speichern. Trenne das iPhone am Mac '
          '(Synchronisieren > iPhone) und erzeuge dann einen neuen Code.',
    ),
    PairingStatus.paired => _text(
      'Your activities and details are synced now and whenever you open the app. Where details '
          'differ, you choose first.',
      'Deine Aktivitäten und Angaben werden jetzt und bei jedem Öffnen der App abgeglichen. Wo sich '
          'Angaben unterscheiden, wählst du zuerst.',
    ),
  };

  String get analysis => _text('Analysis', 'Auswertung');
  String get course => _text('Curves', 'Verlauf');
  String get speed => _text('Speed', 'Geschwindigkeit');
  String get gap => 'GAP';
  String get paceAndGap => _text('Pace and GAP', 'Tempo und GAP');
  String get fasterAtTop => _text('faster at the top', 'oben schneller');
  String get placeOnCourse =>
      _text('Position on the curves', 'Stelle im Verlauf');

  /// What the analysis of an activity shows: `Curves, zones, effect and fitness`. Without heart rate
  /// it need not have any training to show.
  String analysisParts(Recording recording) => !recording.hasHeartRate
      ? course
      : recording.hasTrack
      ? _text(
          'Curves, zones, effect and fitness',
          'Verlauf, Zonen, Effekt und Fitness',
        )
      : _text('Curves, zones and effect', 'Verlauf, Zonen und Effekt');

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
      : _curveRange(curve, lowest, highest, '–');

  /// `12 to 58 m`.
  String curveRangeSpoken(CourseCurve curve, double lowest, double highest) =>
      _curveRange(curve, lowest, highest, _text(' to ', ' bis '));

  String _curveRange(
    CourseCurve curve,
    double lowest,
    double highest,
    String between,
  ) =>
      '${{
        curveValue(curve, lowest), //
        curveValue(curve, highest),
      }.join(between)} ${curveUnit(curve)}';

  /// A curve for VoiceOver: `Elevation over 8.4 km: 12 to 58 m`.
  String curveSummary(Course course, CourseCurve curve) {
    final (:lowest, :highest) = course.ranges[curve]!;
    final axis = switch (course.meters) {
      final meters? => '${coursePlace(meters, meters)} km',
      null => clock(course.timeAt(1)),
    };
    final range = curveRangeSpoken(curve, lowest, highest);
    return '${curveName(curve)} ${_text('over', 'über')} $axis: $range';
  }

  /// Kilometres along a route of [length] metres, finer on a short one.
  String coursePlace(double meters, double length) =>
      number(meters / 1000, decimals: length < 1000 ? 2 : 1);

  String afterTime(Duration time) =>
      _text('after ${clock(time)}', 'nach ${clock(time)}');

  /// Everything at [position] on the axis for VoiceOver:
  /// `Kilometer 3.6, after 19:33, Elevation 43 m`.
  String courseAt(Course course, double position) => [
    if (course.meters case final meters?)
      'Kilometer ${coursePlace(meters * position, meters)}',
    afterTime(course.timeAt(position)),
    for (final curve in course.curves.keys)
      if (course.valueAt(curve, position) case final value?)
        '${curveName(curve)} ${curveValue(curve, value)} ${curveUnit(curve)}',
  ].join(', ');

  String get heartRateNeeded => _text(
    'Zones and training effect are only there for activities with heart rate.',
    'Zonen und Trainingseffekt gibt es nur für Aktivitäten mit Herzfrequenz.',
  );

  /// If there is one, but only before or after the route.
  String get noHeartRateAlong =>
      _text('No heart rate along the route', 'Keine Herzfrequenz zur Strecke');
  String get heartRateNeededAlong => _text(
    'No measurement fits the points of the route. Without one there are no zones and no training '
        'effect.',
    'Zu den Punkten der Strecke passt keine Messung. Ohne sie gibt es keine Zonen und keinen '
        'Trainingseffekt.',
  );

  /// While route and heart rate of earlier activities are read once, back to [from] so far.
  String readingTraining(DateTime from) => _text(
    'Reading your earlier activities with their heart rate once, back to ${month(from)} so far',
    'Deine früheren Aktivitäten werden einmal mit ihrer Herzfrequenz gelesen, bisher zurück bis '
        '${month(from)}',
  );

  String averageBpm(double value) => '$average ${bpm(value)}';
  String get zonesNeeded => _text(
    'Set your zones to see how long you were in each of them.',
    'Lege deine Zonen fest, um zu sehen, wie lange du in welcher warst.',
  );
  String get setZones => _text('Set zones', 'Zonen festlegen');
  String get noZoneTimes => _text(
    'The heart rates are too far apart to count the time in each zone.',
    'Die Herzfrequenzen liegen zu weit auseinander, um die Zeit in den Zonen zu zählen.',
  );

  String get trainingEffect => _text('Training effect', 'Trainingseffekt');
  String get aerobic => _text('Aerobic', 'Aerob');
  String get anaerobic => _text('Anaerobic', 'Anaerob');

  /// The usual wording of a training effect, by its [effectLevel].
  String effectLevelName(int level) => switch (level) {
    0 => _text('No effect', 'Kein Effekt'),
    1 => _text('Minor', 'Gering'),
    2 => _text('Maintaining', 'Erhaltend'),
    3 => _text('Improving', 'Verbessernd'),
    4 => _text('Highly improving', 'Stark verbessernd'),
    _ => _text('Overreaching', 'Überlastend'),
  };
  String effectSpoken(String name, String value, String level) =>
      '$name: ${_text('$value of 5', '$value von 5')}, $level';
  String get recoveryTime => _text('Recovery time', 'Erholungszeit');

  /// Whole hours, and whole days above one, as in the desktop app.
  String recovery(double hours) {
    if (hours > 24) {
      final days = hours ~/ 24;
      return this.days(days);
    }
    return hours < 1
        ? _text('less than 1 h', 'unter 1 Std.')
        : '${hours.floor()} $hoursUnit';
  }

  String days(int count) => count == 1
      ? _text('1 day', '1 Tag')
      : _text('${number(count)} days', '${number(count)} Tage');
  String get peakEpoc => _text('Peak EPOC', 'EPOC-Spitze');

  String get effectScore => _text('Effect score', 'Effekt-Score');
  String scoreSpoken(int score, int highest) => _text(
    '$effectScore $score of $highest',
    '$effectScore $score von $highest',
  );
  String get noEffectScore => _text(
    'The effect score needs a route with altitude.',
    'Den Effekt-Score gibt es nur mit einer Strecke mit Höhe.',
  );

  /// What a score from 1 to 12 means, as in the desktop app.
  String aboutScore(int score) => switch (score) {
    <= 1 => _text(
      'Recovery – minimal training stimulus, good for recovery.',
      'Erholung – minimale Trainingsreize, gut zur Regeneration.',
    ),
    2 => _text(
      'Recovery – very light effort, maintains fitness but doesn’t improve it.',
      'Erholung – sehr leichte Belastung, erhält die Fitness, verbessert sie aber nicht.',
    ),
    3 => _text(
      'Base – light training, improves basic endurance.',
      'Grundlage – leichtes Training, verbessert die Grundausdauer.',
    ),
    4 => _text(
      'Base – moderate training, beneficial for building endurance.',
      'Grundlage – mäßiges Training, förderlich für den Ausdaueraufbau.',
    ),
    5 => _text(
      'Base – strong endurance training, prepares for harder sessions.',
      'Grundlage – kräftiges Ausdauertraining, bereitet auf härtere Einheiten vor.',
    ),
    6 => _text(
      'Tempo – improves aerobic capacity and sustainable speed.',
      'Tempo – verbessert die aerobe Kapazität und die dauerhaft haltbare Geschwindigkeit.',
    ),
    7 => _text(
      'Tempo – effective for increasing endurance performance.',
      'Tempo – effektiv zur Steigerung der Ausdauerleistung.',
    ),
    8 => _text(
      'Threshold – high-intensity effort, enhances lactate threshold.',
      'Schwelle – hochintensive Anstrengung, verbessert die Laktatschwelle.',
    ),
    9 => _text(
      'Threshold – very strong training effect, challenging but sustainable.',
      'Schwelle – sehr starker Trainingseffekt, fordernd, aber durchhaltbar.',
    ),
    10 => _text(
      'VO2max – near-maximal effort, improves oxygen utilization.',
      'VO2max – nahezu maximale Anstrengung, verbessert die Sauerstoffverwertung.',
    ),
    11 => _text(
      'VO2max – very high intensity, excellent for performance gains.',
      'VO2max – sehr hohe Intensität, ausgezeichnet für Leistungssteigerungen.',
    ),
    _ => _text(
      'Anaerobic – extreme effort, boosts speed and explosive power.',
      'Anaerob – extreme Anstrengung, steigert Geschwindigkeit und Explosivkraft.',
    ),
  };

  /// What the training effect was calculated with instead of a missing detail.
  List<String> effectNotes(
    HeartRateBasis basis,
    Vo2max? vo2max, {
    required bool fromSplits,
  }) => [
    ?switch (basis.maximumSource) {
      MaximumSource.entered => null,
      MaximumSource.zone5 => _text(
        'Maximum heart rate taken from the end of your zone 5: ${bpm(basis.maximum.toDouble())}.',
        'Maximalpuls aus dem Ende deiner Zone 5: ${bpm(basis.maximum.toDouble())}.',
      ),
      MaximumSource.age => _text(
        'Maximum heart rate estimated as 220 minus age: ${bpm(basis.maximum.toDouble())}.',
        'Maximalpuls geschätzt als 220 minus Alter: ${bpm(basis.maximum.toDouble())}.',
      ),
      MaximumSource.assumed => _text(
        'Maximum heart rate assumed: ${bpm(basis.maximum.toDouble())}.',
        'Maximalpuls angenommen: ${bpm(basis.maximum.toDouble())}.',
      ),
    },
    if (!basis.restingIsKnown)
      _text(
        'Resting heart rate assumed: ${bpm(basis.resting.toDouble())}.',
        'Ruhepuls angenommen: ${bpm(basis.resting.toDouble())}.',
      ),
    ?switch (vo2max) {
      (value: _, isEstimated: true) => null,
      (:final value, isEstimated: false) => _text(
        'VO2max ${number(value, decimals: 1)} from Apple Health, as there are too few runs to '
            'estimate it.',
        'VO2max ${number(value, decimals: 1)} aus Apple Health, weil es zu wenige Läufe gibt, um '
            'sie zu schätzen.',
      ),
      null => _text(
        'Rated for an average fitness, as there is no VO2max.',
        'Bewertet für eine durchschnittliche Fitness, weil es keine VO2max gibt.',
      ),
    },
    if (fromSplits)
      _text(
        'Calculated from averages per kilometre section, as the points of the route are too far '
            'apart.',
        'Berechnet aus Durchschnitten je Kilometerabschnitt, weil die Punkte der Strecke zu weit '
            'auseinander liegen.',
      ),
  ];

  String get fitnessTrend => _text('Fitness trend', 'Fitness-Trend');

  /// `90 days`, and with their end if that is not [today]: `90 days to Nov 3`.
  String trendDays(int days, DateTime end, DateTime today) => end == today
      ? this.days(days)
      : _text(
          '$days days to ${_dayAndYear(end, today)}',
          '$days Tage bis ${_dayAndYear(end, today)}',
        );
  String _dayAndYear(DateTime day, DateTime today) => day.year == today.year
      ? dayAndMonth(day)
      : DateFormat.yMMMd(_locale).format(day);
  String get fitness => _text('Fitness', 'Fitness');
  String get fatigue => _text('Fatigue', 'Ermüdung');
  String get form => _text('Form', 'Form');

  /// `+12`, `−12` or `0`.
  String signed(double value) {
    final size = number(value.abs());
    return size == '0' ? size : '${value > 0 ? '+' : '−'}$size';
  }

  /// The charts of the trend for VoiceOver.
  String fitnessChart(int days) => _text(
    'Fitness and fatigue over $days days',
    'Fitness und Ermüdung über $days Tage',
  );
  String formChart(int days) =>
      _text('Form over $days days', 'Form über $days Tage');
  String shortMonth(DateTime day) => DateFormat.MMM(_locale).format(day);

  String formZone(FormZone zone) => switch (zone) {
    FormZone.highRisk => _text('High risk', 'Hohes Risiko'),
    FormZone.optimal => _text('Optimal', 'Optimal'),
    FormZone.grey => _text('Grey zone', 'Graue Zone'),
    FormZone.fresh => _text('Fresh', 'Frisch'),
    FormZone.transition => _text('Transition', 'Übergang'),
  };
  String aboutFormZone(FormZone zone) => switch (zone) {
    FormZone.highRisk => _text(
      'Your fatigue is far above your fitness.',
      'Deine Ermüdung liegt weit über deiner Fitness.',
    ),
    FormZone.optimal => _text('Your fitness grows.', 'Deine Fitness wächst.'),
    FormZone.grey => _text(
      'You are keeping your fitness.',
      'Du hältst deine Fitness.',
    ),
    FormZone.fresh => _text(
      'You are recovered and fit.',
      'Du bist erholt und fit.',
    ),
    FormZone.transition => _text(
      'You are well recovered. Without training your fitness drops.',
      'Du bist sehr erholt. Ohne Training sinkt deine Fitness.',
    ),
  };

  /// Why an activity is not in the trend.
  String notInTrend(Recording recording) =>
      recording.hasHeartRate && !recording.hasTrack
      ? _text(
          'This activity does not count here, as it has no route with altitude.',
          'Diese Aktivität zählt hier nicht mit, weil sie keine Strecke mit Höhe hat.',
        )
      : _text(
          'This activity does not count here, as it has no heart rate.',
          'Diese Aktivität zählt hier nicht mit, weil sie keine Herzfrequenz hat.',
        );
  String get openMap => _text('Open map', 'Karte öffnen');

  String get mapData => _text('Map data', 'Kartendaten');

  /// Who made the data of the map; its licence asks for this.
  String get openStreetMapContributors =>
      _text('© OpenStreetMap contributors', '© OpenStreetMap-Mitwirkende');
  String get close => _text('Close', 'Schließen');
  String get pageNotOpened => _text(
    'The page could not be opened.',
    'Die Seite konnte nicht geöffnet werden.',
  );
  String get about => _text('About', 'Über die App');
  String get version => _text('Version', 'Version');
  String get font => _text('Font', 'Schrift');
  String get openSourceLicences =>
      _text('Open-source licences', 'Open-Source-Lizenzen');

  /// `Thu, Dec 24 · 7:12 AM`, in German without `Uhr`.
  String shortDayAndTime(DateTime time) =>
      '${shortDay(time)} · ${timeOfDay(time)}';
  String get climb => _text('Climb', 'Aufstieg');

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
        '${_text('slow', 'langsam')} ${value(low)}',
        '${value(high)} ${_text('fast', 'schnell')}',
      ),
      CourseCurve.elevation ||
      CourseCurve.heartRate => (value(low), value(high)),
    };
  }

  String get map => _text('Map', 'Karte');
  String get loadMap =>
      _text('Load the map from the internet', 'Karte aus dem Internet laden');
  String get loadMapHint => _text(
    'OpenFreeMap then sees which area you look at, not your route. Off, you only see what is stored.',
    'OpenFreeMap sieht dann, welche Gegend du ansiehst, nicht deine Strecke. Ausgeschaltet siehst du '
        'nur, was schon gespeichert ist.',
  );
  String get loadMapTitle => _text('Load the map?', 'Karte laden?');
  String get loadMapQuestion => _text(
    'RunningMate would load the maps of your activities from OpenFreeMap, also for the previews. '
        'OpenFreeMap then sees your IP address and which area you look at, often the one around your '
        'home. Your route itself stays on this iPhone. You can change this at any time under '
        'Connections > Settings.',
    'RunningMate würde die Karten zu deinen Aktivitäten von OpenFreeMap laden, auch für die '
        'Vorschaubilder. OpenFreeMap sieht dann deine IP-Adresse und welche Gegend du ansiehst, oft '
        'die um deine Wohnung. Die Strecke selbst bleibt auf diesem iPhone. Du kannst das jederzeit '
        'unter Verbindungen > Einstellungen ändern.',
  );
  String get loadMapYes => _text('Load the map', 'Karte laden');
  String get loadMapNo => _text('Only the route', 'Nur die Strecke');

  String get noActivity => _text('No activity', 'Keine Aktivität');
  String get noActivityThatDay => _text(
    'RunningMate found none in Apple Health for this day.',
    'RunningMate hat für diesen Tag keine in Apple Health gefunden.',
  );
  String maximum(double bpm) => 'Max. ${this.bpm(bpm)}';

  /// The heart rate curve for VoiceOver.
  String heartRateCurve(Duration length, double lowest, double highest) {
    final (low, high) = (number(lowest), bpm(highest));
    final range = bpm(lowest) == high
        ? high
        : _text('$low to $high', '$low bis $high');
    return _text(
      'Heart rate over ${clock(length)}: $range',
      'Herzfrequenz über ${clock(length)}: $range',
    );
  }

  String heartRateFrom(String source) => _text(
    'Heart rate measured by $source',
    'Herzfrequenz gemessen von $source',
  );

  /// The drawing of a route for VoiceOver.
  String routeShape(int points, int parts) => points == 1
      ? _text('Route with a single point', 'Strecke mit nur einem Punkt')
      : parts == 1
      ? _text('Shape of the route', 'Verlauf der Strecke')
      : _text(
          'Shape of the route, with gaps in the recording',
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
  }) => [
    DateFormat.MMMMEEEEd(_locale).format(day),
    if (isToday) today,
    if (activities != null) activityCount(activities),
    if (distanceMeters > 0) '${totalDistance(distanceMeters)} km',
    if (hasNew) newMarkSpoken,
  ].join(', ');

  String kindName(HealthKind kind) => switch (kind) {
    HealthKind.workouts => workouts,
    HealthKind.routes => _text('Routes', 'Strecken'),
    HealthKind.restingHeartRate => _text('Resting heart rate', 'Ruhepuls'),
    HealthKind.hrv => _text('HRV', 'HRV'),
    HealthKind.sleep => _text('Sleep', 'Schlaf'),
    HealthKind.weight => _text('Weight', 'Gewicht'),
    HealthKind.vo2max => 'VO2max',
    HealthKind.steps => _text('Steps', 'Schritte'),
    HealthKind.heartRate => heartRate,
  };

  String sport(String sport) {
    final (english, german) = sportNames[sport] ?? sportNames['other']!;
    return _text(english, german);
  }

  /// To tell the activities of a day apart: sport and distance, or duration without one.
  String activityName(Workout activity) => [
    sport(activity.sport),
    switch (activity.distanceMeters) {
      final distance? => kilometers(distance),
      null => clock(activity.duration),
    },
  ].join(' · ');

  String number(num value, {int decimals = 0}) =>
      NumberFormat.decimalPatternDigits(
        locale: _locale,
        decimalDigits: decimals,
      ).format(value);

  String dayAndTime(DateTime time) {
    // Not `MMMEd`, which puts a full stop after the German weekday.
    final day = '${weekday(time)}, ${DateFormat.MMMd(_locale).format(time)}';
    return '$day · ${atTime(time)}';
  }

  /// `December 2026`.
  String month(DateTime day) => DateFormat.yMMMM(_locale).format(day);

  /// `Mon`, in German `Mo`.
  String weekday(DateTime day) => DateFormat('ccc', _locale).format(day);
  String inKilometers(int meters) => number(meters / 1000, decimals: 2);
  String kilometers(int meters) => '${inKilometers(meters)} km';
  String get bpmUnit => _text('bpm', 'S/min');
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
  String get everyday => _text('Everyday', 'Alltag');
  String get training => _text('Training', 'Training');
  String get usual => _text('usual', 'üblich');
  String get measures => _text('Measurements', 'Messwerte');
  String get yourUsualRange =>
      _text('your usual range', 'dein üblicher Bereich');
  String get usualRange => _text('usual range', 'üblicher Bereich');
  String get againstLastWeek =>
      _text('Average, against the week before', 'Schnitt, gegen Vorwoche');

  /// The usual steps next to those of a day: up to [until], or of the whole day if that is null.
  /// [isToday] calls it now.
  String usualStepsLabel(DateTime? until, {required bool isToday}) =>
      until == null
      ? _text('usual for a day', 'üblich am Tag')
      : isToday
      ? _text('usual until now', 'üblich bis jetzt')
      : _text('usual until ${atTime(until)}', 'üblich bis ${atTime(until)}');

  /// The usual steps rounded to the next [to], as they are only an average.
  String rounded(double steps, {required int to}) =>
      number((steps / to).round() * to);

  /// `10.5k` steps above a bar.
  String thousands(int steps) => '${number(steps / 1000, decimals: 1)}k';

  String usualAbout(String steps) => '$usual $steps';
  String get stepsOnAverage => _text('steps on average', 'Schritte im Schnitt');
  String get inTotal => _text('in total', 'gesamt');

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
      return _text('same', 'gleich');
    }
    return '${change > 0 ? '+' : '−'}$size'
        '${kind == HealthKind.sleep ? ' min' : ''}';
  }

  String position(Position position) => switch (position) {
    Position.below => _text('lower than usual', 'niedriger als üblich'),
    Position.within => _text('as usual', 'wie üblich'),
    Position.above => _text('higher than usual', 'höher als üblich'),
  };
  String lastMeasured(DateTime day, DateTime today) =>
      _text('last ${dayTitle(day, today)}', 'zuletzt ${dayTitle(day, today)}');

  String get noValuesHere =>
      _text('No values in this time', 'Keine Werte in diesem Zeitraum');
  String averageIn(DateTime month) {
    final name = DateFormat.MMMM(_locale).format(month);
    return _text('Average in $name', 'Schnitt im $name');
  }

  String get average => _text('Average', 'Schnitt');
  String get highest => _text('Highest', 'Höchster');
  String get lowest => _text('Lowest', 'Niedrigster');
  String get changeLabel => _text('Change', 'Veränderung');
  String get toMonthBefore => _text('to the month before', 'zum Vormonat');
  String get showTrend => _text('Show trend', 'Trend anzeigen');
  String get trends => 'Trends';

  String span(TrendSpan span) => switch (span) {
    TrendSpan.month => _text('1 month', '1 Monat'),
    TrendSpan.quarter => _text('3 months', '3 Monate'),
    TrendSpan.halfYear => _text('6 months', '6 Monate'),
    TrendSpan.year => _text('1 year', '1 Jahr'),
  };

  /// `7 days to today` or `7 days to Nov 3`.
  String daysUpTo(int days, DateTime day, DateTime today) {
    final end = day == today ? this.today : dayAndMonth(day);
    return _text('$days days to $end', '$days Tage bis $end');
  }

  String dayAndMonth(DateTime day) => DateFormat.MMMd(_locale).format(day);
  String averageOver(int days) =>
      _text('$days-day average', '$days-Tage-Schnitt');
  String get singleDays => _text('single days', 'einzelne Tage');
  String get onFoot => _text('Running and walking', 'Laufen und Gehen');
  String get kilometersPerWeek => _text('km per week', 'km pro Woche');
  String get dayOfTrend => _text('Day of the trend', 'Tag im Verlauf');

  /// The steps of a day for VoiceOver: `12,669 steps, 640 everyday, 12,029 training`.
  String stepsSpoken(DaySteps steps, {required bool isSplit}) => [
    '${number(steps.total)} ${this.steps}',
    if (isSplit) ...[
      '$everyday ${number(steps.everyday)}',
      '$training ${number(steps.training)}',
    ],
  ].join(', ');

  /// The course of a day for VoiceOver; [asleep] is null without sleep.
  String courseOfDay(
    String? steps,
    double? asleep,
    List<(Workout, TimeRange)> activities,
  ) => [
    ?steps,
    if (asleep != null) '$sleep ${measureWithUnit(HealthKind.sleep, asleep)}',
    for (final (activity, (:from, :to)) in activities)
      '${sport(activity.sport)} ${atTime(from)} ${_text('to', 'bis')} '
          '${atTime(to)}',
  ].join(', ');

  /// A day with its value for VoiceOver; [value] is null without one.
  String dayWithValue(DateTime day, String? value, {bool isToday = false}) => [
    DateFormat.MMMMEEEEd(_locale).format(day),
    if (isToday) today,
    ?value,
  ].join(', ');

  /// The curve of a trend for VoiceOver.
  String trendSummary(HealthKind kind, double lowest, double highest) =>
      '${kindName(kind)} ${measure(kind, lowest)} ${_text('to', 'bis')} '
      '${measureWithUnit(kind, highest)}';

  String get goals => _text('Goals', 'Ziele');
  String get goalsFromMac =>
      _text('Taken from your Mac', 'Von deinem Mac übernommen');
  String get noGoals => _text(
    'There are no goals from your Mac.',
    'Es gibt keine Ziele von deinem Mac.',
  );

  /// If there are goals, but none for the [period] on the screen.
  String noGoalIn(GoalPeriod period) => period == GoalPeriod.week
      ? _text('No weekly goal in this week', 'Kein Wochenziel in dieser Woche')
      : _text(
          'No monthly goal in this month',
          'Kein Monatsziel in diesem Monat',
        );

  /// As the desktop app writes it, with the same digits.
  String goalValue(GoalMetric metric, double value) => switch (metric) {
    GoalMetric.distance =>
      '${number(value, decimals: value == value.roundToDouble()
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
    GoalMetric.count => number(value),
  };

  /// `150 km`, and for a number of activities `3 runs`.
  String goalTarget(Goal goal) {
    final target = goalValue(goal.metric, goal.target);
    if (goal.metric != GoalMetric.count) return target;
    final one = goal.target == 1;
    final activities = switch (goal.sport) {
      GoalSport.all =>
        one
            ? _text('activity', 'Aktivität')
            : _text('activities', 'Aktivitäten'),
      GoalSport.running => one ? _text('run', 'Lauf') : _text('runs', 'Läufe'),
      GoalSport.cycling =>
        one ? _text('ride', 'Radfahrt') : _text('rides', 'Radfahrten'),
      GoalSport.walking =>
        one ? _text('walk', 'Spaziergang') : _text('walks', 'Spaziergänge'),
    };
    return '$target $activities';
  }

  String get goalReached => _text('reached', 'erreicht');

  /// How [window] stands: that of the goal for its current period, else whether it was reached.
  /// Empty if there is nothing to say.
  String goalState(GoalProgress progress, GoalWindow window) {
    final missed = _text('missed', 'verpasst');
    if (!identical(window, progress.current)) {
      return window.reached ? goalReached : missed;
    }
    final (:goal, :now) = (goal: progress.goal, now: progress.now);
    return switch (progress.status) {
      GoalStatus.upcoming => _text(
        'starts ${_dayAndYear(goal.start, now)}',
        'beginnt am ${_dayAndYear(goal.start, now)}',
      ),
      GoalStatus.missed => missed,
      GoalStatus.ended => _text('ended', 'beendet'),
      GoalStatus.achieved => goalReached,
      GoalStatus.active when window.reached => goalReached,
      GoalStatus.active => [
        if (goal.perActivity && window.value > 0)
          _text('best so far', 'bisher bester'),
        if (window.daysLeft(now) case final left?)
          _text('${days(left)} left', 'noch ${days(left)}'),
      ].join(' · '),
    };
  }

  /// For VoiceOver: the bars of the [earlier] periods.
  String goalHistory(Goal goal, List<GoalWindow> earlier) {
    final values = [
      for (final window in earlier)
        [
          goalValue(goal.metric, window.value),
          if (window.reached) goalReached,
        ].join(' '),
    ].join(', ');
    return _text(
      'Earlier periods, the oldest first: $values',
      'Frühere Zeiträume, der älteste zuerst: $values',
    );
  }

  String get periodsReached => _text('Reached', 'Erreicht');
  String reachedOf(int reached, int periods) => _text(
    '${number(reached)} of ${number(periods)}',
    '${number(reached)} von ${number(periods)}',
  );
  String get inARow => _text('In a row', 'In Folge');

  /// `2 weeks`.
  String streak(GoalPeriod period, int count) {
    final one = count == 1;
    final unit = switch (period) {
      GoalPeriod.week =>
        one ? _text('week', 'Woche') : _text('weeks', 'Wochen'),
      GoalPeriod.month =>
        one ? _text('month', 'Monat') : _text('months', 'Monate'),
      GoalPeriod.year => one ? _text('year', 'Jahr') : _text('years', 'Jahre'),
      GoalPeriod.days || GoalPeriod.open =>
        one ? _text('period', 'Zeitraum') : _text('periods', 'Zeiträume'),
    };
    return '${number(count)} $unit';
  }

  String get status => 'Status';

  /// Of a goal that does not repeat.
  String goalStatus(GoalStatus status) => switch (status) {
    GoalStatus.upcoming => _text('Not started yet', 'Noch nicht begonnen'),
    GoalStatus.active => _text('Not reached yet', 'Noch nicht erreicht'),
    GoalStatus.achieved => _text('Reached', 'Erreicht'),
    GoalStatus.missed => _text('Missed', 'Verpasst'),
    GoalStatus.ended => _text('Ended', 'Beendet'),
  };
  String get goalPeriod => _text('Period', 'Zeitraum');

  /// When the one period of a goal is: `Dec 1 – Dec 31`, `2026` or `No end`.
  String goalDates(Goal goal, GoalWindow window, DateTime now) {
    final end = window.end;
    if (end == null) return _text('No end', 'Ohne Ende');
    if (goal.period == GoalPeriod.year) return '${window.start.year}';
    final dates = {window.start, daysAfter(end, -1)};
    return [for (final day in dates) _dayAndYear(day, now)].join(' – ');
  }

  String get allOptional =>
      _text('All details are optional', 'Alle Angaben sind freiwillig');
  String get aboutYou => _text('About you', 'Über dich');
  String get enterDetail => _text('Enter', 'Angeben');
  String get remove => _text('Remove', 'Entfernen');
  String get less => _text('Less', 'Weniger');
  String get more => _text('More', 'Mehr');
  String get closeUnchanged =>
      _text('Close without changing', 'Schließen, ohne zu ändern');
  String get notSaved => _text(
    'The change could not be saved. Try again.',
    'Die Änderung konnte nicht gespeichert werden. Versuche es noch einmal.',
  );

  String detailName(Detail detail) => switch (detail) {
    Detail.birthday => _text('Birthday', 'Geburtstag'),
    Detail.sex => _text('Sex', 'Geschlecht'),
    Detail.weight => kindName(HealthKind.weight),
    Detail.maximumHeartRate => _text('Maximum heart rate', 'Maximalpuls'),
    Detail.restingHeartRate => kindName(HealthKind.restingHeartRate),
  };

  /// Of a detail that is a number.
  String detailUnit(Detail detail) => detail == Detail.weight ? 'kg' : bpmUnit;

  String sexName(Sex? sex) => switch (sex) {
    Sex.female => _text('Female', 'Weiblich'),
    Sex.male => _text('Male', 'Männlich'),
    Sex.other || null => _text('Not specified', 'Keine Angabe'),
  };

  /// `Jun 12, 1984`, in German `12.06.1984`.
  String numericDate(DateTime day) =>
      (_german ? DateFormat('dd.MM.yyyy') : DateFormat.yMMMd(_locale)).format(
        day,
      );

  /// A birthday as [numericDate]; `72.1 kg`.
  String detailValue(Detail detail, Object value) => switch (value) {
    final DateTime day => numericDate(day),
    final Sex sex => sexName(sex),
    final double weight =>
      '${number(weight, decimals: 1)} ${detailUnit(detail)}',
    _ => '${number(value as num)} ${detailUnit(detail)}',
  };

  /// Below the name of a detail: the age, that it is from Apple Health, or what it is good for.
  String detailNote(Profile profile, Detail detail) {
    final notes = [
      if (detail == Detail.birthday)
        if (profile.age case final age?)
          age == 1
              ? _text('1 year', '1 Jahr')
              : _text('$age years', '$age Jahre'),
      if (profile.filled(detail) case final filled?)
        _fromAppleHealth(filled.day, profile.today),
    ];
    return notes.isEmpty ? _goodFor(detail) : notes.join(' · ');
  }

  /// `Apple Health, Dec 21`, with the [day] it was measured, if it was.
  String _fromAppleHealth(DateTime? day, DateTime today) => [
    'Apple Health',
    if (day != null)
      day.year == today.year
          ? dayAndMonth(day)
          : DateFormat.yMMMd(_locale).format(day),
  ].join(', ');

  String _goodFor(Detail detail) => switch (detail) {
    Detail.birthday => _text('For zones and VO2max', 'Für Zonen und VO2max'),
    Detail.sex => _text(
      'For comparing your VO2max',
      'Für den Vergleich der VO2max',
    ),
    Detail.weight => _text(
      'For calories and power',
      'Für Kalorien und Leistung',
    ),
    Detail.maximumHeartRate || Detail.restingHeartRate => _text(
      'For zones and training effect',
      'Für Zonen und Trainingseffekt',
    ),
  };

  String whyDetail(Detail detail) => switch (detail) {
    Detail.birthday => _text(
      'For suggesting your zones and comparing your VO2max.',
      'Für Vorschläge zu deinen Zonen und den Vergleich deiner VO2max.',
    ),
    Detail.sex => _text(
      'Only for comparing your VO2max. There are values to compare with only for women and men.',
      'Nur für den Vergleich deiner VO2max. Vergleichswerte gibt es nur für Frauen und Männer.',
    ),
    Detail.weight => _text(
      'For calories and power of new activities.',
      'Für Kalorien und Leistung neuer Aktivitäten.',
    ),
    Detail.maximumHeartRate => _text(
      'For your zones and the training effect.',
      'Für deine Zonen und den Trainingseffekt.',
    ),
    Detail.restingHeartRate => _text(
      'For the training effect and Karvonen zones.',
      'Für den Trainingseffekt und Zonen nach Karvonen.',
    ),
  };

  /// Which numbers can be entered, and why if the other heart rate narrows them.
  String detailLimits(Profile profile, Detail detail) {
    final (:lowest, :highest) = profile.limits(detail);
    final alone = Profile(today: profile.today).limits(detail);
    return [
      _text(
        'Between $lowest and $highest ${detailUnit(detail)}',
        'Zwischen $lowest und $highest ${detailUnit(detail)}',
      ),
      if (lowest != alone.lowest)
        _text('above your resting heart rate', 'über deinem Ruhepuls'),
      if (highest != alone.highest)
        _text('below your maximum heart rate', 'unter deinem Maximalpuls'),
    ].join(', ');
  }

  String takeFromHealth(String value) => _text(
    'Use $value from Apple Health',
    '$value aus Apple Health übernehmen',
  );

  String get matching => _text('Matching', 'Abgleich');
  String get fillFromHealth =>
      _text('Fill in from Apple Health', 'Aus Apple Health ergänzen');
  String get fillFromHealthHint => _text(
    'Only fills what you do not enter yourself',
    'Füllt nur, was du nicht selbst angibst',
  );
  String get matchWithMac =>
      _text('Match with your Mac', 'Mit deinem Mac abgleichen');
  String get notMatched => _text(
    'Off. Details stay on this iPhone.',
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
      return differing == 1
          ? _text('1 detail differs', '1 Angabe unterscheidet sich')
          : _text(
              '$differing details differ',
              '$differing Angaben unterscheiden sich',
            );
    }
    if (matching.at case final at?) {
      return _text('Last matched ${_ago(at, now)}', 'Zuletzt ${_ago(at, now)}');
    }
    return details == DetailsMatch.failed
        ? _text(
            'Not matched yet. Is RunningMate up to date on the Mac?',
            'Noch nicht abgeglichen. Ist RunningMate am Mac aktuell?',
          )
        : _text('Not matched yet', 'Noch nicht abgeglichen');
  }

  String get appliesToBoth => _text(
    'If you change something on one device, it applies to both.',
    'Änderst du etwas auf einem Gerät, gilt es auf beiden.',
  );
  String get untilChosen => _text(
    'Until you choose, each device keeps its details.',
    'Bis du wählst, behält jedes Gerät seine Angaben.',
  );
  String get chooseDetails =>
      _text('Choose what applies', 'Auswählen, was gilt');

  String get whatApplies => _text('What should apply?', 'Was soll gelten?');

  /// `Three details differ between iPhone and Mac.`
  String howManyDiffer(int count) {
    final number = _text(
      const ['One', 'Two', 'Three', 'Four', 'Five', 'Six'][count - 1],
      const ['Eine', 'Zwei', 'Drei', 'Vier', 'Fünf', 'Sechs'][count - 1],
    );
    return count == 1
        ? _text(
            '$number detail differs between iPhone and Mac.',
            '$number Angabe unterscheidet sich zwischen iPhone und Mac.',
          )
        : _text(
            '$number details differ between iPhone and Mac.',
            '$number Angaben unterscheiden sich zwischen iPhone und Mac.',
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
          _ => _text('Entered', 'Eingegeben'),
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
            ? _text('Percent', 'Prozent')
            : zoneMethod(method),
        '${zoneMethod(ZoneMethod.custom)}: $bounds',
      ),
      ZoneMethod.percentMax => (
        _text('Percent', 'Prozent'),
        _text('Of maximum heart rate', 'Vom Maximalpuls'),
      ),
      ZoneMethod.karvonen => (
        zoneMethod(zones.method),
        _text('With resting heart rate', 'Mit Ruhepuls'),
      ),
    };
  }

  /// `Birthday and sex are only on the Mac. They will be taken over.`
  String onlyOn(Side side, List<Matched> matched) {
    final names = [
      for (final (index, one) in matched.indexed)
        index == 0 || _german
            ? matchedName(one)
            : matchedName(one).toLowerCase(),
    ];
    final isOne = names.length == 1;
    final list = isOne
        ? names.single
        : '${names.take(names.length - 1).join(', ')} '
              '${_text('and', 'und')} ${names.last}';
    final english = isOne
        ? 'Only on the ${side == Side.mac ? 'Mac' : 'iPhone'}: ${list.toLowerCase()}. '
              'It will be taken over.'
        : '$list are only on the ${side == Side.mac ? 'Mac' : 'iPhone'}. They will be taken over.';
    // On the iPhone it can also be from Apple Health.
    final where = side == Side.mac
        ? 'hast du nur auf dem Mac angegeben'
        : 'gibt es nur auf dem iPhone';
    return _text(
      english,
      '$list $where. ${isOne ? 'Diese Angabe wird' : 'Sie werden'} übernommen.',
    );
  }

  String get heartRatesDoNotFit => _text(
    'The maximum heart rate has to be above the resting one. Choose another one.',
    'Der Maximalpuls muss über dem Ruhepuls liegen. Wähle anders.',
  );
  String get applyToBoth =>
      _text('Apply on both devices', 'Auf beiden Geräten übernehmen');
  String get changedMeanwhile => _text(
    'Something changed meanwhile. Please check again.',
    'Inzwischen hat sich etwas geändert. Sieh noch einmal nach.',
  );
  String get notMatchedNow => _text(
    'Your details could not be matched. Try again.',
    'Deine Angaben konnten nicht abgeglichen werden. Versuche es noch einmal.',
  );

  String get noMac => _text('No Mac paired', 'Kein Mac gekoppelt');
  String get detailsStayHere => _text(
    'Your details stay on this iPhone.',
    'Deine Angaben bleiben auf diesem iPhone.',
  );

  String get delete => _text('Delete', 'Löschen');
  String get deleteDetails =>
      _text('Delete all details', 'Alle Angaben löschen');
  String get deleteDetailsTitle =>
      _text('Delete all details?', 'Alle Angaben löschen?');
  String deleteDetailsHint(Matching matching, {required bool isPaired}) => [
    _text(
      'This deletes your details and your own zone limits on this iPhone, and turns off filling in '
          'from Apple Health. Your activities and Apple Health stay as they are.',
      'Das löscht deine Angaben und deine eigenen Zonengrenzen auf diesem iPhone und schaltet das '
          'Ergänzen aus Apple Health aus. Deine Aktivitäten und Apple Health bleiben, wie sie sind.',
    ),
    if (isPaired)
      switch (matching) {
        Matching(isOn: false) => _text(
          'Nothing changes on the Mac.',
          'Am Mac ändert sich nichts.',
        ),
        Matching(agreed: null) => _text(
          'Details on the Mac stay there and come to this iPhone with the next sync.',
          'Angaben am Mac bleiben dort und kommen mit dem nächsten Abgleich auf dieses iPhone.',
        ),
        _ => _text(
          'With the next sync they are deleted on the Mac, too.',
          'Mit dem nächsten Abgleich verschwinden sie auch am Mac.',
        ),
      },
  ].join(' ');

  String get heartRateZones => _text('Heart rate zones', 'Herzfrequenzzonen');
  String get zonesNotSet => _text('Not set yet', 'Noch nicht festgelegt');
  String get method => _text('Method', 'Methode');
  String zoneMethod(ZoneMethod method) => switch (method) {
    ZoneMethod.percentMax => _text(
      'Percent of maximum heart rate',
      'Prozent vom Maximalpuls',
    ),
    ZoneMethod.karvonen => 'Karvonen',
    ZoneMethod.custom => _text('Own limits', 'Eigene Grenzen'),
  };
  String aboutMethod(ZoneMethod method) => switch (method) {
    ZoneMethod.percentMax => _text(
      '60, 70, 80, 90 and 100 %',
      '60, 70, 80, 90 und 100 %',
    ),
    ZoneMethod.karvonen => _text(
      'Takes your resting heart rate into account',
      'Rechnet deinen Ruhepuls mit ein',
    ),
    ZoneMethod.custom => _text(
      'For example from a performance test',
      'Zum Beispiel aus einem Leistungstest',
    ),
  };
  String zone(int number) => 'Zone $number';

  /// `92–111`; `up to 40` for a first zone that ends below its start.
  String zoneRange(int from, int to) =>
      from > to ? _text('up to $to', 'bis $to') : '$from–$to';
  String moveBound(int zone, {required bool up}) =>
      '${this.zone(zone)}: '
      '${up ? _text('raise the upper limit', 'Obergrenze erhöhen') : _text('lower the upper limit', 'Obergrenze senken')}';

  /// Where the zones come from, or how to do without what is missing.
  String zonesNote(Profile profile) {
    if (profile.method == ZoneMethod.custom) {
      return _text(
        'Your limits stay stored, also when you change the method.',
        'Deine Grenzen bleiben gespeichert, auch wenn du die Methode wechselst.',
      );
    }
    if (profile.zones == null) {
      return _text(
        'You can set your own limits without any details.',
        'Eigene Grenzen kannst du ohne weitere Angaben festlegen.',
      );
    }
    final from = [
      '${_text('maximum heart rate', 'Maximalpuls')} ${profile.maximumHeartRate}',
      if (profile.method == ZoneMethod.karvonen)
        '${_text('resting heart rate', 'Ruhepuls')} ${profile.restingHeartRate}',
    ].join(_text(' and ', ' und '));
    return _text(
      'Calculated from $from. If you change these details, the zones change with them.',
      'Berechnet aus $from. Änderst du die Angaben, ändern sich die Zonen mit.',
    );
  }

  String missingTitle(List<Detail> missing) => switch (missing) {
    [final one] => _text(
      '${detailName(one)} missing',
      '${detailName(one)} fehlt',
    ),
    _ => _text(
      'Maximum and resting heart rate missing',
      'Maximal- und Ruhepuls fehlen',
    ),
  };
  String missingHint(List<Detail> missing) => _text(
    'Without ${missing.length == 1 ? 'it' : 'them'} this method cannot calculate zones. '
        'Everything else works.',
    'Ohne ${missing.length == 1 ? 'diese Angabe' : 'diese Angaben'} kann diese Methode keine Zonen '
        'berechnen. Alles andere funktioniert.',
  );
  String get enterInSettings =>
      _text('Enter in the settings', 'In den Einstellungen angeben');
}

class _TextsDelegate extends LocalizationsDelegate<Texts> {
  const _TextsDelegate();

  @override
  bool isSupported(Locale locale) => Texts.supportedLocales.any(
    (known) => known.languageCode == locale.languageCode,
  );

  @override
  Future<Texts> load(Locale locale) => SynchronousFuture(Texts(locale));

  @override
  bool shouldReload(_TextsDelegate old) => false;
}
