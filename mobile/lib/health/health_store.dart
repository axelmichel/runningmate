import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'model.dart';
import 'recording.dart';
import 'routes.dart';
import 'same_recording.dart';
import 'splits.dart';
import 'training_effect.dart';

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

/// A peak EPOC and the heart rates it was calculated against.
typedef StoredPeakEpoc = ({int resting, int maximum, double? peak});

/// The parts of a day that are only read when they are shown.
typedef DayCourse = ({
  /// The steps of each hour, one after the other; null until they are read.
  List<int>? hours,

  /// When one was asleep on that day; null until it is read.
  List<TimeRange>? asleep,
});

/// What was read from Apple Health, in a database on the iPhone. `mac/mac_store.dart` keeps there
/// what the paired Mac has, `mac/entry_store.dart` what is kept on both,
/// `mac/daily_store.dart` which daily values it was sent, `mac/captions.dart` titles, comments
/// and corrected effect scores,
/// `gear/gear_store.dart` what the activities were done with, `segments/segment_store.dart` the segments of the Mac,
/// `providers/provider_store.dart` what the providers have,
/// `profile/profile_store.dart` what the user entered, `map/map_store.dart` the map.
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

  static const version = 18;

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
        await _createPeakEpocs(transaction);
        await _createGoals(transaction);
        await _createMap(transaction);
        await _createProviders(transaction);
        await _createEntries(transaction);
        await _createGear(transaction);
        await _createSegments(transaction);
        await _createSentDays(transaction);
        await _createCaptions(transaction);
      });

  /// The title, comment and effect score the user gave an activity, null for one that was cleared, and when,
  /// see `mac/captions.dart`. `part` is a [CaptionPart].
  static Future<void> _createCaptions(DatabaseExecutor database) =>
      database.execute('''
      CREATE TABLE activity_captions (
        source TEXT NOT NULL,
        id TEXT NOT NULL,
        part TEXT NOT NULL,
        text TEXT,
        changed_s INTEGER NOT NULL,
        PRIMARY KEY (source, id, part)
      )''');

  /// The segments of the Mac under the IDs they have there, the value as JSON, and the passes over
  /// them, numbered from the fastest on. `source` and `id` are the activity, also if it is not
  /// here; null if the iPhone cannot know it. See `segments/segment_store.dart`.
  static Future<void> _createSegments(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE segments (
        id INTEGER PRIMARY KEY,
        place INTEGER NOT NULL,
        value TEXT NOT NULL
      )''');
    await database.execute('''
      CREATE TABLE segment_efforts (
        number INTEGER PRIMARY KEY,
        segment INTEGER NOT NULL,
        source TEXT,
        id TEXT,
        start_ms INTEGER NOT NULL,
        seconds REAL NOT NULL,
        bpm REAL,
        start_km REAL NOT NULL,
        end_km REAL NOT NULL,
        rank INTEGER NOT NULL
      )''');
  }

  /// The days whose values were sent to the paired Mac, and these as JSON; empty as long as it is
  /// not known whether the Mac has them as they are now. See `mac/daily_store.dart`.
  static Future<void> _createSentDays(DatabaseExecutor database) =>
      database.execute(
        'CREATE TABLE sent_days (day TEXT PRIMARY KEY, sent TEXT NOT NULL)',
      );

  /// Which shoes or bike an activity was done with, null for none, and when the user said so, see
  /// `gear/gear_store.dart`.
  static Future<void> _createGear(DatabaseExecutor database) =>
      database.execute('''
      CREATE TABLE activity_gear (
        source TEXT NOT NULL,
        id TEXT NOT NULL,
        gear TEXT,
        changed_s INTEGER NOT NULL,
        PRIMARY KEY (source, id)
      )''');

  /// What is kept on iPhone and Mac by the same rules, such as goals, and what was deleted of it,
  /// see `mac/entry_store.dart`. The value is JSON.
  static Future<void> _createEntries(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE entries (
        kind TEXT NOT NULL,
        id TEXT NOT NULL,
        changed_s INTEGER NOT NULL,
        value TEXT NOT NULL,
        PRIMARY KEY (kind, id)
      )''');
    await database.execute('''
      CREATE TABLE deleted_entries (
        kind TEXT NOT NULL,
        id TEXT NOT NULL,
        PRIMARY KEY (kind, id)
      )''');
  }

  /// What an activity is called elsewhere, and how the providers were set up, see
  /// `providers/provider_store.dart`.
  ///
  /// A copy is the same recording at a `place` (a provider or Apple Health) under `place_id`, which is
  /// empty if the provider did not say it. The activity with `source` and `id` stands for it. If that
  /// one is not there, it was deleted: the copy stays, so that it does not come back.
  ///
  /// `app` is what wrote a copy to Apple Health, and `seen` whether Apple Health had that copy in a
  /// read since the pairing, both as for an activity. `compared` is whether it is settled which
  /// version of a provider's activity stays; it is not while the activity may not be imported.
  static Future<void> _createProviders(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE copies (
        place TEXT NOT NULL,
        place_id TEXT NOT NULL,
        recorded_ms INTEGER NOT NULL,
        source TEXT NOT NULL,
        id TEXT NOT NULL,
        how TEXT NOT NULL,
        at_ms INTEGER,
        app TEXT NOT NULL,
        seen INTEGER NOT NULL,
        compared INTEGER NOT NULL,
        PRIMARY KEY (place, place_id, recorded_ms, source, id)
      )''');
    await database.execute(
      'CREATE INDEX copies_by_activity ON copies (source, id)',
    );
    await database.execute('''
      CREATE TABLE providers (
        id TEXT PRIMARY KEY,
        imports INTEGER NOT NULL,
        exports INTEGER NOT NULL,
        sports TEXT NOT NULL,
        since_ms INTEGER NOT NULL,
        listed_ms INTEGER,
        synced_ms INTEGER
      )''');
  }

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

  /// The activities that count for the goals on the paired Mac, with the goals it has, in one row as
  /// it sent them, see `mac/mac_store.dart`.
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
    await _forgetWithActivity(database, 'summaries', trigger: 'summary');
  }

  /// The peak EPOC of each activity, null without any heart rate, and the heart rates it was
  /// calculated against. It is gone like a [Summary], and is to be deleted when the model of the EPOC
  /// changes.
  static Future<void> _createPeakEpocs(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE peak_epocs (
        source TEXT NOT NULL,
        id TEXT NOT NULL,
        resting INTEGER NOT NULL,
        maximum INTEGER NOT NULL,
        peak REAL,
        PRIMARY KEY (source, id)
      )''');
    await _forgetWithActivity(database, 'peak_epocs', trigger: 'peak_epoc');
  }

  /// Deletes what [table] has of an activity as soon as something changes that it was made from, or
  /// the activity is deleted.
  static Future<void> _forgetWithActivity(
    DatabaseExecutor database,
    String table, {
    required String trigger,
  }) async {
    final forget =
        'BEGIN DELETE FROM $table WHERE source = OLD.source AND id = OLD.id; END';
    await database.execute(
      'CREATE TRIGGER ${trigger}_of_deleted AFTER DELETE ON activities $forget',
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
      'CREATE TRIGGER ${trigger}_of_changed AFTER UPDATE ON activities '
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
  /// version 7 the map, version 8 the providers, version 9 what is kept
  /// on both, version 10 the climb in the summaries, which are made again,
  /// version 11 what the activities were done with, version 12 the segments,
  /// version 13 which daily values were sent to the Mac, version 14 the heart rate and the length
  /// of the splits in the summaries, which are made again,
  /// version 15 the titles and comments of the activities; version 16 calls the minimum heart rate
  /// no longer the resting one; version 17 adds the peak EPOC of the activities; version 18 reads
  /// routes again that were mixed from several. sqflite runs this in a transaction.
  static Future<void> upgrade(Database database, int from, int to) async {
    if (from < 2) await _addExchange(database);
    if (from < 3) await _createCourses(database);
    if (from < 4) await _createProfile(database);
    if (from < 5) await _createSummaries(database);
    if (from < 6) await _createGoals(database);
    if (from < 7) await _createMap(database);
    if (from < 8) await _createProviders(database);
    if (from < 9) await _createEntries(database);
    if (from >= 5 && from < 14) await database.delete('summaries');
    if (from < 11) await _createGear(database);
    if (from < 12) await _createSegments(database);
    if (from < 13) await _createSentDays(database);
    if (from < 15) await _createCaptions(database);
    if (from >= 4 && from < 16) {
      // Also when it changed, that it was removed, and what the Mac had.
      await database.execute(
        "UPDATE profile SET name = replace(name, 'restingHeartRate', 'minimumHeartRate')",
      );
    }
    if (from < 17) await _createPeakEpocs(database);
    if (from < 18) await _forgetMixedRoutes(database);
  }

  /// Until version 18 all recordings of the way of a workout were put together, see [withoutCopies].
  /// A route that is much longer than what was measured is read again from Apple Health, and sent to
  /// the Mac as something it lacks.
  static Future<void> _forgetMixedRoutes(Database database) async {
    final found = seconds(DateTime.now());
    // One after the other: together they would need a lot of memory.
    for (final row in await database.query(
      'activities',
      columns: const ['id', 'distance_m'],
      where: 'source = ? AND in_health = 1 AND from_mac = 0 AND distance_m > 0 AND route IS NOT NULL',
      whereArgs: const [Origin.health],
    )) {
      final id = [Origin.health, row['id']];
      final stored = (await database.query(
        'activities',
        columns: const ['route'],
        where: 'source = ? AND id = ?',
        whereArgs: id,
      )).single;
      final length = routeLength(
        _routeOf(_pointsOf(stored['route']! as String)),
      );
      if (length <= 1.5 * (row['distance_m']! as int)) continue;
      await database.update(
        'activities',
        {'route': null, 'found_s': found},
        where: 'source = ? AND id = ?',
        whereArgs: id,
      );
    }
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
  Future<List<Workout>> activities([DateTime? from, DateTime? to]) async {
    final rows = await (await database).query(
      'activities',
      columns: listed,
      where: from == null || to == null ? null : _inRange,
      whereArgs: from == null || to == null ? null : _range(from, to),
    );
    final copies = <String, List<Copy>>{};
    for (final row in await (await database).query('copies')) {
      copies.putIfAbsent(_activityOf(row).key, () => []).add((
        place: row['place']! as String,
        how: HowThere.values.byName(row['how']! as String),
        at: timeOf(row['at_ms']),
        app: row['app']! as String,
      ));
    }
    final captions = <String, Map<CaptionPart, String>>{};
    for (final row in await (await database).query(
      'activity_captions',
      where: 'text IS NOT NULL',
    )) {
      final part = CaptionPart.values.byName(row['part']! as String);
      (captions[_activityOf(row).key] ??= {})[part] = row['text']! as String;
    }
    return [
      for (final row in rows)
        fromRow(
          row,
          copies: copies[_activityOf(row).key] ?? const [],
          caption: captions[_activityOf(row).key] ?? const {},
        ),
    ];
  }

  static Origin _activityOf(Map<String, Object?> row) =>
      Origin(row['source']! as String, row['id']! as String);

  /// Whether any activity is stored that Apple Health had when it was last read, in the range or
  /// at all, also if the version of a provider stands for it.
  Future<bool> hasFromHealth([DateTime? from, DateTime? to]) async {
    final isAll = from == null || to == null;
    final range = isAll ? null : _range(from, to);
    final own = await (await database).query(
      'activities',
      columns: const ['id'],
      where: isAll ? 'in_health = 1' : 'in_health = 1 AND $_inRange',
      whereArgs: range,
      limit: 1,
    );
    if (own.isNotEmpty) return true;
    return (await (await database).query(
      'copies',
      columns: const ['place_id'],
      where:
          "place = '$_source' AND $stands"
          '${isAll ? '' : ' AND recorded_ms >= ? AND recorded_ms < ?'}',
      whereArgs: range,
      limit: 1,
    )).isNotEmpty;
  }

  /// The activities that were imported from a provider and not changed on the Mac since, with what
  /// their versions have.
  Future<List<(Workout, {bool hasRoute, bool hasHeartRate})>> imported() async {
    String has(String column) =>
        "($column IS NOT NULL AND $column <> '[]') AS has_$column";
    return [
      for (final row in await (await database).query(
        'activities',
        columns: [...listed, has('route'), has('heart_rate')],
        where: '$importedHere AND from_mac = 0 AND mac_state IS NOT ?',
        whereArgs: [MacState.there.name],
      ))
        (
          fromRow(row),
          hasRoute: row['has_route'] == 1,
          hasHeartRate: row['has_heart_rate'] == 1,
        ),
    ];
  }

  /// Whether the activity of a row of `copies` is still there.
  static const stands =
      'EXISTS (SELECT 1 FROM activities WHERE activities.source = copies.source '
      'AND activities.id = copies.id)';

  /// Whether an activity was imported from a provider by this iPhone.
  static const importedHere =
      'EXISTS (SELECT 1 FROM copies WHERE copies.source = activities.source '
      'AND copies.id = activities.id AND copies.place = activities.source '
      'AND copies.place_id = activities.id)';

  /// The activity that stands for [origin]; null if there is none, or it was deleted.
  static Future<Origin?> standsFor(
    DatabaseExecutor database,
    Origin origin,
  ) async => switch ((await database.query(
    'copies',
    where: 'place = ? AND place_id = ? AND $stands',
    whereArgs: [origin.source, origin.id],
  )).firstOrNull) {
    final row? => _activityOf(row),
    null => null,
  };

  /// From now on the activity [to] stands for what [from] did. It was also done with the same shoes
  /// or bike, and has the same title and comment; of two the later one counts. The passes over
  /// segments become its own.
  static void moveCopies(Batch batch, String from, String to) {
    batch
      ..rawUpdate(
        'UPDATE OR REPLACE copies SET source = ?, id = ? WHERE $isId',
        [...idArgs(to), ...idArgs(from)],
      )
      ..rawInsert(
        'INSERT INTO activity_gear (source, id, gear, changed_s) '
        'SELECT ?, ?, gear, changed_s FROM activity_gear WHERE $isId '
        'ON CONFLICT (source, id) DO UPDATE SET gear = excluded.gear, '
        'changed_s = excluded.changed_s WHERE excluded.changed_s > changed_s',
        [...idArgs(to), ...idArgs(from)],
      )
      ..delete('activity_gear', where: isId, whereArgs: idArgs(from))
      ..rawInsert(
        'INSERT INTO activity_captions (source, id, part, text, changed_s) '
        'SELECT ?, ?, part, text, changed_s FROM activity_captions WHERE $isId '
        'ON CONFLICT (source, id, part) DO UPDATE SET text = excluded.text, '
        'changed_s = excluded.changed_s WHERE excluded.changed_s > changed_s',
        [...idArgs(to), ...idArgs(from)],
      )
      ..delete('activity_captions', where: isId, whereArgs: idArgs(from))
      ..rawUpdate('UPDATE segment_efforts SET source = ?, id = ? WHERE $isId', [
        ...idArgs(to),
        ...idArgs(from),
      ]);
  }

  /// Notes that the activity [of] is [origin], too, in the place of what was known of that.
  static void addCopy(
    Batch batch,
    Origin origin, {
    required String of,
    required DateTime recorded,
    required HowThere how,
    DateTime? at,
    String app = '',
    bool compared = true,
  }) {
    final [source, id] = idArgs(of);
    batch
      ..delete(
        'copies',
        where:
            'place = ? AND place_id = ?${origin.id.isEmpty ? ' AND $isId' : ''}',
        whereArgs: [
          origin.source,
          origin.id,
          if (origin.id.isEmpty) ...[source, id],
        ],
      )
      ..insert('copies', {
        'place': origin.source,
        'place_id': origin.id,
        'recorded_ms': recorded.millisecondsSinceEpoch,
        'source': source,
        'id': id,
        'how': how.name,
        'at_ms': at?.millisecondsSinceEpoch,
        'app': app,
        'seen': 1,
        'compared': compared ? 1 : 0,
      });
  }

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

  static Workout fromRow(
    Map<String, Object?> row, {
    List<Copy> copies = const [],
    Map<CaptionPart, String> caption = const {},
  }) => Workout(
    copies: copies,
    caption: caption,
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
  /// This also holds for a recording that is here in the version of a provider or the Mac, so that
  /// it does not matter which one came first.
  /// What was deleted on the Mac stays away. From [from] on, all is stored then. [readAt] is when it was read, for a read
  /// up to the present.
  ///
  /// A provider's version stands for the same recording in Apple Health, except for the ids in
  /// [richer], see `providers/provider_store.dart`. What the app of a provider wrote, by its bundle
  /// identifier in [providerApps], is left out if this provider has the recording: also with another
  /// distance, if it starts like the same file.
  Future<void> mergeActivities(
    DateTime from,
    DateTime to,
    List<Workout> found, {
    DateTime? readAt,
    Set<String> richer = const {},
    Map<String, String> providerApps = const {},
  }) async => (await database).transaction((transaction) async {
    final state = await stateOf(transaction);
    final batch = transaction.batch();
    final ids = {for (final activity in found) activity.id};
    final known = <Object?>{};
    // Those from elsewhere: one Apple Health has now, too, is not shown twice.
    final others = <(Workout, Map<String, Object?>)>[];
    // What other activities stand for, and which ones.
    final copies = {
      for (final row in await transaction.query(
        'copies',
        where: 'place = ?',
        whereArgs: const [_source],
      ))
        row['place_id']! as String: (
          of: _activityOf(row).key,
          recorded: timeOf(row['recorded_ms'])!,
          seen: row['seen'] == 1,
        ),
    };
    // What each provider has, with the start it has there.
    final atProviders = <String, List<(Workout, DateTime)>>{};
    for (final row in await transaction.rawQuery(
      'SELECT copies.place, copies.recorded_ms AS recorded_there, '
      '${[for (final column in listed) 'activities.$column'].join(', ')} FROM copies '
      'JOIN activities ON activities.source = copies.source AND activities.id = copies.id '
      "WHERE copies.how <> '${HowThere.refused.name}' AND copies.place <> '$_source'",
    )) {
      atProviders.putIfAbsent(row['place']! as String, () => []).add((
        fromRow(row),
        timeOf(row['recorded_there'])!,
      ));
    }
    // What is removed below, and which activity then stands for it, if any.
    final removed = <String, String?>{};
    String? standing(String id) {
      String? now = id;
      while (now != null && removed.containsKey(now)) {
        now = removed[now];
      }
      return now;
    }

    // The new ones that do.
    final takingOver = <String>{};
    final elsewhere = <String, Map<String, Object?>>{};
    final gone = <Map<String, Object?>>[];
    if (found.isNotEmpty) {
      for (final row in await transaction.query(
        'activities',
        columns: const [
          ...listed,
          'recorded_ms',
          'mac_key',
          'is_new',
          'seen',
          'from_mac',
        ],
        // Not by the start, which can have been edited on the Mac.
        where: 'source <> ? OR in_health = 1 AND recorded_ms >= ? AND recorded_ms < ?',
        whereArgs: [_source, ..._range(from, to)],
      )) {
        final activity = fromRow(row);
        if (row['source'] != _source) {
          others.add((activity, row));
          elsewhere[activity.id] = row;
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
      ];
      // One that another activity stands for only counts if that one goes, too.
      final added = [
        for (final activity in found)
          if (!known.contains(activity.id) &&
              !deletedOnMac.contains(activity.id) &&
              (copies[activity.id] == null ||
                  goneIds.contains(copies[activity.id]!.of)))
            activity,
      ];
      void replace(Workout activity, String by) {
        moveCopies(batch, activity.id, by);
        removed[activity.id] = by;
      }

      for (final row in gone) {
        final activity = fromRow(row);
        final onMac = _onMac(row);
        final next =
            added
                .where((other) => copies[other.id]?.of == activity.id)
                .firstOrNull ??
            added.where((other) => sameRecording(activity, other)).firstOrNull;
        final copy =
            left
                .where(
                  (other) => onMac != null && other.$2 != null
                      ? onMac == other.$2
                      : sameRecording(activity, other.$1),
                )
                .firstOrNull
                ?.$1 ??
            next;
        // It was written again with other values.
        final rewritten = added
            .where((other) => startsLikeFile(other.start, activity.start))
            .firstOrNull;
        if (copy != null) {
          batch.delete(
            'activities',
            where: isId,
            whereArgs: idArgs(activity.id),
          );
          replace(activity, copy.id);
          if (identical(copy, next)) takingOver.add(copy.id);
        } else if (row['seen'] == 0) {
          batch.update(
            'activities',
            const {'in_health': 0},
            where: isId,
            whereArgs: idArgs(activity.id),
          );
        } else {
          if (rewritten != null) {
            replace(activity, rewritten.id);
            takingOver.add(rewritten.id);
          } else {
            removed[activity.id] = null;
          }
          // Also if it was rewritten: the values are too different for the Mac to see that it is the
          // same.
          delete(batch, row, byMac: false);
        }
      }
    }
    // The activities that stand for a new one.
    final copied = <String>{};
    for (final activity in found) {
      if (deletedOnMac.contains(activity.id)) continue;
      final isKnown = known.contains(activity.id);
      final isRicher = richer.contains(activity.id);
      final takesOver = takingOver.contains(activity.id);
      // Also if the one that stood for it was deleted.
      if (copies[activity.id] case final copy?
          when !isKnown && !isRicher && !takesOver) {
        if (!copy.seen) {
          batch.update(
            'copies',
            const {'seen': 1},
            where: 'place = ? AND place_id = ?',
            whereArgs: idArgs(activity.id),
          );
        }
        continue;
      }
      final copy = isKnown
          ? null
          : others
                .where((other) => sameRecording(other.$1, activity))
                .firstOrNull;
      final standsAlready = isKnown || isRicher || takesOver
          ? null
          : _writtenFrom(
                  activity,
                  atProviders[providerApps[activity.sourceId]] ?? const [],
                  standing,
                ) ??
                (copy != null && copy.$2['from_mac'] == 0 ? copy.$1.id : null);
      if (standsAlready != null) {
        copied.add(standsAlready);
        addCopy(
          batch,
          activity.origin,
          of: standsAlready,
          recorded: activity.start,
          how: HowThere.there,
          app: activity.sourceId,
        );
        continue;
      }
      // The Mac need not have one of a provider.
      final isOnMac = copy != null && copy.$2['from_mac'] == 1;
      if (copy != null) {
        others.remove(copy);
        batch.delete('activities', where: isId, whereArgs: idArgs(copy.$1.id));
        moveCopies(batch, copy.$1.id, activity.id);
        removed[copy.$1.id] = activity.id;
      }
      if (copies.containsKey(activity.id)) {
        batch.delete(
          'copies',
          where: 'place = ? AND place_id = ?',
          whereArgs: idArgs(activity.id),
        );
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
          copy?.$2['is_new'] ?? state[marksNew] ?? 0,
          activity.start.millisecondsSinceEpoch,
          // Not now: after a new installation it would seem newer than what the Mac has.
          seconds(activity.end),
          isOnMac ? MacState.there.name : null,
          isOnMac ? copy.$1.id : null,
          seconds(now()),
        ],
      );
    }
    // What is gone there is no copy any more.
    if (found.isNotEmpty) {
      bool isGone(String id, DateTime recorded) =>
          !ids.contains(id) &&
          !recorded.isBefore(from) &&
          recorded.isBefore(to);
      for (final MapEntry(key: id, value: (:of, :recorded, :seen))
          in copies.entries) {
        if (!isGone(id, recorded)) continue;
        batch.delete(
          'copies',
          where: 'place = ? AND place_id = ?',
          whereArgs: [_source, id],
        );
        // The recording is only gone with its last copy there.
        final row = elsewhere[of];
        if (!seen ||
            row == null ||
            removed.containsKey(of) ||
            copied.contains(of) ||
            copies.entries.any(
              (other) =>
                  other.value.of == of &&
                  !isGone(other.key, other.value.recorded),
            ) ||
            // Written again with other values.
            found.any((other) => startsLikeFile(other.start, recorded))) {
          continue;
        }
        delete(batch, row, byMac: false);
        removed[of] = null;
      }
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

  /// The one of [there], what a provider has, that its app wrote to Apple Health as [written]; null
  /// if there is none. [standing] says which activity stands for it now.
  static String? _writtenFrom(
    Workout written,
    List<(Workout, DateTime)> there,
    String? Function(String id) standing,
  ) {
    for (final isIt in <bool Function(Workout, DateTime)>[
      (_, start) => startsLikeFile(start, written.start),
      (activity, _) => sameRecording(activity, written),
    ]) {
      for (final (activity, start) in there) {
        if (!isIt(activity, start)) continue;
        if (standing(activity.id) case final id?) return id;
      }
    }
    return null;
  }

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
      ..delete('activity_gear', where: isId, whereArgs: idArgs(activity.id))
      ..delete('activity_captions', where: isId, whereArgs: idArgs(activity.id))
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
        final row = await _withDetails(transaction, id);
        if (row == null) return null;
        final summary = summaryOf(_detailed(row));
        if (isFinal || row['route'] != null && row['heart_rate'] != null) {
          await transaction.insert('summaries', {
            'source': row['source'],
            'id': row['id'],
            'summary': summary.toJson(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        return summary;
      });

  static Future<Map<String, Object?>?> _withDetails(
    DatabaseExecutor database,
    String id,
  ) async => (await database.query(
    'activities',
    columns: const [...listed, 'route', 'heart_rate'],
    where: isId,
    whereArgs: idArgs(id),
  )).firstOrNull;

  /// The activity in a row of [_withDetails], with what is stored of its route and heart rate.
  static Workout _detailed(Map<String, Object?> row) {
    final (route, beats) = (row['route'], row['heart_rate']);
    return fromRow(row).withDetails(
      route is String ? _routeOf(_pointsOf(route)) : const [],
      beats is String ? _beatsOf(_pointsOf(beats)) : const [],
    );
  }

  /// The peak EPOCs that are stored, by the id of their activity.
  Future<Map<String, StoredPeakEpoc>> peakEpocs() async => {
    for (final row in await (await database).query('peak_epocs'))
      Origin(row['source']! as String, row['id']! as String).key: (
        resting: row['resting']! as int,
        maximum: row['maximum']! as int,
        peak: row['peak'] as double?,
      ),
  };

  /// Calculates the peak EPOC of an activity from what is stored of it, and keeps it; null without
  /// any heart rate, or if the activity was removed meanwhile.
  Future<double?> calculatePeakEpoc(String id, HeartRateBasis basis) async =>
      (await database).transaction((transaction) async {
        final row = await _withDetails(transaction, id);
        if (row == null) return null;
        final peak = Recording.of(_detailed(row)).peakEpoc(basis);
        await transaction.insert('peak_epocs', {
          'source': row['source'],
          'id': row['id'],
          'resting': basis.resting,
          'maximum': basis.maximum,
          'peak': peak,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        return peak;
      });

  static String heartRateJson(List<HeartRatePoint> points) => jsonEncode([
    for (final point in points) [point.time.millisecondsSinceEpoch, point.bpm],
  ]);

  /// The day as it is stored: `2030-05-20`.
  static String dayKey(DateTime day) => day.toIso8601String().substring(0, 10);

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
        first == null ? '' : dayKey(first),
        end == null ? 'z' : dayKey(end),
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
          ? ('day >= ?', [dayKey(from)])
          : ('day >= ? AND day < ?', [dayKey(from), dayKey(to)]);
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
          [dayKey(day), value],
        );
      }
      if (readAt == null) continue;
      if (kind == HealthKind.steps) {
        batch
          ..update(
            'day_courses',
            const {'hours': null},
            where: 'day >= ?',
            whereArgs: [dayKey(from)],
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
          whereArgs: [dayKey(DateTime(from.year, from.month, from.day - 1))],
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
      whereArgs: [dayKey(first), dayKey(last)],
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
    [dayKey(day), jsonEncode(json)],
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
