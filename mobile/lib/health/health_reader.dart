import 'dart:math';

import 'health_source.dart';
import 'health_store.dart';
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

/// How many days before the last read activities are read again: the watch and other apps can
/// write them late.
const lateArrivalDays = 30;

/// Everything before September 2014, when Apple Health appeared, is read at once on the first
/// read, and the months since then one by one.
final _firstMonth = DateTime(2014, 9);

/// Apple Health has nothing that starts before this.
final _beginning = DateTime.utc(1970);

/// Whether every activity in Apple Health was read once.
bool allRead(ReadSoFar soFar) =>
    soFar.activitiesFrom?.isAfter(_beginning) == false;

DateTime _daysBefore(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day - days);

DateTime _earlier(DateTime a, DateTime b) => b.isBefore(a) ? b : a;

/// The first of the days whose values are shown on [today].
DateTime firstRecentDay(DateTime today) => _daysBefore(today, recentDays - 1);

/// Reads and stores what is new since the last read: the activities from [lateArrivalDays] before
/// it. Returns from when on they were read; null if there is no use in reading earlier ones,
/// because Apple Health knows nothing of those that are stored: it may not be read.
Future<DateTime?> refreshActivities(
  HealthSource source,
  HealthStore store,
  DateTime now,
) async {
  final last = (await store.readSoFar()).activitiesReadAt ?? now;
  final from = _daysBefore(_earlier(last, now), lateArrivalDays);
  // An activity can be a little later than the clock says.
  final to = now.add(const Duration(days: 1));
  final found = await source.workouts(from, to);
  // The very first ones. Access can have been missing until now, so the earlier ones count as
  // unread. This happens once: from then on something is stored.
  if (found.isNotEmpty && (await store.activities()).isEmpty) {
    await store.startAnew();
  }
  await store.mergeActivities(from, to, found, readAt: now);
  final missing =
      found.isEmpty && (await store.activities(from, to)).isNotEmpty;
  return missing ? null : from;
}

/// Continues the first read, from the newest activities to the oldest: reads and stores the month
/// before what is stored. Returns from when to when it was read, null if there is nothing left.
Future<({DateTime from, DateTime to})?> readEarlier(
  HealthSource source,
  HealthStore store,
) async {
  final soFar = await store.readSoFar();
  if (allRead(soFar)) return null;
  final to = soFar.activitiesFrom!;
  final last = to.subtract(const Duration(milliseconds: 1));
  final from = last.isBefore(_firstMonth)
      ? _beginning
      : DateTime(last.year, last.month);
  await store.mergeActivities(from, to, await source.workouts(from, to));
  return (from: from, to: to);
}

/// How much of the first read is done at [now], from 0 to 1.
double shareRead(DateTime activitiesFrom, DateTime now) {
  int months(DateTime since) =>
      (now.year - since.year) * 12 + now.month - since.month;
  return (months(activitiesFrom) / (months(_firstMonth) + 1)).clamp(0, 1);
}

/// Reads and stores the daily values since the last stored day, each kind for itself: access to
/// it can have been given later. Kinds measured seldom are not looked for further back than the
/// days shown, unless nothing was read since.
Future<void> refreshDays(
  HealthSource source,
  HealthStore store,
  DateTime now,
) async {
  final today = dayOf(now);
  final last = await store.lastDays();
  final newest = last.values.fold(DateTime(0), (a, b) => b.isAfter(a) ? b : a);
  final shown = firstRecentDay(today);
  final first = last.isEmpty ? shown : _earlier(newest, shown);
  final read = <HealthKind, ReadDays>{};
  for (final kind in HealthStore.dailyKinds) {
    final stored = last[kind];
    final from = stored == null || stored.isBefore(first)
        ? first
        : _earlier(stored, today);
    read[kind] = (from: from, values: await _daysOf(kind, source, from, now));
  }
  await store.saveDays(read);
}

/// Reads the route of [workout] alone, for its preview.
///
/// Like its heart rate, it is read from Apple Health only until some was found. One can still
/// arrive after the activity, and it is also missing without access.
Future<List<RoutePoint>> readRoute(
  HealthSource source,
  HealthStore store,
  Workout workout,
) async {
  if (await store.route(workout.id) case final stored?) return stored;
  final route = [
    for (final part in await _findRoutes(source, store, workout))
      ...part.points,
  ];
  if (route.isNotEmpty) await store.saveRoute(workout.id, route);
  return route;
}

/// Reads route and heart rate of [workout], for where they are shown.
Future<Workout> readDetails(
  HealthSource source,
  HealthStore store,
  Workout workout,
) async {
  final route = await readRoute(source, store, workout);
  final heartRate = await _readHeartRate(source, store, workout);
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
    route: route,
    heartRate: heartRate.points,
    heartRateSource: heartRate.source,
  );
}

Future<List<HealthRoute>> _findRoutes(
  HealthSource source,
  HealthStore store,
  Workout workout,
) async {
  final from = workout.start.subtract(_routeLead);
  final routes = await source.routes(from, workout.end);
  // A route belongs to the workout it overlaps most, which can be the one before or after.
  var last = workout.end;
  for (final route in routes) {
    if (route.end.isAfter(last)) last = route.end;
  }
  final near = await store.activities(from, last);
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

Future<HeartRate> _readHeartRate(
  HealthSource source,
  HealthStore store,
  Workout workout,
) async {
  if (await store.heartRate(workout.id) case final stored?) return stored;
  final samples = _heartRateOf(
    workout,
    await source.samples(HealthKind.heartRate, workout.start, workout.end),
  );
  final measuredByOther =
      samples.isNotEmpty && samples.first.sourceId != workout.sourceId;
  final heartRate = (
    points: [
      for (final sample in samples) HeartRatePoint(sample.start, sample.value),
    ],
    source: measuredByOther ? samples.first.sourceName : null,
  );
  if (samples.isNotEmpty) await store.saveHeartRate(workout.id, heartRate);
  return heartRate;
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

/// The values of [kind] for the days from [first] to [now] that have one.
Future<Map<DateTime, num>> _daysOf(
  HealthKind kind,
  HealthSource source,
  DateTime first,
  DateTime now,
) async {
  // By calendar date, not by adding 24 hours: days with a clock change are shorter or longer.
  final days = [
    for (var day = first; !day.isAfter(now); day = _daysBefore(day, -1)) day,
  ];
  Future<Map<DateTime, num>> perDay(
    double Function(List<HealthSample>) value,
  ) async => {
    for (final MapEntry(key: day, value: samples) in _byDay(
      await source.samples(kind, first, now),
    ).entries)
      day: value(samples),
  };
  switch (kind) {
    case HealthKind.hrv:
      return perDay(_mean);
    case HealthKind.sleep:
      // From noon, to include the night before the first day.
      final sleep = _sleepByDay(
        await source.asleep(
          DateTime(first.year, first.month, first.day - 1, 12),
          now,
        ),
      );
      // Not naps on the day before, of which only a part was read, nor the coming night.
      return {
        for (final day in days)
          if (sleep[day] case final time?) day: time.inMilliseconds,
      };
    case HealthKind.steps:
      final steps = {
        for (final day in days)
          day: await source.steps(day, _earlier(_daysBefore(day, -1), now)),
      };
      // Apple Health answers 0 for a day without entries.
      return steps..removeWhere((_, steps) => steps == 0);
    default:
      return perDay(_latest);
  }
}

Map<DateTime, List<HealthSample>> _byDay(List<HealthSample> samples) {
  final days = <DateTime, List<HealthSample>>{};
  for (final sample in samples) {
    days.putIfAbsent(dayOf(sample.start), () => []).add(sample);
  }
  return days;
}

double _latest(List<HealthSample> samples) =>
    samples.reduce((a, b) => b.start.isAfter(a.start) ? b : a).value;

double _mean(List<HealthSample> samples) =>
    samples.fold(0.0, (sum, sample) => sum + sample.value) / samples.length;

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
