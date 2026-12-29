/// What the companion app knows from Apple Health and the paired Mac. Free of plugin types, so that
/// it can be shown and sent to the desktop app.
library;

/// The source of an activity and its ID there, as the desktop app names it too.
class Origin {
  const Origin(this.source, this.id);

  /// From [Workout.id].
  factory Origin.of(String key) => switch (key.indexOf('/')) {
    < 0 => Origin(health, key),
    final slash => Origin(key.substring(0, slash), key.substring(slash + 1)),
  };

  /// Apple Health, and a file, whose ID is its name.
  static const health = 'healthkit';
  static const file = 'file';

  final String source;
  final String id;

  /// The ID alone for Apple Health, whose IDs have no slash.
  String get key => source == health ? id : '$source/$id';
}

/// What is known of an activity on the paired Mac.
enum MacState {
  /// It is there: sent, received, or the same recording from another source.
  there,

  /// It has no route and waits on the Mac for one to be drawn.
  needsRoute,

  /// It has no route and is of a sport that has none, so it was not sent.
  noRoute,

  /// The Mac has another activity of that day with the same distance and did not take this one.
  similar,

  /// The Mac could not read it.
  refused,
}

/// [at] is when it was sent or received; null if the Mac had it already, or has not got it.
typedef MacCopy = ({MacState state, DateTime? at});

/// What is known of an activity at a provider, or of its copy in Apple Health.
enum HowThere {
  /// It came from there.
  imported,

  /// It was there already.
  there,
  uploaded,

  /// The provider could not use it. It is not there.
  refused,
}

/// An activity at another [place], named as in [Origin.source]. [at] is when it was transferred;
/// null if it was not. [app] is the bundle identifier of what wrote it to Apple Health; empty for a
/// provider.
typedef Copy = ({String place, HowThere how, DateTime? at, String app});

/// What the user can say about an activity. The comment, as the desktop app names it, is called
/// description on the screens. The effect score, from 1 to 12, takes the place of the calculated
/// one; it is kept as text like the others.
enum CaptionPart { title, comment, effectScore }

class Workout {
  const Workout({
    required this.id,
    required this.sport,
    required this.start,
    required this.end,
    required this.duration,
    required this.sourceId,
    required this.sourceName,
    this.distanceMeters,
    this.energyKcal,
    this.route = const [],
    this.heartRate = const [],
    this.heartRateSource,
    this.inHealth = true,
    this.mac,
    this.copies = const [],
    this.caption = const {},
  });

  /// The [Origin.key]: the identifier Apple Health gives the workout, or one with its source.
  final String id;

  Origin get origin => Origin.of(id);

  /// Whether Apple Health on this iPhone has it.
  final bool inHealth;

  /// Null as long as it was not exchanged with the paired Mac.
  final MacCopy? mac;

  /// Where else it is known to be; only in lists of activities.
  final List<Copy> copies;

  /// What the user said about it, without what is empty; only in lists of activities, and with the
  /// details of one of them.
  final Map<CaptionPart, String> caption;

  /// The effect score the user gave it; null if the calculated one counts.
  int? get correctedScore => switch (caption[CaptionPart.effectScore]) {
    final score? => int.parse(score),
    null => null,
  };

  /// Lower-case name of the workout type, e.g. `running`.
  final String sport;
  final DateTime start;
  final DateTime end;

  /// Without pauses, so it can be shorter than the time between [start] and [end].
  final Duration duration;

  /// Bundle identifier and name of the app or device that wrote the workout to Apple Health; empty
  /// if it is not from there.
  final String sourceId;
  final String sourceName;
  final int? distanceMeters;
  final int? energyKcal;

  /// Oldest first; empty without a route, and until it is read to show the workout.
  final List<RoutePoint> route;

  /// Oldest first; empty without heart rate, and until it is read like [route].
  final List<HeartRatePoint> heartRate;

  /// Who measured [heartRate], if it was not the workout's own source.
  final String? heartRateSource;

  bool get hasRoute => route.isNotEmpty;
  bool get hasHeartRate => heartRate.isNotEmpty;

  Workout withDetails(
    List<RoutePoint> route,
    List<HeartRatePoint> heartRate, {
    String? heartRateSource,
  }) => Workout(
    id: id,
    sport: sport,
    start: start,
    end: end,
    duration: duration,
    sourceId: sourceId,
    sourceName: sourceName,
    distanceMeters: distanceMeters,
    energyKcal: energyKcal,
    route: route,
    heartRate: heartRate,
    heartRateSource: heartRateSource,
    inHealth: inHealth,
    mac: mac,
    copies: copies,
    caption: caption,
  );
}

class RoutePoint {
  const RoutePoint({
    required this.time,
    required this.latitude,
    required this.longitude,
    this.altitude,
  });

  final DateTime time;
  final double latitude;
  final double longitude;
  final double? altitude;
}

class HeartRatePoint {
  const HeartRatePoint(this.time, this.bpm);

  final DateTime time;
  final double bpm;
}

/// The values of one calendar day; null where Apple Health has none.
class DailyValues {
  const DailyValues({
    required this.day,
    this.restingHeartRate,
    this.hrvMs,
    this.sleep,
    this.weightKg,
    this.vo2max,
    this.steps,
  });

  /// Local midnight.
  final DateTime day;
  final double? restingHeartRate;

  /// Mean heart rate variability (SDNN) in milliseconds.
  final double? hrvMs;

  /// Time asleep in the night before this day and in naps on it, as recorded by one source.
  final Duration? sleep;
  final double? weightKg;
  final double? vo2max;
  final int? steps;

  bool get isEmpty =>
      restingHeartRate == null &&
      hrvMs == null &&
      sleep == null &&
      weightKg == null &&
      vo2max == null &&
      steps == null;
}

/// From one moment up to another.
typedef TimeRange = ({DateTime from, DateTime to});

/// All that is known of a day.
typedef WholeDay = ({
  DailyValues values,

  /// The steps of each hour that has any, by when it began.
  Map<DateTime, int> hours,

  /// Like [hours], those of them during activities; null if they cannot be told.
  Map<DateTime, int>? training,

  /// When one was asleep for [DailyValues.sleep], oldest first. That begins on the evening before.
  List<TimeRange> asleep,
});

/// As Apple Health and the desktop app name it. [other] only comes from Apple Health.
enum Sex { female, male, other }

/// What Apple Health knows of the user; null where it has nothing or may not be read.
typedef Characteristics = ({DateTime? birthday, Sex? sex});

/// The kinds of entries the app reads.
enum HealthKind {
  workouts,
  routes,
  restingHeartRate,
  hrv,
  sleep,
  weight,
  vo2max,
  steps,
  heartRate,
}
