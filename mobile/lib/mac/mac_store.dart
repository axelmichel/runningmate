import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../goals/goals.dart';
import '../health/health_store.dart';
import '../health/model.dart';
import '../health/same_recording.dart';
import 'daily_store.dart';
import 'entry_store.dart';
import 'mac_link.dart';
import 'tcx.dart';

/// An activity as it is stored for the exchange.
typedef StoredCopy = ({
  Workout activity,

  /// The last change on the iPhone and the one the Mac has, in Unix seconds.
  int changed,
  int? macChanged,

  /// When something was found that the Mac lacks. It is sent, but wins over no change there.
  int? found,

  /// Set if the Mac has the recording from another source, under this [Origin.key].
  String? macKey,
});

/// An activity that is gone from Apple Health, to be told to the Mac. [macKey] as in [StoredCopy].
typedef Deletion = ({
  Origin origin,
  String? macKey,
  DateTime start,
  bool wasThere,
});

/// What the exchange with the Mac keeps in the database of the [HealthStore].
class MacStore {
  MacStore(this._health);

  final HealthStore _health;

  Future<Database> get _database => _health.database;

  static const _until = 'mac_until';
  static const _syncedAt = 'mac_synced_at';

  /// In the state: there if the paired Mac handed over its segments, see
  /// `segments/segment_store.dart`.
  static const hasSegments = 'mac_segments';

  static const _columns = [
    ...HealthStore.listed,
    'recorded_ms',
    'changed_s',
    'found_s',
    'mac_changed_s',
    'mac_key',
  ];

  /// Where the next list of the Mac's changes begins, in seconds of its clock; null before the
  /// first complete exchange.
  Future<int?> until() async =>
      (await HealthStore.stateOf(await _database))[_until];

  /// The last complete exchange with the paired Mac.
  Future<DateTime?> syncedAt() async => HealthStore.timeOf(
    (await HealthStore.stateOf(await _database))[_syncedAt],
  );

  /// Everything up to [until] was exchanged [at] this time. Without [until] something has to be
  /// fetched again.
  Future<void> setSynced(DateTime at, {int? until}) async =>
      (await _database).transaction((transaction) async {
        await HealthStore.setState(
          transaction,
          _syncedAt,
          at.millisecondsSinceEpoch,
        );
        if (until != null) {
          await HealthStore.setState(transaction, _until, until);
        }
      });

  /// What the paired Mac counts for the goals, as of the last exchange; null if it did not say.
  Future<MacGoals?> goals() async =>
      switch ((await (await _database).query('mac_goals')).firstOrNull) {
        final row? => MacGoals.fromJson(
          jsonDecode(row['json']! as String) as Map<String, dynamic>,
        ),
        null => null,
      };

  /// Stores the answer of the Mac; null if it knows no goals.
  Future<void> setGoals(MacGoals? goals) async {
    final batch = (await _database).batch()..delete('mac_goals');
    if (goals != null) {
      batch.insert('mac_goals', {'json': jsonEncode(goals.json)});
    }
    await batch.commit(noResult: true);
  }

  /// Forgets what the Mac has, and whether it may have the daily values: the next one to be paired
  /// can be another. The activities, entries and segments stay, and so does what was deleted.
  Future<void> forget() async {
    final batch = (await _database).batch()
      ..delete('mac_goals')
      ..delete(
        'state',
        where: 'name IN (?, ?, ?, ?, ?, ?, ?)',
        whereArgs: const [
          _until,
          _syncedAt,
          hasSegments,
          DailyStore.isOn,
          DailyStore.isToDelete,
          DailyStore.isTooOld,
          DailyStore.sentAt,
        ],
      )
      // Another Mac has none of the entries until it was asked for them.
      ..delete(
        'state',
        where:
            'name IN (${List.filled(EntryKind.values.length, '?').join(', ')})',
        whereArgs: [
          for (final kind in EntryKind.values) EntryStore.matched(kind),
        ],
      )
      ..delete(DailyStore.table)
      ..update('activities', const {
        'mac_changed_s': null,
        'mac_state': null,
        'mac_at_ms': null,
        'mac_key': null,
      })
      ..update('deleted', const {'told': 0});
    await batch.commit(noResult: true);
  }

  /// Before the first exchange with a newly paired Mac. What was missing in Apple Health until now
  /// is not told to it: after a move to a new iPhone, Apple Health gets its activities little by
  /// little. So only what it had since then can be deleted there.
  Future<void> begin() async {
    await forget();
    final batch = (await _database).batch()
      ..delete('deleted', where: 'by_mac = 0')
      ..update('activities', const {'seen': 0})
      ..update('copies', const {'seen': 0});
    await batch.commit(noResult: true);
  }

  static StoredCopy _copy(Map<String, Object?> row) => (
    activity: HealthStore.fromRow(row),
    changed: row['changed_s']! as int,
    macChanged: row['mac_changed_s'] as int?,
    found: row['found_s'] as int?,
    macKey: row['mac_key'] as String?,
  );

  /// The activity itself, the one the Mac has under this key, or the one that stands for it here.
  static Future<Map<String, Object?>?> _row(
    DatabaseExecutor database,
    String key,
  ) async =>
      (await database.query(
        'activities',
        columns: _columns,
        where: HealthStore.isId,
        whereArgs: HealthStore.idArgs(key),
      )).firstOrNull ??
      (await database.query(
        'activities',
        columns: _columns,
        where: 'mac_key = ?',
        whereArgs: [key],
      )).firstOrNull ??
      switch (await HealthStore.standsFor(database, Origin.of(key))) {
        // Under its own key it was not found above.
        final other? when other.key != key => {
          ...(await database.query(
            'activities',
            columns: _columns,
            where: HealthStore.isId,
            whereArgs: [other.source, other.id],
          )).single,
          'mac_key': key,
        },
        _ => null,
      };

  /// The id of the activity the Mac has under this [Origin.key]; null if there is none here.
  static Future<String?> activityOf(
    DatabaseExecutor database,
    String key,
  ) async => switch (await _row(database, key)) {
    final row? => HealthStore.fromRow(row).id,
    null => null,
  };

  /// Under which [Origin.key] the Mac has each activity, by its id; null if it does not.
  static Future<Map<String, String?>> keysOnMac(
    DatabaseExecutor database,
  ) async => {
    for (final row in await database.query(
      'activities',
      columns: const ['source', 'id', 'mac_key', 'mac_state'],
    ))
      Origin(
        row['source']! as String,
        row['id']! as String,
      ).key: row['mac_state'] == MacState.there.name
          ? row['mac_key'] as String? ??
                Origin(row['source']! as String, row['id']! as String).key
          : null,
  };

  /// The ids of the activities the Mac has under these [keys]. It can have two of what is one here:
  /// then not that of the copy. Those that are not here are left out.
  static Future<Map<String, String>> activitiesOf(
    DatabaseExecutor database,
    Iterable<String> keys,
  ) async {
    final onMac = await keysOnMac(database);
    final keyOf = <String, String>{};
    for (final key in keys) {
      final activity = onMac.containsKey(key)
          ? key
          : await activityOf(database, key);
      if (activity == null) continue;
      if (key == onMac[activity] || !keyOf.containsKey(activity)) {
        keyOf[activity] = key;
      }
    }
    return {
      for (final MapEntry(key: activity, value: key) in keyOf.entries)
        key: activity,
    };
  }

  /// What the Mac calls the activity that is known here as [origin]; the same if it does not have it.
  Future<Origin> asOnMac(Origin origin) async {
    final database = await _database;
    final activity = (await activitiesOf(database, [origin.key]))[origin.key];
    return switch ((await keysOnMac(database))[activity]) {
      final key? => Origin.of(key),
      null => origin,
    };
  }

  /// Those of the [keys] whose activity was deleted, here or on the Mac.
  static Future<Set<String>> lost(
    DatabaseExecutor database,
    Set<String> keys,
  ) async {
    final here = await activitiesOf(database, keys);
    final deleted = {
      for (final row in await database.query(
        'deleted',
        columns: const ['source', 'id'],
      ))
        Origin(row['source']! as String, row['id']! as String).key,
    };
    return {
      for (final key in keys)
        if (!here.containsKey(key) && deleted.contains(key)) key,
    };
  }

  /// The activity the Mac knows as [origin], also if the iPhone has it from another source.
  Future<StoredCopy?> find(Origin origin) async =>
      switch (await _row(await _database, origin.key)) {
        final row? => _copy(row),
        null => null,
      };

  /// The activities of Apple Health and the providers the Mac does not have as they are now, newest first. Those
  /// since [lookAgain] that lacked route or heart rate are among them: these can still arrive.
  Future<List<Workout>> toSend({required DateTime lookAgain}) async => [
    for (final row in await (await _database).query(
      'activities',
      columns: _columns,
      where:
          '(source = ? OR ${HealthStore.importedHere}) AND (mac_changed_s IS NULL '
          'OR MAX(changed_s, COALESCE(found_s, 0)) > mac_changed_s '
          'OR in_health AND start_ms >= ? AND (route IS NULL OR heart_rate IS NULL))',
      whereArgs: [Origin.health, lookAgain.millisecondsSinceEpoch],
      orderBy: 'start_ms DESC',
    ))
      HealthStore.fromRow(row),
  ];

  /// Notes that the Mac was asked about the version of [key] changed at [changed]. [at] is when it
  /// was sent; null keeps an earlier time.
  Future<void> setState(
    String key,
    MacState state, {
    required int changed,
    DateTime? at,
    String? macKey,
  }) async => (await _database).transaction((transaction) async {
    // From now on it is shown as the one Apple Health has.
    if (macKey != null) {
      await transaction.delete(
        'activities',
        where: '${HealthStore.isId} AND in_health = 0',
        whereArgs: HealthStore.idArgs(macKey),
      );
      if (macKey != key) {
        final batch = transaction.batch();
        HealthStore.moveCopies(batch, macKey, key);
        await batch.commit(noResult: true);
      }
    }
    await transaction.update(
      'activities',
      {
        'mac_state': state.name,
        'mac_changed_s': changed,
        'mac_key': macKey,
        'mac_at_ms': ?at?.millisecondsSinceEpoch,
      },
      where: HealthStore.isId,
      whereArgs: HealthStore.idArgs(key),
    );
  });

  Future<List<Deletion>> deletionsToTell() async => [
    for (final row in await (await _database).query(
      'deleted',
      where: 'told = 0',
    ))
      (
        origin: Origin(row['source']! as String, row['id']! as String),
        macKey: row['mac_key'] as String?,
        start: HealthStore.timeOf(row['recorded_ms'])!,
        wasThere: row['was_there'] == 1,
      ),
  ];

  Future<void> setTold(Origin origin) async => (await _database).update(
    'deleted',
    const {'told': 1, 'was_there': 0},
    where: HealthStore.isId,
    whereArgs: [origin.source, origin.id],
  );

  /// A service's ID tells an activity alone, a file name only together with the start.
  static bool _isSame(
    Origin origin,
    DateTime start,
    Iterable<Object?> starts,
  ) =>
      origin.source != Origin.file ||
      starts.any((other) => startsMatch(HealthStore.timeOf(other)!, start));

  /// Whether the activity known as [origin] was deleted, here or on the Mac.
  Future<bool> isDeleted(Origin origin, DateTime start) async {
    final rows = await (await _database).query(
      'deleted',
      columns: const ['recorded_ms'],
      where: '${HealthStore.isId} OR mac_key = ?',
      whereArgs: [origin.source, origin.id, origin.key],
    );
    if (rows.isNotEmpty) {
      return _isSame(origin, start, [
        for (final row in rows) row['recorded_ms'],
      ]);
    }
    // The one that stood for it was deleted.
    return (await (await _database).query(
      'copies',
      where: 'place = ? AND place_id = ? AND NOT ${HealthStore.stands}',
      whereArgs: [origin.source, origin.id],
    )).isNotEmpty;
  }

  /// Removes an activity that was deleted on the Mac, whatever changed here since. Remembers that
  /// even if there is none: Apple Health can still get it. Returns whether there was one.
  Future<bool> deleteAsOnMac(Origin origin, DateTime start) async =>
      (await _database).transaction((transaction) async {
        final row = await _row(transaction, origin.key);
        final batch = transaction.batch()
          ..insert('deleted', {
            'source': origin.source,
            'id': origin.id,
            'recorded_ms': start.millisecondsSinceEpoch,
            'by_mac': 1,
            'was_there': 0,
            'told': 1,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        final found =
            row != null &&
            _isSame(origin, start, [row['recorded_ms'], row['start_ms']]);
        if (found) HealthStore.delete(batch, row, byMac: true);
        await batch.commit(noResult: true);
        return found;
      });

  /// Stores [listed] with its recording [track] and returns whether that brought anything new. It
  /// does not if the iPhone has the same recording from Apple Health, nor if only something was
  /// changed that does not come with it, such as the title (`captions.dart`).
  ///
  /// [sameTrack] is whether [track] is the one the iPhone has from Apple Health. Then its distance
  /// and duration stay, too: those of the Mac are calculated from the same recording.
  ///
  /// [lacking] is the heart rate the iPhone has and the Mac never had. It stays, and is still to be
  /// sent.
  Future<bool> receive(
    MacActivity listed,
    Track track, {
    required DateTime at,
    bool sameTrack = false,
    List<HeartRatePoint>? lacking,
  }) async => (await _database).transaction((transaction) async {
    final row = await _row(transaction, listed.origin.key);
    final current = row == null ? null : HealthStore.fromRow(row);
    var activity = _received(listed, track, sameTrack ? current : null);
    if (current == null) {
      if (await _link(transaction, activity)) return false;
      final state = await HealthStore.stateOf(transaction);
      await transaction.insert('activities', {
        'source': listed.origin.source,
        'id': listed.origin.id,
        ..._values(activity),
        'recorded_ms': track.start.millisecondsSinceEpoch,
        'source_id': '',
        'source_name': '',
        'in_health': 0,
        'seen': 0,
        // Nothing is new in the first exchange.
        'is_new': state.containsKey(_until)
            ? state[HealthStore.marksNew] ?? 0
            : 0,
        ..._version(listed, at),
      });
      return true;
    }
    final shift = _shift(current.start, activity.start);
    if (lacking != null) {
      activity = activity.withDetails(activity.route, [
        for (final point in lacking)
          HeartRatePoint(point.time.add(shift), point.bpm),
      ]);
    }
    final where = (
      where: HealthStore.isId,
      args: HealthStore.idArgs(current.id),
    );
    final values = _values(activity);
    final stored = (await transaction.query(
      'activities',
      columns: values.keys.toList(),
      where: where.where,
      whereArgs: where.args,
    )).single;
    final changes = {
      for (final MapEntry(:key, :value) in values.entries)
        if (stored[key] != value &&
            !(sameTrack &&
                activity.start == current.start &&
                const ['route', 'heart_rate'].contains(key)) &&
            // Apple Health can still get it.
            !(key == 'heart_rate' &&
                stored[key] == null &&
                activity.heartRate.isEmpty &&
                shift == Duration.zero))
          key: value,
    };
    final changed = row!['changed_s']! as int;
    // A title that was changed on the Mac does not make it know what changed here.
    final isWaiting =
        lacking != null ||
        sameTrack && changed > (row['mac_changed_s'] as int? ?? changed);
    final found = {
      'found_s': isWaiting
          ? max(HealthStore.seconds(at), listed.changed + 1)
          : null,
    };
    await transaction.update(
      'activities',
      changes.isEmpty
          ? {
              'mac_changed_s': listed.changed,
              'mac_state': MacState.there.name,
              ...found,
            }
          : {
              ...changes,
              ...found,
              if (!current.inHealth)
                'recorded_ms': track.start.millisecondsSinceEpoch,
              ..._version(listed, at),
            },
      where: where.where,
      whereArgs: where.args,
    );
    return changes.isNotEmpty;
  });

  /// How far the times of a recording move when its start becomes [to]. Within ten minutes the
  /// start is just that of the first point with a position.
  static Duration _shift(DateTime from, DateTime to) =>
      startsMatch(from, to) ? Duration.zero : to.difference(from);

  /// [listed] as an activity of the app; [own] is the version of Apple Health of the same recording.
  static Workout _received(MacActivity listed, Track track, Workout? own) {
    final start = own != null && startsMatch(own.start, listed.start)
        ? own.start
        : listed.start;
    // After a correction of the day the recording still has its old times.
    final shift = _shift(own?.start ?? track.start, start);
    final duration = own?.duration ?? listed.duration;
    final ends = [start.add(duration), (own?.end ?? track.end).add(shift)];
    return Workout(
      id: listed.origin.key,
      sport: sportFromMac(listed.sport, current: own?.sport),
      start: start,
      end: ends.reduce((a, b) => b.isAfter(a) ? b : a),
      duration: duration,
      distanceMeters: own == null ? listed.distanceMeters : own.distanceMeters,
      sourceId: '',
      sourceName: '',
      route: [
        for (final point in track.route)
          RoutePoint(
            time: point.time.add(shift),
            latitude: point.latitude,
            longitude: point.longitude,
            altitude: point.altitude,
          ),
      ],
      heartRate: [
        for (final point in track.heartRate)
          HeartRatePoint(point.time.add(shift), point.bpm),
      ],
    );
  }

  /// Notes that the Mac has [received] as another recording of an activity of Apple Health or a
  /// provider, if there is one.
  static Future<bool> _link(Transaction transaction, Workout received) async {
    const near = Duration(days: 1);
    for (final row in await transaction.query(
      'activities',
      columns: _columns,
      where: '(source = ? OR from_mac = 0) AND start_ms BETWEEN ? AND ?',
      whereArgs: [
        Origin.health,
        received.start.subtract(near).millisecondsSinceEpoch,
        received.start.add(near).millisecondsSinceEpoch,
      ],
    )) {
      final other = HealthStore.fromRow(row);
      if (!sameRecording(other, received)) continue;
      await transaction.update(
        'activities',
        {'mac_key': received.id, 'mac_state': MacState.there.name},
        where: '${HealthStore.isId} AND mac_key IS NULL',
        whereArgs: HealthStore.idArgs(other.id),
      );
      return true;
    }
    return false;
  }

  static Map<String, Object?> _version(MacActivity listed, DateTime at) => {
    'from_mac': 1,
    'changed_s': listed.changed,
    'mac_changed_s': listed.changed,
    'mac_state': MacState.there.name,
    'mac_at_ms': at.millisecondsSinceEpoch,
  };

  static Map<String, Object?> _values(Workout activity) => {
    'sport': activity.sport,
    'start_ms': activity.start.millisecondsSinceEpoch,
    'end_ms': activity.end.millisecondsSinceEpoch,
    'duration_ms': activity.duration.inMilliseconds,
    'distance_m': activity.distanceMeters,
    'route': HealthStore.routeJson(activity.route),
    'heart_rate': HealthStore.heartRateJson(activity.heartRate),
  };
}
