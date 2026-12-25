import 'health_reader.dart';
import 'health_source.dart';
import 'health_store.dart';
import 'model.dart';
import 'splits.dart';

typedef PastActivity = ({Workout activity, Summary summary});

/// How far the reading of earlier activities is: the one that was read last, and the share.
typedef SummariesRead = ({DateTime from, double share});

/// Finds the summaries of activities. Route and heart rate of those that were never shown are read
/// from Apple Health for it, once; only when the very first route or heart rate of all is found,
/// those without one are read once more, see [HealthStore.saveRoute].
class SummaryReader {
  SummaryReader(this._source, this._store);

  final HealthSource _source;
  final HealthStore _store;

  /// Those that are read right now, for two that want the same.
  final _running = <String, Future<Summary?>>{};

  /// Those that are not stored because something can still arrive, and after which read of Apple
  /// Health they were made.
  final _passing = <String, Summary>{};
  int? _passingAfter;

  /// The summaries of [activities], read from the newest to the oldest as long as [goOn] says so.
  /// [reads] tells how often Apple Health was read.
  Future<List<PastActivity>> read(
    Iterable<Workout> activities, {
    required DateTime now,
    required int reads,
    required bool Function() goOn,
    void Function(SummariesRead read)? onRead,
  }) async {
    if (_passingAfter != reads) _passing.clear();
    _passingAfter = reads;
    final stored = await _store.summaries();
    final sorted = [...activities]..sort((a, b) => b.start.compareTo(a.start));
    final missing = {
      for (final activity in sorted)
        if (!stored.containsKey(activity.id) &&
            !_passing.containsKey(activity.id))
          activity.id,
    };
    final result = <PastActivity>[];
    var done = 0;
    for (final activity in sorted) {
      Summary? summary = stored[activity.id] ?? _passing[activity.id];
      if (missing.contains(activity.id)) {
        if (!goOn()) break;
        summary = await (_running[activity.id] ??= _summarize(activity, now)
            .whenComplete(() {
              // Not returned: it would wait for itself.
              _running.remove(activity.id);
            }));
        onRead?.call((from: activity.start, share: ++done / missing.length));
      }
      if (summary != null) result.add((activity: activity, summary: summary));
    }
    return result;
  }

  Future<Summary?> _summarize(Workout activity, DateTime now) async {
    final details = await readDetails(_source, _store, activity);
    final isComplete = details.hasRoute && details.hasHeartRate;
    final isFinal =
        isComplete ||
        activity.end.isBefore(
          DateTime(now.year, now.month, now.day - lateArrivalDays),
        );
    final summary = await _store.summarize(activity.id, isFinal: isFinal);
    if (summary != null && !isFinal) _passing[activity.id] = summary;
    return summary;
  }
}
