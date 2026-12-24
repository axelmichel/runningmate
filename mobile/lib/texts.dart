import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'health/health_reader.dart';
import 'health/model.dart';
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
  String get inventoryTitle =>
      _text('What is in Apple Health', 'Was in Apple Health steht');

  String get noWorkouts =>
      _text('No activities found', 'Keine Aktivitäten gefunden');
  String get noDailyValues => _text(
    'No daily values in the last $recentDays days',
    'Keine Tageswerte in den letzten $recentDays Tagen',
  );
  String get noEntries => _text('No entries found', 'Keine Einträge gefunden');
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
  String get showAll => _text('Show all', 'Alle zeigen');
  String get today => _text('today', 'heute');
  String get hoursUnit => _text('h', 'Std.');

  String activityCount(int count) => switch (count) {
    0 => _text('no activities', 'keine Aktivitäten'),
    1 => _text('1 activity', '1 Aktivität'),
    _ => _text('${number(count)} activities', '${number(count)} Aktivitäten'),
  };
  String activeDays(int count) => count == 1
      ? _text('active day', 'aktiver Tag')
      : _text('active days', 'aktive Tage');

  /// How long ago Apple Health was read, seen at [now].
  String readAgo(DateTime readAt, DateTime now) {
    final ago = now.difference(readAt);
    if (ago.inMinutes < 1) {
      return _text('Updated just now', 'Gerade abgeglichen');
    }
    if (ago.inHours < 1) {
      return _text(
        'Updated ${ago.inMinutes} min ago',
        'Abgeglichen vor ${ago.inMinutes} Min.',
      );
    }
    if (ago.inDays < 1) {
      return _text(
        'Updated ${ago.inHours} h ago',
        'Abgeglichen vor ${ago.inHours} Std.',
      );
    }
    final date = DateFormat.MMMd(_locale).format(readAt);
    return _text('Updated on $date', 'Abgeglichen am $date');
  }

  /// `December 2026`.
  String month(DateTime month) => DateFormat.yMMMM(_locale).format(month);

  /// `Mon`, in German `Mo`.
  String weekday(DateTime day) =>
      DateFormat.E(_locale).format(day).replaceAll('.', '');

  /// `Thu, Dec 24`, in German `Do, 24. Dez.`.
  String shortDay(DateTime day) =>
      DateFormat.MMMEd(_locale).format(day).replaceFirst('.,', ',');

  /// The day as VoiceOver reads it: `Thursday, December 24`.
  String spokenDay(DateTime day) => DateFormat.MMMMEEEEd(_locale).format(day);

  String timeOfDay(DateTime time) => DateFormat.jm(_locale).format(time);

  /// A total time in hours and minutes: `13:11`.
  String totalTime(Duration duration) =>
      '${duration.inHours}:${duration.inMinutes.remainder(60).toString().padLeft(2, '0')}';

  String get dayPeriod => _text('Day', 'Tag');
  String get weekPeriod => _text('Week', 'Woche');
  String get monthPeriod => _text('Month', 'Monat');

  String get pace => _text('Pace', 'Tempo');
  String get pulse => _text('Heart rate', 'Puls');
  String get elevation => _text('Elevation', 'Höhe');

  String get route => _text('Route', 'Strecke');
  String get noRoute => _text('No route', 'Keine Strecke');
  String get heartRate => _text('Heart rate', 'Herzfrequenz');
  String get noHeartRate => _text('No heart rate', 'Keine Herzfrequenz');

  String get start => _text('Start', 'Beginn');
  String get end => _text('End', 'Ende');
  String get distance => _text('Distance', 'Distanz');
  String get duration => _text('Duration', 'Dauer');
  String get energy => _text('Energy', 'Energie');
  String get source => _text('Source', 'Quelle');
  String get averageHeartRate =>
      _text('Average heart rate', 'Durchschnittliche Herzfrequenz');
  String get maximumHeartRate =>
      _text('Maximum heart rate', 'Maximale Herzfrequenz');
  String heartRateFrom(String source) => _text(
    'Heart rate measured by $source',
    'Herzfrequenz gemessen von $source',
  );
  String routePoints(int count) =>
      _text('${number(count)} points', '${number(count)} Punkte');

  String counting(HealthKind kind) =>
      _text('Counting: ${kindName(kind)}', 'Zähle: ${kindName(kind)}');
  String countingStopped(HealthKind kind) => _text(
    'Incomplete: counting stopped at ${kindName(kind)}.',
    'Unvollständig: Das Zählen brach ab bei ${kindName(kind)}.',
  );
  String withRoute(int count) =>
      _text('with route: ${number(count)}', 'mit Strecke: ${number(count)}');
  String withoutRoute(int count) => _text(
    'without route: ${number(count)}',
    'ohne Strecke: ${number(count)}',
  );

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

  String number(num value, {int decimals = 0}) =>
      NumberFormat.decimalPatternDigits(
        locale: _locale,
        decimalDigits: decimals,
      ).format(value);

  String day(DateTime day) => DateFormat.yMMMEd(_locale).format(day);
  String dateTime(DateTime time) =>
      DateFormat.yMMMEd(_locale).add_jm().format(time);
  String kilometers(int meters) => '${number(meters / 1000, decimals: 2)} km';
  String kilocalories(int kcal) => '${number(kcal)} kcal';
  String bpm(double value) =>
      _text('${number(value)} bpm', '${number(value)} S/min');
  String milliseconds(double value) => '${number(value)} ms';
  String kilograms(double value) => '${number(value, decimals: 1)} kg';

  /// As a stopwatch shows it: `1:02:03` or `42:07`.
  String clock(Duration duration) {
    String two(int value) => value.toString().padLeft(2, '0');
    final minutes = duration.inMinutes.remainder(60);
    final seconds = two(duration.inSeconds.remainder(60));
    return duration.inHours > 0
        ? '${duration.inHours}:${two(minutes)}:$seconds'
        : '$minutes:$seconds';
  }

  /// To the minute: `7 h 05 min`.
  String hoursAndMinutes(Duration duration) =>
      '${duration.inHours} h ${duration.inMinutes.remainder(60).toString().padLeft(2, '0')} min';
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
