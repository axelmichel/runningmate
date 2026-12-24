import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'health/course.dart';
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

  String get analysis => _text('Analysis', 'Auswertung');
  String get course => _text('Curves', 'Verlauf');
  String get speed => _text('Speed', 'Geschwindigkeit');
  String get gap => 'GAP';
  String get paceAndGap => _text('Pace and GAP', 'Tempo und GAP');
  String get fasterAtTop => _text('faster at the top', 'oben schneller');
  String get placeOnCourse =>
      _text('Position on the curves', 'Stelle im Verlauf');

  /// What the analysis of an activity shows: `Elevation, heart rate, pace and GAP`.
  String analysisParts(Course course) {
    final names = [for (final curve in course.curves.keys) curveName(curve)];
    final last = names.removeLast();
    final all = [
      if (names.isNotEmpty) names.join(', '),
      last,
    ].join(_text(' and ', ' und '));
    if (_german) return all;
    // Only the first name keeps its capital, and GAP.
    return all.replaceAllMapped(
      RegExp('(?<=[, ])[A-Z](?=[a-z])'),
      (letter) => letter[0]!.toLowerCase(),
    );
  }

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

  /// Also true if there is one, but only before or after the route.
  String get noHeartRateFound => _text(
    'RunningMate found none in Apple Health along this route.',
    'RunningMate hat auf dieser Strecke keine in Apple Health gefunden.',
  );
  String get openMap => _text('Open map', 'Karte öffnen');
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

  String day(DateTime day) => DateFormat.yMMMEd(_locale).format(day);
  String dateTime(DateTime time) =>
      DateFormat.yMMMEd(_locale).add_jm().format(time);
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
