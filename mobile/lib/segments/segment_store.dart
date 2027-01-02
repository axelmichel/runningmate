import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../health/health_store.dart';
import '../health/model.dart';
import '../mac/mac_store.dart';
import 'segment.dart';

/// The segments as of the last time the Mac handed them over; [at] is null if it never did.
/// [isOfMac] is whether that was the paired Mac.
typedef StoredSegments = ({List<Segment> all, DateTime? at, bool isOfMac});

/// Keeps the segments of the Mac in the database of the [HealthStore]. They are only replaced as a
/// whole, and stay after disconnecting.
class SegmentStore {
  SegmentStore(this._health);

  final HealthStore _health;

  Future<Database> get _database => _health.database;

  static const _at = 'segments_at';

  /// Stores what the Mac has [at] this time instead of all before. The activities are known by
  /// their id here from now on, so that they are still found when the Mac is forgotten.
  Future<void> replace(List<Segment> onMac, {required DateTime at}) async =>
      (await _database).transaction((transaction) async {
        final here = await MacStore.activitiesOf(transaction, {
          for (final segment in onMac)
            for (final effort in segment.efforts) ?effort.activity,
        });
        final batch = transaction.batch()
          ..delete('segments')
          ..delete('segment_efforts');
        for (final (place, segment) in onMac.indexed) {
          batch.insert('segments', {
            'id': segment.id,
            'place': place,
            'value': jsonEncode(segment.value),
          });
          for (final effort in segment.efforts) {
            final activity = switch (effort.activity) {
              final known? => HealthStore.idArgs(here[known] ?? known),
              null => const [null, null],
            };
            batch.insert('segment_efforts', {
              'segment': segment.id,
              'source': activity[0],
              'id': activity[1],
              'start_ms': effort.start.millisecondsSinceEpoch,
              'seconds': effort.seconds,
              'bpm': effort.bpm,
              'start_km': effort.startKm,
              'end_km': effort.endKm,
              'rank': effort.rank,
            });
          }
        }
        await batch.commit(noResult: true);
        await HealthStore.setState(transaction, _at, at.millisecondsSinceEpoch);
        await HealthStore.setState(transaction, MacStore.hasSegments, 1);
      });

  Future<StoredSegments> read() async => (await _database).transaction((
    transaction,
  ) async {
    final efforts = <int, List<Effort>>{};
    for (final row in await transaction.query(
      'segment_efforts',
      // As the Mac ordered them.
      orderBy: 'number',
    )) {
      efforts
          .putIfAbsent(row['segment']! as int, () => [])
          .add(
            Effort(
              activity: switch ((row['source'], row['id'])) {
                (final String source, final String id) => Origin(
                  source,
                  id,
                ).key,
                _ => null,
              },
              start: HealthStore.timeOf(row['start_ms'])!,
              seconds: (row['seconds']! as num).toDouble(),
              bpm: (row['bpm'] as num?)?.toDouble(),
              startKm: (row['start_km']! as num).toDouble(),
              endKm: (row['end_km']! as num).toDouble(),
              rank: row['rank']! as int,
            ),
          );
    }
    final state = await HealthStore.stateOf(transaction);
    return (
      all: [
        for (final row in await transaction.query('segments', orderBy: 'place'))
          Segment(
            row['id']! as int,
            jsonDecode(row['value']! as String) as Map<String, dynamic>,
            efforts[row['id']] ?? const [],
          ),
      ],
      at: HealthStore.timeOf(state[_at]),
      isOfMac: state.containsKey(MacStore.hasSegments),
    );
  });
}
