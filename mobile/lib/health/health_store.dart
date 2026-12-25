import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'model.dart';

/// A return after less than this in the background is not a new opening.
const shortAbsence = Duration(minutes: 30);

/// How far the stored activities reach. All null before the first read.
typedef ReadSoFar = ({
  /// The last successful read.
  DateTime? readAt,

  /// The last read of activities that says something, see [HealthStore.mergeActivities].
  DateTime? activitiesReadAt,

  /// All activities from here on are stored.
  DateTime? activitiesFrom,
});

/// What was read from Apple Health, in a database on the iPhone.
///
/// Apple Health answers with nothing both when there is nothing and when it may not be read.
/// So nothing is taken away because of an answer that is empty altogether.
class HealthStore {
  HealthStore(this._open);

  /// The one of the app. iOS keeps it in the folder of the app.
  HealthStore.onDevice()
    : this(
        () => openDatabase(
          'runningmate.db',
          version: version,
          onCreate: (database, _) => create(database),
        ),
      );

  static const version = 1;

  final Future<Database> Function() _open;
  Database? _database;

  Future<Database> get _opened async => _database ??= await _open();

  /// Where the activities come from; other sources follow.
  static const _source = 'healthkit';

  static const _readAt = 'read_at';
  static const _activitiesReadAt = 'activities_read_at';
  static const _activitiesFrom = 'activities_from';

  /// When the app went to the background; missing while it is shown.
  static const _leftAt = 'left_at';

  /// Set from the first opening on after which added activities can be told from older ones.
  static const _marksNew = 'marks_new';

  static const _columnOf = {
    HealthKind.restingHeartRate: 'resting_heart_rate',
    HealthKind.hrv: 'hrv_ms',
    HealthKind.sleep: 'sleep_ms',
    HealthKind.weight: 'weight_kg',
    HealthKind.vo2max: 'vo2max',
    HealthKind.steps: 'steps',
  };

  /// The kinds of which every day has one value.
  static final dailyKinds = _columnOf.keys;

  static Future<void> create(Database database) =>
      database.transaction((transaction) async {
        // Times in milliseconds since 1970. Route and heart rate are JSON, null until they were
        // read, and last, so that lists do not have to read past them.
        await transaction.execute('''
      CREATE TABLE activities (
        source TEXT NOT NULL,
        id TEXT NOT NULL,
        sport TEXT NOT NULL,
        start_ms INTEGER NOT NULL,
        end_ms INTEGER NOT NULL,
        duration_ms INTEGER NOT NULL,
        distance_m INTEGER,
        energy_kcal INTEGER,
        source_id TEXT NOT NULL,
        source_name TEXT NOT NULL,
        is_new INTEGER NOT NULL,
        heart_rate_source TEXT,
        heart_rate TEXT,
        route TEXT,
        PRIMARY KEY (source, id)
      )''');
        await transaction.execute(
          'CREATE INDEX activities_by_start ON activities (start_ms)',
        );
        // The day as yyyy-MM-dd.
        await transaction.execute('''
      CREATE TABLE daily_values (
        day TEXT PRIMARY KEY,
        resting_heart_rate REAL,
        hrv_ms REAL,
        sleep_ms INTEGER,
        weight_kg REAL,
        vo2max REAL,
        steps INTEGER
      )''');
        await transaction.execute(
          'CREATE TABLE state (name TEXT PRIMARY KEY, value INTEGER NOT NULL)',
        );
      });

  static Future<Map<String, int>> _state(DatabaseExecutor database) async => {
    for (final row in await database.query('state'))
      row['name']! as String: row['value']! as int,
  };

  static Future<void> _set(DatabaseExecutor database, String name, int value) =>
      database.insert('state', {
        'name': name,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  static DateTime? _time(Object? milliseconds) => milliseconds == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(milliseconds as int);

  Future<ReadSoFar> readSoFar() async {
    final state = await _state(await _opened);
    return (
      readAt: _time(state[_readAt]),
      activitiesReadAt: _time(state[_activitiesReadAt]),
      activitiesFrom: _time(state[_activitiesFrom]),
    );
  }

  /// The activities that start in the range, or all of them, without route and heart rate.
  Future<List<Workout>> activities([DateTime? from, DateTime? to]) async => [
    for (final row in await (await _opened).query(
      'activities',
      columns: const [
        'id',
        'sport',
        'start_ms',
        'end_ms',
        'duration_ms',
        'distance_m',
        'energy_kcal',
        'source_id',
        'source_name',
      ],
      where: from == null || to == null ? null : _inRange,
      whereArgs: from == null || to == null ? null : _range(from, to),
    ))
      Workout(
        id: row['id']! as String,
        sport: row['sport']! as String,
        start: _time(row['start_ms'])!,
        end: _time(row['end_ms'])!,
        duration: Duration(milliseconds: row['duration_ms']! as int),
        distanceMeters: row['distance_m'] as int?,
        energyKcal: row['energy_kcal'] as int?,
        sourceId: row['source_id']! as String,
        sourceName: row['source_name']! as String,
      ),
  ];

  static const _inRange = 'start_ms >= ? AND start_ms < ?';
  static List<Object> _range(DateTime from, DateTime to) => [
    from.millisecondsSinceEpoch,
    to.millisecondsSinceEpoch,
  ];

  /// Stores [found], all that Apple Health has between [from] and [to]: what is no longer among
  /// it is removed, unless nothing was found at all. From [from] on, all is stored then. [readAt]
  /// is when it was read, for a read up to the present.
  Future<void> mergeActivities(
    DateTime from,
    DateTime to,
    List<Workout> found, {
    DateTime? readAt,
  }) async => (await _opened).transaction((transaction) async {
    final state = await _state(transaction);
    final batch = transaction.batch();
    if (found.isNotEmpty) {
      final ids = {for (final activity in found) activity.id};
      for (final row in await transaction.query(
        'activities',
        columns: ['id'],
        where: 'source = ? AND $_inRange',
        whereArgs: [_source, ..._range(from, to)],
      )) {
        if (!ids.contains(row['id'])) {
          batch.delete('activities', where: _isId, whereArgs: _id(row['id']!));
        }
      }
    }
    for (final activity in found) {
      // One that is known keeps its label, route and heart rate.
      batch.rawInsert(
        '''
        INSERT INTO activities (source, id, sport, start_ms, end_ms, duration_ms, distance_m,
          energy_kcal, source_id, source_name, is_new)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT (source, id) DO UPDATE SET sport = excluded.sport,
          start_ms = excluded.start_ms, end_ms = excluded.end_ms,
          duration_ms = excluded.duration_ms, distance_m = excluded.distance_m,
          energy_kcal = excluded.energy_kcal, source_id = excluded.source_id,
          source_name = excluded.source_name''',
        [
          _source,
          activity.id,
          activity.sport,
          activity.start.millisecondsSinceEpoch,
          activity.end.millisecondsSinceEpoch,
          activity.duration.inMilliseconds,
          activity.distanceMeters,
          activity.energyKcal,
          activity.sourceId,
          activity.sourceName,
          state[_marksNew] ?? 0,
        ],
      );
    }
    await batch.commit(noResult: true);
    final stored = state[_activitiesFrom];
    if (stored == null || from.millisecondsSinceEpoch < stored) {
      await _set(transaction, _activitiesFrom, from.millisecondsSinceEpoch);
    }
    if (readAt != null) {
      final at = readAt.millisecondsSinceEpoch;
      await _set(transaction, _readAt, at);
      if (found.isNotEmpty || state[_activitiesReadAt] == null) {
        await _set(transaction, _activitiesReadAt, at);
      }
    }
  });

  /// Forgets how far the activities were read, for a first read from the start.
  Future<void> startAnew() async => (await _opened).delete(
    'state',
    where: 'name IN (?, ?)',
    whereArgs: const [_activitiesReadAt, _activitiesFrom],
  );

  /// The app is shown, after a start or from the background. After more than a [shortAbsence]
  /// that is an opening: what was new no longer is, and what is added from now on will be.
  /// Before all activities were read once, added ones could not be told from older ones.
  Future<void> show(DateTime now, {required bool allRead}) async =>
      (await _opened).transaction((transaction) async {
        final left = _time((await _state(transaction))[_leftAt]);
        await transaction.delete(
          'state',
          where: 'name = ?',
          whereArgs: const [_leftAt],
        );
        if (left != null && now.difference(left) < shortAbsence) return;
        await transaction.update('activities', const {'is_new': 0});
        final any = await transaction.query('activities', limit: 1);
        if (allRead && any.isNotEmpty) await _set(transaction, _marksNew, 1);
      });

  /// The app goes to the background.
  Future<void> leave(DateTime now) async =>
      _set(await _opened, _leftAt, now.millisecondsSinceEpoch);

  /// The ids of the activities added since the last opening.
  Future<Set<String>> newIds() async => {
    for (final row in await (await _opened).query(
      'activities',
      columns: const ['id'],
      where: 'is_new = 1',
    ))
      row['id']! as String,
  };

  static const _isId = 'source = ? AND id = ?';
  static List<Object> _id(Object id) => [_source, id];

  /// One of the JSON columns of an activity, with the source of the heart rate.
  Future<(List<List<num?>>, String?)?> _details(
    String id,
    String column,
  ) async {
    final rows = await (await _opened).query(
      'activities',
      columns: [column, 'heart_rate_source'],
      where: _isId,
      whereArgs: _id(id),
    );
    final stored = rows.firstOrNull;
    final json = stored?[column] as String?;
    if (json == null) return null;
    return (
      [
        for (final point in jsonDecode(json) as List<dynamic>)
          (point as List<dynamic>).cast<num?>(),
      ],
      stored!['heart_rate_source'] as String?,
    );
  }

  /// Does nothing if the activity was removed meanwhile.
  Future<void> _saveDetails(String id, Map<String, Object?> values) async =>
      (await _opened).update(
        'activities',
        values,
        where: _isId,
        whereArgs: _id(id),
      );

  /// Null if it was not read yet.
  Future<List<RoutePoint>?> route(String id) async =>
      switch (await _details(id, 'route')) {
        (final points, _) => [
          for (final [time, latitude, longitude, altitude] in points)
            RoutePoint(
              time: _time(time)!,
              latitude: latitude!.toDouble(),
              longitude: longitude!.toDouble(),
              altitude: altitude?.toDouble(),
            ),
        ],
        null => null,
      };

  Future<void> saveRoute(String id, List<RoutePoint> route) =>
      _saveDetails(id, {
        'route': jsonEncode([
          for (final point in route)
            [
              point.time.millisecondsSinceEpoch,
              point.latitude,
              point.longitude,
              point.altitude,
            ],
        ]),
      });

  /// Null if it was not read yet.
  Future<HeartRate?> heartRate(String id) async =>
      switch (await _details(id, 'heart_rate')) {
        (final points, final source) => (
          points: [
            for (final [time, bpm] in points)
              HeartRatePoint(_time(time)!, bpm!.toDouble()),
          ],
          source: source,
        ),
        null => null,
      };

  Future<void> saveHeartRate(String id, HeartRate heartRate) =>
      _saveDetails(id, {
        'heart_rate': jsonEncode([
          for (final point in heartRate.points)
            [point.time.millisecondsSinceEpoch, point.bpm],
        ]),
        'heart_rate_source': heartRate.source,
      });

  static String _dayKey(DateTime day) => day.toIso8601String().substring(0, 10);

  /// The stored days from [first] on, by local midnight.
  Future<Map<DateTime, DailyValues>> days(DateTime first) async => {
    for (final row in await (await _opened).query(
      'daily_values',
      where: 'day >= ?',
      whereArgs: [_dayKey(first)],
    ))
      DateTime.parse(row['day']! as String): DailyValues(
        day: DateTime.parse(row['day']! as String),
        restingHeartRate: row['resting_heart_rate'] as double?,
        hrvMs: row['hrv_ms'] as double?,
        sleep: switch (row['sleep_ms'] as int?) {
          final milliseconds? => Duration(milliseconds: milliseconds),
          null => null,
        },
        weightKg: row['weight_kg'] as double?,
        vo2max: row['vo2max'] as double?,
        steps: row['steps'] as int?,
      ),
  };

  /// The last day with a value of each kind; none for a kind without any.
  Future<Map<HealthKind, DateTime>> lastDays() async {
    final row = (await (await _opened).query(
      'daily_values',
      columns: [
        for (final column in _columnOf.values)
          'MAX(CASE WHEN $column IS NOT NULL THEN day END) AS $column',
      ],
    )).single;
    return {
      for (final MapEntry(key: kind, value: column) in _columnOf.entries)
        if (row[column] case final String day) kind: DateTime.parse(day),
    };
  }

  /// Stores all that Apple Health has of each kind from a day on. It takes the place of what was
  /// stored from there on, unless there is nothing at all.
  Future<void> saveDays(Map<HealthKind, ReadDays> read) async =>
      (await _opened).transaction((transaction) async {
        final batch = transaction.batch();
        for (final MapEntry(key: kind, value: (:from, :values))
            in read.entries) {
          if (values.isEmpty) continue;
          final column = _columnOf[kind]!;
          batch.update(
            'daily_values',
            {column: null},
            where: 'day >= ?',
            whereArgs: [_dayKey(from)],
          );
          for (final MapEntry(key: day, :value) in values.entries) {
            batch.rawInsert(
              'INSERT INTO daily_values (day, $column) VALUES (?, ?) '
              'ON CONFLICT (day) DO UPDATE SET $column = excluded.$column',
              [_dayKey(day), value],
            );
          }
        }
        await batch.commit(noResult: true);
      });
}

/// The heart rate of an activity, and who measured it if that was not the activity's own source.
typedef HeartRate = ({List<HeartRatePoint> points, String? source});

/// The values of one kind that Apple Health has from a day on, sleep in milliseconds.
typedef ReadDays = ({DateTime from, Map<DateTime, num> values});
