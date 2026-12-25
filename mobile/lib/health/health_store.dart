import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'model.dart';
import 'same_recording.dart';
import 'splits.dart';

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

/// How far the stored daily values reach. All null before the first read.
typedef DaysReadSoFar = ({
  /// The last successful read; steps are stored up to then.
  DateTime? readAt,

  /// All values of a kind from this day on are stored; none for a kind that was never read.
  Map<HealthKind, DateTime> from,
});

/// The parts of a day that are only read when they are shown.
typedef DayCourse = ({
  /// The steps of each hour, one after the other; null until they are read.
  List<int>? hours,

  /// When one was asleep on that day; null until it is read.
  List<TimeRange>? asleep,
});

/// What was read from Apple Health, in a database on the iPhone. `mac/mac_store.dart` keeps there
/// what the paired Mac has, `profile/profile_store.dart` what the user entered, `map/map_store.dart`
/// the map.
///
/// Apple Health answers with nothing both when there is nothing and when it may not be read.
/// So nothing is taken away because of an answer that is empty altogether.
class HealthStore {
  HealthStore(this._open, {this.now = DateTime.now});

  /// The one of the app. iOS keeps it in the folder of the app.
  HealthStore.onDevice()
    : this(
        () => openDatabase(
          'runningmate.db',
          version: version,
          onCreate: (database, _) => create(database),
          onUpgrade: upgrade,
        ),
      );

  static const version = 7;

  final Future<Database> Function() _open;
  final DateTime Function() now;
  Database? _database;

  Future<Database> get database async => _database ??= await _open();

  static const _source = Origin.health;

  static const _readAt = 'read_at';
  static const _activitiesReadAt = 'activities_read_at';
  static const _activitiesFrom = 'activities_from';

  /// When the daily values were last read, and from which day on each kind is stored: as yyyymmdd,
  /// which means the same day in every time zone.
  static const _daysReadAt = 'days_read_at';
  static const _daysFrom = 'days_from_';

  /// When the app went to the background; missing while it is shown.
  static const _leftAt = 'left_at';

  /// Set from the first opening on after which added activities can be told from older ones.
  static const marksNew = 'marks_new';

  /// Followed by a column with route or heart rate: set once Apple Health had one of any activity.
  static const _found = 'found_';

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
        await _createActivities(transaction);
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
        await _createCourses(transaction);
        await _createProfile(transaction);
        await _createSummaries(transaction);
        await _createGoals(transaction);
        await _createMap(transaction);
      });

  /// The tiles of the map as they were loaded, and the pictures of routes on it, see
  /// `map/map_store.dart`. A picture is gone as soon as the route changes or the activity is
  /// deleted.
  static Future<void> _createMap(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE map_tiles (
        zoom INTEGER NOT NULL,
        x INTEGER NOT NULL,
        y INTEGER NOT NULL,
        used_ms INTEGER NOT NULL,
        size INTEGER NOT NULL,
        data BLOB NOT NULL,
        PRIMARY KEY (zoom, x, y)
      )''');
    await database.execute('''
      CREATE TABLE map_previews (
        source TEXT NOT NULL,
        id TEXT NOT NULL,
        look TEXT NOT NULL,
        png BLOB NOT NULL,
        PRIMARY KEY (source, id, look)
      )''');
    const forget =
        'BEGIN DELETE FROM map_previews WHERE source = OLD.source AND id = OLD.id; END';
    await database.execute(
      'CREATE TRIGGER preview_of_deleted AFTER DELETE ON activities $forget',
    );
    await database.execute(
      'CREATE TRIGGER preview_of_changed AFTER UPDATE ON activities '
      'WHEN OLD.route IS NOT NEW.route $forget',
    );
  }

  /// The goals of the paired Mac in one row, as it sent them, see `mac/mac_store.dart`.
  static Future<void> _createGoals(DatabaseExecutor database) =>
      database.execute('CREATE TABLE mac_goals (json TEXT NOT NULL)');

  /// The [Summary] of each activity, as JSON. It is gone as soon as something of the activity
  /// changes that it was made from, or the activity is deleted.
  static Future<void> _createSummaries(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE summaries (
        source TEXT NOT NULL,
        id TEXT NOT NULL,
        summary TEXT NOT NULL,
        PRIMARY KEY (source, id)
      )''');
    const forget =
        'BEGIN DELETE FROM summaries WHERE source = OLD.source AND id = OLD.id; END';
    await database.execute(
      'CREATE TRIGGER summary_of_deleted AFTER DELETE ON activities $forget',
    );
    const madeFrom = [
      'sport',
      'start_ms',
      'end_ms',
      'in_health',
      'route',
      'heart_rate',
    ];
    await database.execute(
      'CREATE TRIGGER summary_of_changed AFTER UPDATE ON activities '
      'WHEN ${[for (final column in madeFrom) 'OLD.$column IS NOT NEW.$column'].join(' OR ')} '
      '$forget',
    );
  }

  /// What the user entered in the settings, see `profile/profile_store.dart`. A detail that was
  /// removed has no value.
  static Future<void> _createProfile(DatabaseExecutor database) =>
      database.execute('CREATE TABLE profile (name TEXT PRIMARY KEY, value)');

  /// What is only read of the days that are shown, as JSON. The steps of a stretch of an activity
  /// are kept by its times alone: if the activity is changed or deleted, nobody asks for them.
  static Future<void> _createCourses(DatabaseExecutor database) async {
    await database.execute(
      'CREATE TABLE day_courses (day TEXT PRIMARY KEY, hours TEXT, asleep TEXT)',
    );
    await database.execute('''
      CREATE TABLE stretch_steps (
        from_ms INTEGER NOT NULL,
        to_ms INTEGER NOT NULL,
        steps INTEGER NOT NULL,
        PRIMARY KEY (from_ms, to_ms)
      )''');
  }

  /// Times in milliseconds since 1970, or in seconds (`_s`) as the Mac has them. Route and heart
  /// rate are JSON, null until they were read, and last, so that lists do not have to read past
  /// them.
  ///
  /// `recorded_ms` is when the recording began, for Apple Health the start it has. The start can
  /// have been edited on the Mac. `changed_s` is the last change on the iPhone, `from_mac` whether
  /// the Mac's version is stored, which Apple Health does not overwrite. `seen` is whether Apple
  /// Health had it in a read since the pairing. The `mac_` columns are about the paired Mac:
  /// `mac_changed_s` is the change both have, `mac_key` the [Origin.key] under which it has the
  /// recording from another source. `found_s` is when something was found that the Mac lacks. That
  /// is no change: it is sent, but does not win over one made on the Mac.
  static Future<void> _createActivities(DatabaseExecutor database) async {
    await database.execute('''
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
        in_health INTEGER NOT NULL,
        seen INTEGER NOT NULL,
        from_mac INTEGER NOT NULL,
        recorded_ms INTEGER NOT NULL,
        changed_s INTEGER NOT NULL,
        found_s INTEGER,
        mac_changed_s INTEGER,
        mac_state TEXT,
        mac_at_ms INTEGER,
        mac_key TEXT,
        heart_rate_source TEXT,
        heart_rate TEXT,
        route TEXT,
        PRIMARY KEY (source, id)
      )''');
    await database.execute(
      'CREATE INDEX activities_by_start ON activities (start_ms)',
    );
    // Deleted activities. `by_mac` tells those deleted on the Mac, which Apple Health can still
    // have; `was_there` those the Mac had, `told` whether it knows. `mac_key` as for activities.
    await database.execute('''
      CREATE TABLE deleted (
        source TEXT NOT NULL,
        id TEXT NOT NULL,
        recorded_ms INTEGER NOT NULL,
        mac_key TEXT,
        by_mac INTEGER NOT NULL,
        was_there INTEGER NOT NULL,
        told INTEGER NOT NULL,
        PRIMARY KEY (source, id, recorded_ms)
      )''');
  }

  /// Version 2 adds what the exchange with the Mac needs, version 3 the course of a day,
  /// version 4 the profile, version 5 the summaries, version 6 the goals of the Mac,
  /// version 7 the map. sqflite runs this in a transaction.
  static Future<void> upgrade(Database database, int from, int to) async {
    if (from < 2) await _addExchange(database);
    if (from < 3) await _createCourses(database);
    if (from < 4) await _createProfile(database);
    if (from < 5) await _createSummaries(database);
    if (from < 6) await _createGoals(database);
    if (from < 7) await _createMap(database);
  }

  static Future<void> _addExchange(Database database) async {
    await database.execute('ALTER TABLE activities RENAME TO activities_1');
    await database.execute('DROP INDEX activities_by_start');
    await _createActivities(database);
    await database.execute('''
      INSERT INTO activities (source, id, sport, start_ms, end_ms, duration_ms, distance_m,
        energy_kcal, source_id, source_name, is_new, in_health, seen, from_mac, recorded_ms,
        changed_s, heart_rate_source, heart_rate, route)
      SELECT source, id, sport, start_ms, end_ms, duration_ms, distance_m, energy_kcal, source_id,
        source_name, is_new, 1, 1, 0, start_ms, end_ms / 1000, heart_rate_source, heart_rate, route
      FROM activities_1''');
    await database.execute('DROP TABLE activities_1');
  }

  static Future<Map<String, int>> stateOf(DatabaseExecutor database) async => {
    for (final row in await database.query('state'))
      row['name']! as String: row['value']! as int,
  };

  static Future<void> setState(
    DatabaseExecutor database,
    String name,
    int value,
  ) => database.insert('state', {
    'name': name,
    'value': value,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  static DateTime? timeOf(Object? milliseconds) => milliseconds == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(milliseconds as int);

  Future<ReadSoFar> readSoFar() async {
    final state = await stateOf(await database);
    return (
      readAt: timeOf(state[_readAt]),
      activitiesReadAt: timeOf(state[_activitiesReadAt]),
      activitiesFrom: timeOf(state[_activitiesFrom]),
    );
  }

  /// The activities that start in the range, or all of them, without route and heart rate.
  Future<List<Workout>> activities([DateTime? from, DateTime? to]) async => [
    for (final row in await (await database).query(
      'activities',
      columns: listed,
      where: from == null || to == null ? null : _inRange,
      whereArgs: from == null || to == null ? null : _range(from, to),
    ))
      fromRow(row),
  ];

  /// Whether any activity is stored that Apple Health had when it was last read, in the range or
  /// at all.
  Future<bool> hasFromHealth([DateTime? from, DateTime? to]) async =>
      (await (await database).query(
        'activities',
        columns: const ['id'],
        where: from == null || to == null
            ? 'in_health = 1'
            : 'in_health = 1 AND $_inRange',
        whereArgs: from == null || to == null ? null : _range(from, to),
        limit: 1,
      )).isNotEmpty;

  /// The columns of [fromRow].
  static const listed = [
    'source',
    'id',
    'sport',
    'start_ms',
    'end_ms',
    'duration_ms',
    'distance_m',
    'energy_kcal',
    'source_id',
    'source_name',
    'in_health',
    'mac_state',
    'mac_at_ms',
  ];

  static Workout fromRow(Map<String, Object?> row) => Workout(
    id: Origin(row['source']! as String, row['id']! as String).key,
    sport: row['sport']! as String,
    start: timeOf(row['start_ms'])!,
    end: timeOf(row['end_ms'])!,
    duration: Duration(milliseconds: row['duration_ms']! as int),
    distanceMeters: row['distance_m'] as int?,
    energyKcal: row['energy_kcal'] as int?,
    sourceId: row['source_id']! as String,
    sourceName: row['source_name']! as String,
    inHealth: row['in_health'] == 1,
    mac: switch (row['mac_state']) {
      final String state => (
        state: MacState.values.byName(state),
        at: timeOf(row['mac_at_ms']),
      ),
      _ => null,
    },
  );

  static const _inRange = 'start_ms >= ? AND start_ms < ?';
  static List<Object> _range(DateTime from, DateTime to) => [
    from.millisecondsSinceEpoch,
    to.millisecondsSinceEpoch,
  ];

  /// Stores [found], all that Apple Health has between [from] and [to]: what is no longer among
  /// it was deleted there and is removed, unless nothing was found at all. It stays if Apple Health
  /// has not had it since the pairing: a new iPhone gets its activities from iCloud little by
  /// little. The Mac hears of a deletion only if Apple Health has no other copy of the recording.
  /// What was deleted on the Mac stays away. From [from] on, all is stored then. [readAt] is when it was read, for a read
  /// up to the present.
  Future<void> mergeActivities(
    DateTime from,
    DateTime to,
    List<Workout> found, {
    DateTime? readAt,
  }) async => (await database).transaction((transaction) async {
    final state = await stateOf(transaction);
    final batch = transaction.batch();
    final ids = {for (final activity in found) activity.id};
    final known = <Object?>{};
    // Those from elsewhere: one Apple Health has now, too, is not shown twice.
    final others = <(Workout, Object?)>[];
    final gone = <Map<String, Object?>>[];
    if (found.isNotEmpty) {
      for (final row in await transaction.query(
        'activities',
        columns: const [...listed, 'recorded_ms', 'mac_key', 'is_new', 'seen'],
        // Not by the start, which can have been edited on the Mac.
        where: 'source <> ? OR in_health = 1 AND recorded_ms >= ? AND recorded_ms < ?',
        whereArgs: [_source, ..._range(from, to)],
      )) {
        final activity = fromRow(row);
        if (row['source'] != _source) {
          others.add((activity, row['is_new']));
        } else if (ids.contains(activity.id)) {
          known.add(activity.id);
        } else {
          gone.add(row);
        }
      }
    }
    final deleted = await transaction.query(
      'deleted',
      where: 'source = ?',
      whereArgs: const [_source],
    );
    final deletedOnMac = {
      for (final row in deleted)
        if (row['by_mac'] == 1) row['id'],
    };
    final deletedHere = [
      for (final row in deleted)
        if (row['by_mac'] == 0) row,
    ];
    final back = {
      for (final row in deletedHere)
        if (ids.contains(row['id'])) _recordingOf(row),
    };
    for (final row in deletedHere) {
      // To the Mac all copies of a recording are one.
      if (!back.contains(_recordingOf(row)) &&
          !ids.contains(_recordingOf(row))) {
        continue;
      }
      batch.delete(
        'deleted',
        where: isId,
        whereArgs: idArgs(row['id']! as String),
      );
    }
    if (gone.isNotEmpty) {
      final goneIds = {for (final row in gone) row['id']};
      final left = [
        for (final row in await transaction.query(
          'activities',
          columns: const [...listed, 'mac_key'],
          where: 'in_health = 1',
        ))
          if (!goneIds.contains(row['id'])) (fromRow(row), _onMac(row)),
        for (final activity in found)
          if (!known.contains(activity.id) &&
              !deletedOnMac.contains(activity.id))
            (activity, null),
      ];
      for (final row in gone) {
        final activity = fromRow(row);
        final onMac = _onMac(row);
        final hasCopy = left.any(
          (other) => onMac != null && other.$2 != null
              ? onMac == other.$2
              : sameRecording(activity, other.$1),
        );
        if (hasCopy) {
          batch.delete(
            'activities',
            where: isId,
            whereArgs: idArgs(activity.id),
          );
        } else if (row['seen'] == 0) {
          batch.update(
            'activities',
            const {'in_health': 0},
            where: isId,
            whereArgs: idArgs(activity.id),
          );
        } else {
          delete(batch, row, byMac: false);
        }
      }
    }
    for (final activity in found) {
      if (deletedOnMac.contains(activity.id)) continue;
      final copy = known.contains(activity.id)
          ? null
          : others
                .where((other) => sameRecording(other.$1, activity))
                .firstOrNull;
      if (copy != null) {
        others.remove(copy);
        batch.delete('activities', where: isId, whereArgs: idArgs(copy.$1.id));
      }
      // One that is known keeps its label, route and heart rate.
      batch.rawInsert(
        '''
        INSERT INTO activities (source, id, sport, start_ms, end_ms, duration_ms, distance_m,
          energy_kcal, source_id, source_name, is_new, in_health, seen, from_mac, recorded_ms,
          changed_s, mac_state, mac_key)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 1, 0, ?, ?, ?, ?)
        ON CONFLICT (source, id) DO UPDATE SET in_health = 1, seen = 1,
          source_id = excluded.source_id, source_name = excluded.source_name, energy_kcal = excluded.energy_kcal,
          changed_s = CASE WHEN from_mac OR sport = excluded.sport
              AND start_ms = excluded.start_ms AND end_ms = excluded.end_ms
              AND distance_m IS excluded.distance_m
            THEN changed_s ELSE ? END,
          sport = CASE WHEN from_mac THEN sport ELSE excluded.sport END,
          start_ms = CASE WHEN from_mac THEN start_ms ELSE excluded.start_ms END,
          recorded_ms = excluded.recorded_ms,
          end_ms = CASE WHEN from_mac THEN end_ms ELSE excluded.end_ms END,
          duration_ms = CASE WHEN from_mac THEN duration_ms ELSE excluded.duration_ms END,
          distance_m = CASE WHEN from_mac THEN distance_m ELSE excluded.distance_m END''',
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
          copy?.$2 ?? state[marksNew] ?? 0,
          activity.start.millisecondsSinceEpoch,
          // Not now: after a new installation it would seem newer than what the Mac has.
          seconds(activity.end),
          copy == null ? null : MacState.there.name,
          copy?.$1.id,
          seconds(now()),
        ],
      );
    }
    await batch.commit(noResult: true);
    final stored = state[_activitiesFrom];
    if (stored == null || from.millisecondsSinceEpoch < stored) {
      await setState(transaction, _activitiesFrom, from.millisecondsSinceEpoch);
    }
    if (readAt != null) {
      final at = readAt.millisecondsSinceEpoch;
      await setState(transaction, _readAt, at);
      if (found.isNotEmpty || state[_activitiesReadAt] == null) {
        await setState(transaction, _activitiesReadAt, at);
      }
    }
  });

  static int seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;

  /// The [Origin.key] of the recording on the Mac that a row of an activity or a deletion of Apple
  /// Health stands for.
  static String _recordingOf(Map<String, Object?> row) =>
      row['mac_key'] as String? ?? row['id']! as String;

  /// As [_recordingOf], null if it is not known that the Mac has it.
  static String? _onMac(Map<String, Object?> row) =>
      _isThere(fromRow(row)) ? _recordingOf(row) : null;

  static bool _isThere(Workout activity) =>
      const [MacState.there, MacState.needsRoute].contains(activity.mac?.state);

  /// Removes an activity, given its [listed] columns, `recorded_ms` and `mac_key`, and remembers
  /// that it was deleted.
  static void delete(
    Batch batch,
    Map<String, Object?> row, {
    required bool byMac,
  }) {
    final activity = fromRow(row);
    batch
      ..delete('activities', where: isId, whereArgs: idArgs(activity.id))
      ..insert('deleted', {
        'source': row['source'],
        'id': row['id'],
        'recorded_ms': row['recorded_ms'],
        'mac_key': row['mac_key'],
        'by_mac': byMac ? 1 : 0,
        'was_there': _isThere(activity) ? 1 : 0,
        'told': byMac ? 1 : 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Forgets how far the activities were read, for a first read from the start.
  Future<void> startAnew() async => (await database).delete(
    'state',
    where: 'name IN (?, ?)',
    whereArgs: const [_activitiesReadAt, _activitiesFrom],
  );

  /// The app is shown, after a start or from the background. After more than a [shortAbsence]
  /// that is an opening: what was new no longer is, and what is added from now on will be.
  /// Before all activities were read once, added ones could not be told from older ones.
  Future<void> show(DateTime now, {required bool allRead}) async =>
      (await database).transaction((transaction) async {
        final left = timeOf((await stateOf(transaction))[_leftAt]);
        await transaction.delete(
          'state',
          where: 'name = ?',
          whereArgs: const [_leftAt],
        );
        if (left != null && now.difference(left) < shortAbsence) return;
        await transaction.update('activities', const {'is_new': 0});
        final any = await transaction.query('activities', limit: 1);
        if (allRead && any.isNotEmpty) await setState(transaction, marksNew, 1);
      });

  /// The app goes to the background.
  Future<void> leave(DateTime now) async =>
      setState(await database, _leftAt, now.millisecondsSinceEpoch);

  /// The ids of the activities added since the last opening.
  Future<Set<String>> newIds() async => {
    for (final row in await (await database).query(
      'activities',
      columns: const ['source', 'id'],
      where: 'is_new = 1',
    ))
      Origin(row['source']! as String, row['id']! as String).key,
  };

  static const isId = 'source = ? AND id = ?';
  static List<Object> idArgs(String key) => switch (Origin.of(key)) {
    Origin(:final source, :final id) => [source, id],
  };

  /// One of the JSON columns of an activity, with the source of the heart rate.
  Future<(List<List<num?>>, String?)?> _details(
    String id,
    String column,
  ) async {
    final rows = await (await database).query(
      'activities',
      columns: [column, 'heart_rate_source'],
      where: isId,
      whereArgs: idArgs(id),
    );
    final stored = rows.firstOrNull;
    final json = stored?[column] as String?;
    if (json == null) return null;
    return (_pointsOf(json), stored!['heart_rate_source'] as String?);
  }

  /// Stores what Apple Health has for [column] of an activity, and [more]. Does nothing to it if it
  /// was removed meanwhile. The version the Mac has lacks what was found only now.
  ///
  /// With the very first one of all, access can have been missing until now: the summaries made
  /// without any are forgotten. This happens once.
  Future<void> _saveDetails(
    String id,
    String column,
    String json, [
    Map<String, Object?> more = const {},
  ]) async => (await database).transaction((transaction) async {
    await transaction.update(
      'activities',
      {column: json, ...more},
      where: isId,
      whereArgs: idArgs(id),
    );
    await transaction.rawUpdate(
      'UPDATE activities SET found_s = MAX(?, mac_changed_s + 1) '
      'WHERE $isId AND mac_changed_s IS NOT NULL',
      [seconds(now()), ...idArgs(id)],
    );
    final found = '$_found$column';
    if ((await stateOf(transaction)).containsKey(found)) return;
    await setState(transaction, found, 1);
    await transaction.delete(
      'summaries',
      where:
          'EXISTS (SELECT 1 FROM activities WHERE activities.source = summaries.source '
          'AND activities.id = summaries.id AND $column IS NULL)',
    );
  });

  /// Null if it was not read yet.
  Future<List<RoutePoint>?> route(String id) async =>
      switch (await _details(id, 'route')) {
        (final points, _) => _routeOf(points),
        null => null,
      };

  static List<RoutePoint> _routeOf(List<List<num?>> points) => [
    for (final [time, latitude, longitude, altitude] in points)
      RoutePoint(
        time: timeOf(time)!,
        latitude: latitude!.toDouble(),
        longitude: longitude!.toDouble(),
        altitude: altitude?.toDouble(),
      ),
  ];

  static List<HeartRatePoint> _beatsOf(List<List<num?>> points) => [
    for (final [time, bpm] in points)
      HeartRatePoint(timeOf(time)!, bpm!.toDouble()),
  ];

  static List<List<num?>> _pointsOf(String json) => [
    for (final point in jsonDecode(json) as List<dynamic>)
      (point as List<dynamic>).cast<num?>(),
  ];

  Future<void> saveRoute(String id, List<RoutePoint> route) =>
      _saveDetails(id, 'route', routeJson(route));

  static String routeJson(List<RoutePoint> route) => jsonEncode([
    for (final point in route)
      [
        point.time.millisecondsSinceEpoch,
        point.latitude,
        point.longitude,
        point.altitude,
      ],
  ]);

  /// Null if it was not read yet.
  Future<HeartRate?> heartRate(String id) async => switch (await _details(
    id,
    'heart_rate',
  )) {
    (final points, final source) => (points: _beatsOf(points), source: source),
    null => null,
  };

  Future<void> saveHeartRate(String id, HeartRate heartRate) => _saveDetails(
    id,
    'heart_rate',
    heartRateJson(heartRate.points),
    {'heart_rate_source': heartRate.source},
  );

  /// Those that are stored, by the id of their activity.
  Future<Map<String, Summary>> summaries() async => {
    for (final row in await (await database).query('summaries'))
      Origin(row['source']! as String, row['id']! as String).key:
          Summary.fromJson(row['summary']! as String),
  };

  /// The summary of an activity from what is stored of it; null if it was removed meanwhile. It is
  /// kept if route and heart rate are there, or if [isFinal]: nothing more is
  /// expected.
  Future<Summary?> summarize(String id, {required bool isFinal}) async =>
      (await database).transaction((transaction) async {
        final row = (await transaction.query(
          'activities',
          columns: const [...listed, 'route', 'heart_rate'],
          where: isId,
          whereArgs: idArgs(id),
        )).firstOrNull;
        if (row == null) return null;
        final (route, beats) = (row['route'], row['heart_rate']);
        final summary = summaryOf(
          fromRow(row).withDetails(
            route is String ? _routeOf(_pointsOf(route)) : const [],
            beats is String ? _beatsOf(_pointsOf(beats)) : const [],
          ),
        );
        if (isFinal || route != null && beats != null) {
          await transaction.insert('summaries', {
            'source': row['source'],
            'id': row['id'],
            'summary': summary.toJson(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        return summary;
      });

  static String heartRateJson(List<HeartRatePoint> points) => jsonEncode([
    for (final point in points) [point.time.millisecondsSinceEpoch, point.bpm],
  ]);

  static String _dayKey(DateTime day) => day.toIso8601String().substring(0, 10);

  /// The stored days from [first] on and before [end], or all of them, by local midnight.
  Future<Map<DateTime, DailyValues>> days([
    DateTime? first,
    DateTime? end,
  ]) async => {
    for (final row in await (await database).query(
      'daily_values',
      where: 'day >= ? AND day < ?',
      // Texts: a digit comes after nothing and before a letter.
      whereArgs: [
        first == null ? '' : _dayKey(first),
        end == null ? 'z' : _dayKey(end),
      ],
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

  static int _dayNumber(DateTime day) =>
      day.year * 10000 + day.month * 100 + day.day;
  static DateTime _dayNumbered(int number) =>
      DateTime(number ~/ 10000, number ~/ 100 % 100, number % 100);

  Future<DaysReadSoFar> daysReadSoFar() async {
    final state = await stateOf(await database);
    return (
      readAt: timeOf(state[_daysReadAt]),
      from: {
        for (final kind in dailyKinds)
          if (state['$_daysFrom${kind.name}'] case final day?)
            kind: _dayNumbered(day),
      },
    );
  }

  /// The last day with a value of each kind; none for a kind without any.
  Future<Map<HealthKind, DateTime>> lastDays() async =>
      _lastDays(await database);

  static Future<Map<HealthKind, DateTime>> _lastDays(
    DatabaseExecutor database,
  ) async {
    final row = (await database.query(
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

  /// Stores all that Apple Health has of each kind in its [ReadDays]. It takes the place of what
  /// was stored there, unless there is nothing at all. From the first of these days on, all is
  /// stored then.
  ///
  /// [readAt] is when it was read, for a read up to the present. What was read of the course of
  /// these days is then forgotten with them, so that it always fits their values.
  Future<void> saveDays(
    Map<HealthKind, ReadDays> read, {
    DateTime? readAt,
  }) async => (await database).transaction((transaction) async {
    final state = await stateOf(transaction);
    final last = readAt == null ? null : await _lastDays(transaction);
    final progress = {
      if (readAt != null) _daysReadAt: readAt.millisecondsSinceEpoch,
    };
    final batch = transaction.batch();
    for (final MapEntry(key: kind, value: (:from, :to, :values))
        in read.entries) {
      final name = '$_daysFrom${kind.name}';
      final stored = state[name];
      // The very first values of a kind: access to it can have been missing until now, so earlier
      // ones count as unread. This happens once.
      final anew = last != null && last[kind] == null && values.isNotEmpty;
      if (stored == null || anew || _dayNumber(from) < stored) {
        progress[name] = _dayNumber(from);
      }
      if (values.isEmpty) continue;
      final column = _columnOf[kind]!;
      final (where, whereArgs) = to == null
          ? ('day >= ?', [_dayKey(from)])
          : ('day >= ? AND day < ?', [_dayKey(from), _dayKey(to)]);
      batch.update(
        'daily_values',
        {column: null},
        where: where,
        whereArgs: whereArgs,
      );
      for (final MapEntry(key: day, :value) in values.entries) {
        batch.rawInsert(
          'INSERT INTO daily_values (day, $column) VALUES (?, ?) '
          'ON CONFLICT (day) DO UPDATE SET $column = excluded.$column',
          [_dayKey(day), value],
        );
      }
      if (readAt == null) continue;
      if (kind == HealthKind.steps) {
        batch
          ..update(
            'day_courses',
            const {'hours': null},
            where: 'day >= ?',
            whereArgs: [_dayKey(from)],
          )
          ..delete(
            'stretch_steps',
            where: 'to_ms > ?',
            whereArgs: [from.millisecondsSinceEpoch],
          );
      } else if (kind == HealthKind.sleep) {
        // The evening before belongs to the first night.
        batch.update(
          'day_courses',
          const {'asleep': null},
          where: 'day >= ?',
          whereArgs: [_dayKey(DateTime(from.year, from.month, from.day - 1))],
        );
      }
    }
    if (progress.isNotEmpty) {
      batch.rawInsert(
        'INSERT OR REPLACE INTO state (name, value) VALUES '
        '${List.filled(progress.length, '(?, ?)').join(', ')}',
        [
          for (final MapEntry(key: name, :value) in progress.entries) ...[
            name,
            value,
          ],
        ],
      );
    }
    await batch.commit(noResult: true);
  });

  /// What is known of the course of the days from [first] up to [last].
  Future<Map<DateTime, DayCourse>> courses(
    DateTime first,
    DateTime last,
  ) async => {
    for (final row in await (await database).query(
      'day_courses',
      where: 'day >= ? AND day <= ?',
      whereArgs: [_dayKey(first), _dayKey(last)],
    ))
      DateTime.parse(row['day']! as String): (
        hours: switch (row['hours']) {
          final String json => (jsonDecode(json) as List<dynamic>).cast<int>(),
          _ => null,
        },
        asleep: switch (row['asleep']) {
          final String json => [
            for (final range in jsonDecode(json) as List<dynamic>)
              if (range case [final int from, final int to])
                (from: timeOf(from)!, to: timeOf(to)!),
          ],
          _ => null,
        },
      ),
  };

  /// Does [write] unless the daily values were read again since [readAt]: what was read for the
  /// earlier ones may not fit the new ones.
  Future<void> _ifStill(
    DateTime readAt,
    void Function(Batch batch) write,
  ) async => (await database).transaction((transaction) async {
    final state = await stateOf(transaction);
    if (state[_daysReadAt] != readAt.millisecondsSinceEpoch) return;
    final batch = transaction.batch();
    write(batch);
    await batch.commit(noResult: true);
  });

  static void _saveCourse(
    Batch batch,
    DateTime day,
    String part,
    Object json,
  ) => batch.rawInsert(
    'INSERT INTO day_courses (day, $part) VALUES (?, ?) '
    'ON CONFLICT (day) DO UPDATE SET $part = excluded.$part',
    [_dayKey(day), jsonEncode(json)],
  );

  /// The steps per hour of some days, read for the values of [readAt].
  Future<void> saveHours(Map<DateTime, List<int>> hours, DateTime readAt) =>
      _ifStill(readAt, (batch) {
        for (final MapEntry(key: day, :value) in hours.entries) {
          _saveCourse(batch, day, 'hours', value);
        }
      });

  /// When one was asleep on [day], read for the values of [readAt].
  Future<void> saveAsleep(
    DateTime day,
    List<TimeRange> asleep,
    DateTime readAt,
  ) => _ifStill(
    readAt,
    (batch) => _saveCourse(batch, day, 'asleep', [
      for (final (:from, :to) in asleep)
        [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch],
    ]),
  );

  /// The steps in exactly this [stretch]; null until they are read.
  Future<int?> stretchSteps(TimeRange stretch) async =>
      (await (await database).query(
            'stretch_steps',
            where: 'from_ms = ? AND to_ms = ?',
            whereArgs: _range(stretch.from, stretch.to),
          )).firstOrNull?['steps']
          as int?;

  Future<void> saveStretchSteps(
    TimeRange stretch,
    int steps,
    DateTime readAt,
  ) => _ifStill(
    readAt,
    (batch) => batch.insert('stretch_steps', {
      'from_ms': stretch.from.millisecondsSinceEpoch,
      'to_ms': stretch.to.millisecondsSinceEpoch,
      'steps': steps,
    }, conflictAlgorithm: ConflictAlgorithm.replace),
  );
}

/// The heart rate of an activity, and who measured it if that was not the activity's own source.
typedef HeartRate = ({List<HeartRatePoint> points, String? source});

/// The values of one kind that Apple Health has from a day on, sleep in milliseconds: up to the
/// present if [to] is null, else those before that day.
typedef ReadDays = ({DateTime from, DateTime? to, Map<DateTime, num> values});
