import 'daily.dart';
import 'health_reader.dart';
import 'health_source.dart';
import 'health_store.dart';
import 'model.dart';
import 'period.dart';

/// Reads what is only read of a day once it is shown: its hours, those of the days that say what is
/// usual, and which steps were training. All of it is stored, up to when the daily values of
/// [_history] were read, so that it fits them.
///
/// Apple Health answers 0 both when there is nothing and when it may not be read. So nothing is
/// stored of such an answer.
class DayReader {
  DayReader(
    this._source,
    this._store,
    this._history,
    this._activities, {
    required this.activitiesFrom,
    this.mayNotRead = const {},
  });

  final HealthSource _source;
  final HealthStore _store;
  final DailyHistory _history;
  final List<Workout> _activities;

  /// From when on the activities are known; before that no steps can be told to be training.
  final DateTime? activitiesFrom;

  /// The kinds the last read found nothing of though there was something before.
  final Set<HealthKind> mayNotRead;

  bool get _readable => !mayNotRead.contains(HealthKind.steps);

  Future<CourseOfDay> course(DateTime day) async {
    final readAt = _history.readAt;
    if (readAt == null) return CourseOfDay(day: day);
    final first = daysAfter(day, -usualDays);
    final hours = await _hours(first, day, readAt);
    return CourseOfDay(
      day: day,
      hours: hours[day],
      training: await _training(day, readAt),
      asleep: await _asleep(day, readAt),
      usualHours: usualHoursOf({
        for (final MapEntry(key: other, :value) in hours.entries)
          if (other != day) other: value,
      }),
    );
  }

  int? stepsOn(DateTime day) => _history.stepsOn(day);

  /// The steps during activities on [day]; null if that cannot be read.
  Future<int?> trainingSteps(DateTime day) async => switch (_history.readAt) {
    final readAt? => CourseOfDay(
      day: day,
      training: await _training(day, readAt),
    ).trainingSteps,
    null => null,
  };

  /// The steps per hour of the days from [first] to [last] that have steps.
  Future<Map<DateTime, List<int>>> _hours(
    DateTime first,
    DateTime last,
    DateTime readAt,
  ) async {
    final stored = await _store.courses(first, last);
    final hours = <DateTime, List<int>>{};
    final missing = <DateTime>[];
    for (var day = first; !day.isAfter(last); day = daysAfter(day, 1)) {
      if (_history.stepsOn(day) == null) continue;
      if (stored[day]?.hours case final known?) {
        hours[day] = known;
      } else {
        missing.add(day);
      }
    }
    if (missing.isEmpty) return hours;
    final from = missing.first;
    final end = daysAfter(missing.last, 1);
    final steps = await _source.stepsPerHour(
      from,
      end.isAfter(readAt) ? readAt : end,
    );
    final read = {
      for (final day in missing)
        if (steps
                .skip(day.difference(from).inHours)
                .take(hourStarts(day).length)
                .toList()
            case final ofDay when ofDay.any((steps) => steps > 0))
          day: ofDay,
    };
    await _store.saveHours(read, readAt);
    return hours..addAll(read);
  }

  Future<List<int>?> _training(DateTime day, DateTime readAt) async {
    final from = activitiesFrom;
    if (from == null || day.isBefore(from)) return null;
    final training = <int>[];
    for (final parts in trainingHours(day, _activities, readAt)) {
      var sum = 0;
      for (final part in parts) {
        var steps = await _store.stretchSteps(part);
        if (steps == null) {
          if (!_readable) return null;
          steps = await _source.steps(part.from, part.to);
          if (steps > 0) await _store.saveStretchSteps(part, steps, readAt);
        }
        sum += steps;
      }
      training.add(sum);
    }
    return training;
  }

  Future<List<TimeRange>> _asleep(DateTime day, DateTime readAt) async {
    final stored = (await _store.courses(day, day))[day]?.asleep;
    if (stored != null) return stored;
    final asleep = await readAsleep(_source, day, readAt);
    if (asleep.isNotEmpty) await _store.saveAsleep(day, asleep, readAt);
    return asleep;
  }
}
