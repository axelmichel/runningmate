import 'dart:math';

import 'health_source.dart';
import 'model.dart';
import 'period.dart';
import 'routes.dart';

/// How many days of daily values the app shows.
const recentDays = 14;

/// Sleep that begins from this hour on counts for the next day.
const _eveningHour = 18;

/// How long before a workout its route, or a workout that competes for one, is looked for: the
/// recording of a route can begin well before the workout.
const _routeLead = Duration(days: 1);

/// Up to this many heart rate values can be a mere summary: minimum, average and maximum.
const _summaryValues = 3;

/// A heart rate value covers the stretch of this length it falls into.
const _heartRateStretch = Duration(minutes: 2);

/// Reads the activities of [period], without route and heart rate, and the daily values up to
/// [now].
Future<HealthSnapshot> readSnapshot(
  HealthSource source,
  DateTime now,
  Period period,
) async => HealthSnapshot(
  activities: await readPeriod(source, period),
  days: await _readDays(source, now),
  readAt: now,
);

/// Reads the route of [workout] alone, for its preview.
Future<List<RoutePoint>> readRoute(
  HealthSource source,
  Workout workout,
) async => [
  for (final route in await _readRoutes(source, workout)) ...route.points,
];

/// Reads route and heart rate of [workout], for where they are shown.
Future<Workout> readDetails(HealthSource source, Workout workout) async {
  final routes = await _readRoutes(source, workout);
  final samples = await source.samples(
    HealthKind.heartRate,
    workout.start,
    workout.end,
  );
  return _withDetails(workout, routes, samples);
}

Future<List<HealthRoute>> _readRoutes(
  HealthSource source,
  Workout workout,
) async {
  final from = workout.start.subtract(_routeLead);
  final routes = await source.routes(from, workout.end);
  // A route belongs to the workout it overlaps most, which can be the one before or after.
  var last = workout.end;
  for (final route in routes) {
    if (route.end.isAfter(last)) last = route.end;
  }
  final near = await source.workouts(from, last);
  final matches = matchRoutes([
    for (final other in near)
      HealthEntry(
        start: other.start,
        end: other.end,
        sourceId: other.sourceId,
        sourceName: other.sourceName,
      ),
  ], routes);
  return matches[near.indexWhere((other) => other.id == workout.id)] ??
      const [];
}

Workout _withDetails(
  Workout workout,
  List<HealthRoute> routes,
  List<HealthSample> samples,
) {
  final heartRate = _heartRateOf(workout, samples);
  final measuredByOther =
      heartRate.isNotEmpty && heartRate.first.sourceId != workout.sourceId;
  return Workout(
    id: workout.id,
    sport: workout.sport,
    start: workout.start,
    end: workout.end,
    duration: workout.duration,
    sourceId: workout.sourceId,
    sourceName: workout.sourceName,
    distanceMeters: workout.distanceMeters,
    energyKcal: workout.energyKcal,
    route: [for (final route in routes) ...route.points],
    heartRate: [
      for (final sample in heartRate)
        HeartRatePoint(sample.start, sample.value),
    ],
    heartRateSource: measuredByOther ? heartRate.first.sourceName : null,
  );
}

/// The heart rate of one source, oldest first; never a mix of two devices. Of the sources that
/// cover enough of the workout it is the workout's own, or the one with most values if that wrote
/// none (as with apps that use the watch's sensor) or just a summary.
List<HealthSample> _heartRateOf(Workout workout, List<HealthSample> samples) {
  int covered(List<HealthSample> ofSource) => {
    for (final sample in ofSource)
      sample.start.difference(workout.start).inMicroseconds ~/
          _heartRateStretch.inMicroseconds,
  }.length;
  int own(List<HealthSample> ofSource) =>
      ofSource.first.sourceId == workout.sourceId ? 1 : 0;
  int ownCurve(List<HealthSample> ofSource) =>
      ofSource.length > _summaryValues ? own(ofSource) : 0;

  final sources = _coveringEnough(_bySource(samples).values, covered);
  if (sources.isEmpty) return const [];
  final chosen = sources.reduce((a, b) {
    final order = [
      ownCurve(a).compareTo(ownCurve(b)),
      a.length.compareTo(b.length),
      own(a).compareTo(own(b)),
      covered(a).compareTo(covered(b)),
      // Just to choose the same one on every read.
      b.first.sourceId.compareTo(a.first.sourceId),
    ].firstWhere((order) => order != 0);
    return order > 0 ? a : b;
  });
  return chosen..sort((a, b) => a.start.compareTo(b.start));
}

/// The sources that cover at least three quarters of what the best one does. The others missed a
/// good part, for example with an empty battery, however detailed the rest is.
List<T> _coveringEnough<T>(Iterable<T> sources, int Function(T) covered) {
  final most = sources.map(covered).fold(0, max);
  return [
    for (final source in sources)
      if (covered(source) * 4 >= most * 3) source,
  ];
}

Map<String, List<E>> _bySource<E extends HealthEntry>(List<E> entries) {
  final sources = <String, List<E>>{};
  for (final entry in entries) {
    sources.putIfAbsent(entry.sourceId, () => []).add(entry);
  }
  return sources;
}

Future<List<DailyValues>> _readDays(HealthSource source, DateTime now) async {
  // By calendar date, not by adding 24 hours: days with a clock change are shorter or longer.
  DateTime dayBefore(int days) => DateTime(now.year, now.month, now.day - days);
  final first = dayBefore(recentDays - 1);
  Future<Map<DateTime, List<HealthSample>>> perDay(HealthKind kind) async =>
      _byDay(await source.samples(kind, first, now));

  final restingHeartRate = await perDay(HealthKind.restingHeartRate);
  final hrv = await perDay(HealthKind.hrv);
  final weight = await perDay(HealthKind.weight);
  final vo2max = await perDay(HealthKind.vo2max);
  // From noon, to include the night before the first day.
  final sleep = _sleepByDay(
    await source.asleep(
      DateTime(first.year, first.month, first.day - 1, 12),
      now,
    ),
  );

  return [
    for (var i = 0; i < recentDays; i++)
      DailyValues(
        day: dayBefore(i),
        restingHeartRate: _latest(restingHeartRate[dayBefore(i)]),
        hrvMs: _mean(hrv[dayBefore(i)]),
        sleep: sleep[dayBefore(i)],
        weightKg: _latest(weight[dayBefore(i)]),
        vo2max: _latest(vo2max[dayBefore(i)]),
        // Apple Health answers 0 for a day without entries.
        steps: switch (await source.steps(
          dayBefore(i),
          i == 0 ? now : dayBefore(i - 1),
        )) {
          0 => null,
          final steps => steps,
        },
      ),
  ];
}

Map<DateTime, List<HealthSample>> _byDay(List<HealthSample> samples) {
  final days = <DateTime, List<HealthSample>>{};
  for (final sample in samples) {
    days.putIfAbsent(dayOf(sample.start), () => []).add(sample);
  }
  return days;
}

double? _latest(List<HealthSample>? samples) =>
    samples?.reduce((a, b) => b.start.isAfter(a.start) ? b : a).value;

double? _mean(List<HealthSample>? samples) => samples == null
    ? null
    : samples.fold(0.0, (sum, sample) => sum + sample.value) / samples.length;

/// Time asleep per day, each day from the source that recorded it in most detail among those that
/// cover enough of it: a coarser one counts lying awake as sleep.
Map<DateTime, Duration> _sleepByDay(List<HealthEntry> periods) {
  final days = <DateTime, List<_Sleep>>{};
  for (final ofSource in _bySource(periods).values) {
    for (final MapEntry(key: day, value: sleep) in _sleepOfSource(
      ofSource,
    ).entries) {
      days.putIfAbsent(day, () => []).add(sleep);
    }
  }
  return {
    for (final MapEntry(key: day, value: sources) in days.entries)
      day: _mostDetailed(sources).time,
  };
}

/// With the same detail, the longest sleep.
_Sleep _mostDetailed(List<_Sleep> sources) =>
    _coveringEnough(sources, (sleep) => sleep.time.inMicroseconds).reduce(
      (a, b) =>
          b.periods > a.periods || b.periods == a.periods && b.time > a.time
          ? b
          : a,
    );

class _Sleep {
  Duration time = Duration.zero;

  /// How many entries it is made of.
  int periods = 0;
}

/// Time asleep per day; periods that overlap count once.
Map<DateTime, _Sleep> _sleepOfSource(List<HealthEntry> periods) {
  final days = <DateTime, _Sleep>{};
  void add(DateTime start, DateTime end, int periods) {
    // Asleep since the evening counts for the next day, a nap that ends in the evening does not.
    final day = start.hour >= _eveningHour
        ? DateTime(start.year, start.month, start.day + 1)
        : dayOf(end);
    days.putIfAbsent(day, _Sleep.new)
      ..time += end.difference(start)
      ..periods += periods;
  }

  final sorted = [...periods]..sort((a, b) => a.start.compareTo(b.start));
  var start = sorted.first.start;
  var end = sorted.first.end;
  var merged = 0;
  for (final period in sorted) {
    if (period.start.isAfter(end)) {
      add(start, end, merged);
      start = period.start;
      end = period.end;
      merged = 0;
    } else if (period.end.isAfter(end)) {
      end = period.end;
    }
    merged++;
  }
  add(start, end, merged);
  return days;
}
