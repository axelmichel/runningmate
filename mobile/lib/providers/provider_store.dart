import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../health/health_store.dart';
import '../health/model.dart';
import '../health/same_recording.dart';
import '../health/values.dart';
import '../mac/tcx.dart';
import 'provider_service.dart';

/// The sports one can pick for a provider. Activities of others are not transferred.
const pickableSports = [
  SportFamily.running,
  SportFamily.cycling,
  SportFamily.walking,
];

/// What is transferred with a provider.
class TransferSettings {
  const TransferSettings({
    this.imports = true,
    this.exports = false,
    this.sports = const {SportFamily.running, SportFamily.cycling},
    required this.since,
  });

  /// As the design begins, but without export.
  factory TransferSettings.initial(DateTime now) =>
      TransferSettings(since: DateTime(now.year, now.month, now.day - 30));

  final bool imports;
  final bool exports;
  final Set<SportFamily> sports;

  /// Local midnight of the first day.
  final DateTime since;

  TransferSettings copyWith({
    bool? imports,
    bool? exports,
    Set<SportFamily>? sports,
    DateTime? since,
  }) => TransferSettings(
    imports: imports ?? this.imports,
    exports: exports ?? this.exports,
    sports: sports ?? this.sports,
    since: since ?? this.since,
  );

  /// Whether an activity is to be transferred at all, in either direction.
  bool includes(String sport, DateTime start) =>
      sports.contains(sportFamily(sport)) && !start.isBefore(since);
}

/// How a provider was set up. [listedAt] is up to when everything since the first day was
/// exchanged, null if that has to be begun anew; [syncedAt] is the last complete exchange.
typedef ProviderRow = ({
  TransferSettings settings,
  DateTime? listedAt,
  DateTime? syncedAt,
});

/// The activities here that can be the same recording as one of a provider. [others] are independent
/// recordings; [fromItsApp] were written to Apple Health by the provider's own app.
typedef Matches = ({List<Match> others, List<Match> fromItsApp});

/// [isFixed] if the Mac has this very version, so that another one would not take its place there.
typedef Match = ({Workout activity, bool isFixed});

/// What the exchange with the providers keeps in the database of the [HealthStore]: how each was set
/// up, and what each has of the activities (the table `copies`).
class ProviderStore {
  ProviderStore(this._health);

  final HealthStore _health;

  Future<Database> get _database => _health.database;

  static const _keepsAllInSync = 'keeps_all_in_sync';

  /// Kept on this iPhone alone; off until the user turns it on.
  Future<bool> keepsAllInSync() async =>
      (await HealthStore.stateOf(await _database))[_keepsAllInSync] == 1;

  Future<void> setKeepsAllInSync(bool keeps) async =>
      HealthStore.setState(await _database, _keepsAllInSync, keeps ? 1 : 0);

  Future<Map<String, ProviderRow>> all() async => {
    for (final row in await (await _database).query('providers'))
      row['id']! as String: (
        settings: TransferSettings(
          imports: row['imports'] == 1,
          exports: row['exports'] == 1,
          sports: {
            for (final name in jsonDecode(row['sports']! as String) as List)
              SportFamily.values.byName(name as String),
          },
          since: HealthStore.timeOf(row['since_ms'])!,
        ),
        listedAt: HealthStore.timeOf(row['listed_ms']),
        syncedAt: HealthStore.timeOf(row['synced_ms']),
      ),
  };

  Future<void> save(String provider, ProviderRow row) async =>
      (await _database).insert('providers', {
        'id': provider,
        'imports': row.settings.imports ? 1 : 0,
        'exports': row.settings.exports ? 1 : 0,
        'sports': jsonEncode([
          for (final sport in row.settings.sports) sport.name,
        ]),
        'since_ms': row.settings.since.millisecondsSinceEpoch,
        'listed_ms': row.listedAt?.millisecondsSinceEpoch,
        'synced_ms': row.syncedAt?.millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Forgets how the provider was set up. The activities stay, and so does what it has of them: they
  /// must not come twice after the next login.
  Future<void> forget(String provider) async => (await _database).delete(
    'providers',
    where: 'id = ?',
    whereArgs: [provider],
  );

  static DateTime _recorded(Map<String, Object?> row) =>
      HealthStore.timeOf(row['recorded_ms'])!;

  /// What can be the same recording as [remote], those that start closest to it first. Null if there
  /// is nothing to do with it: it is known already, or it was deleted. One that is only known from
  /// when it could not be imported is still to be compared. [apps] are the bundle identifiers of the
  /// provider's own apps.
  Future<Matches?> matches(
    String provider,
    RemoteActivity remote, {
    required Set<String> apps,
  }) async => (await _database).transaction(
    (transaction) => _matches(transaction, provider, remote, apps),
  );

  static Future<Matches?> _matches(
    Transaction transaction,
    String provider,
    RemoteActivity remote,
    Set<String> apps,
  ) async {
    final origin = Origin(provider, remote.id);
    final linked = await _notCompared(transaction, origin);
    if (linked == null && await _isKnown(transaction, origin)) return null;
    bool isSameFile(Map<String, Object?> row) =>
        startsLikeFile(_recorded(row), remote.start);
    // One that was uploaded and whose ID was not told.
    for (final row in await transaction.query(
      'copies',
      where: "place = ? AND place_id = '' AND how = ?",
      whereArgs: [provider, HowThere.uploaded.name],
    )) {
      if (!isSameFile(row)) continue;
      await transaction.update(
        'copies',
        {'place_id': remote.id},
        where: "place = ? AND place_id = '' AND ${HealthStore.isId}",
        whereArgs: [provider, row['source'], row['id']],
      );
      return null;
    }
    final activity = remote.from(provider);
    final others = <Match>[];
    final fromItsApp = <Match>[];
    const near = Duration(days: 1);
    for (final row in await transaction.query(
      'activities',
      columns: const [...HealthStore.listed, 'from_mac'],
      where: 'start_ms BETWEEN ? AND ? OR ${HealthStore.isId}',
      whereArgs: [
        remote.start.subtract(near).millisecondsSinceEpoch,
        remote.start.add(near).millisecondsSinceEpoch,
        linked?.source ?? '',
        linked?.id ?? '',
      ],
    )) {
      final other = HealthStore.fromRow(row);
      final isFromItsApp = apps.contains(other.sourceId);
      final isSame =
          other.id == linked?.key ||
          sameRecording(other, activity) ||
          isFromItsApp && startsLikeFile(other.start, remote.start);
      if (!isSame) continue;
      (isFromItsApp ? fromItsApp : others).add((
        activity: other,
        isFixed: row['from_mac'] == 1 || other.mac?.state == MacState.there,
      ));
    }
    Duration apart(Match match) => match.activity.id == linked?.key
        ? Duration.zero
        : match.activity.start.difference(remote.start).abs();
    for (final found in [others, fromItsApp]) {
      found.sort((a, b) => apart(a).compareTo(apart(b)));
    }
    // Its app has written the file itself. One that starts minutes away is another lap then.
    if (fromItsApp.any(
      (match) => startsLikeFile(match.activity.start, remote.start),
    )) {
      fromItsApp.removeWhere(
        (match) =>
            match.activity.id != linked?.key &&
            !startsLikeFile(match.activity.start, remote.start),
      );
    }
    if (others.isEmpty && fromItsApp.isEmpty) {
      final deleted = await transaction.query('deleted');
      if (deleted.any(isSameFile)) return null;
    }
    return (others: others, fromItsApp: fromItsApp);
  }

  /// The activity that stands for [origin] from when that could not be imported. Null if there is
  /// none, also if it was deleted since.
  static Future<Origin?> _notCompared(
    Transaction transaction,
    Origin origin,
  ) async =>
      (await transaction.query(
        'copies',
        columns: const ['id'],
        where: 'place = ? AND place_id = ? AND compared = 0',
        whereArgs: [origin.source, origin.id],
      )).isEmpty
      ? null
      : HealthStore.standsFor(transaction, origin);

  /// Whether the activity is here, stands for another, or was deleted.
  static Future<bool> _isKnown(Transaction transaction, Origin origin) async {
    final id = [origin.source, origin.id];
    if ((await transaction.query(
      'copies',
      where: 'place = ? AND place_id = ?',
      whereArgs: id,
    )).isNotEmpty) {
      return true;
    }
    if ((await transaction.query(
      'deleted',
      where: '${HealthStore.isId} OR mac_key = ?',
      whereArgs: [...id, origin.key],
    )).isNotEmpty) {
      return true;
    }
    // The Mac had it first.
    return (await transaction.query(
      'activities',
      columns: const ['id'],
      where: HealthStore.isId,
      whereArgs: id,
    )).isNotEmpty;
  }

  /// Whether [decided] is still what [_matches] says: while a recording is loaded or compared, Apple
  /// Health, the Mac and the user go on.
  static Future<bool> _isStill(
    Transaction transaction,
    Matches decided,
    String provider,
    RemoteActivity remote,
    Set<String> apps,
  ) async {
    final now = await _matches(transaction, provider, remote, apps);
    if (now == null) return false;
    bool isSame(List<Match> a, List<Match> b) =>
        a.length == b.length &&
        [
          for (final (i, match) in a.indexed)
            match.activity.id == b[i].activity.id &&
                match.isFixed == b[i].isFixed,
        ].every((isSame) => isSame);
    return isSame(now.others, decided.others) &&
        isSame(now.fromItsApp, decided.fromItsApp);
  }

  /// Notes that the activity [standing] is [remote] at the provider, too. [dropped] are further
  /// copies of it in Apple Health. [mayImport] is whether the one of the provider could have taken
  /// its place. Does nothing and returns false if [decided] no longer holds.
  Future<bool> link(
    String provider,
    RemoteActivity remote, {
    required Matches decided,
    required Set<String> apps,
    required bool mayImport,
    required String standing,
    required List<Workout> dropped,
  }) async => (await _database).transaction((transaction) async {
    if (!await _isStill(transaction, decided, provider, remote, apps)) {
      return false;
    }
    final batch = transaction.batch();
    _standFor(batch, standing, dropped);
    HealthStore.addCopy(
      batch,
      Origin(provider, remote.id),
      of: standing,
      recorded: remote.start,
      how: HowThere.there,
      compared: mayImport,
    );
    await batch.commit(noResult: true);
    return true;
  });

  /// Lets [standing] take the place of [dropped], other versions of it, with all these stood
  /// for.
  static void _standFor(Batch batch, String standing, List<Workout> dropped) {
    for (final other in dropped) {
      HealthStore.moveCopies(batch, other.id, standing);
      HealthStore.addCopy(
        batch,
        other.origin,
        of: standing,
        recorded: other.start,
        how: HowThere.there,
        app: other.sourceId,
      );
      final id = HealthStore.idArgs(other.id);
      batch
        // Only what Apple Health had can disappear there.
        ..rawUpdate(
          'UPDATE copies SET seen = (SELECT seen AND in_health FROM activities '
          'WHERE ${HealthStore.isId}) WHERE place = ? AND place_id = ?',
          [...id, ...id],
        )
        ..delete('activities', where: HealthStore.isId, whereArgs: id);
    }
  }

  /// Stores [remote] with its recording, in the place of [replaced]. [track] is null if it has none.
  /// It can be marked as new unless [isFirst], or it replaces one that is not. Does nothing and
  /// returns false if [decided] no longer holds.
  Future<bool> add(
    String provider,
    RemoteActivity remote,
    Track? track, {
    required Matches decided,
    required Set<String> apps,
    required List<Workout> replaced,
    required bool isFirst,
    required DateTime at,
  }) async => (await _database).transaction((transaction) async {
    final origin = Origin(provider, remote.id);
    if (!await _isStill(transaction, decided, provider, remote, apps)) {
      return false;
    }
    final state = await HealthStore.stateOf(transaction);
    var isNew = isFirst ? 0 : state[HealthStore.marksNew] ?? 0;
    if (replaced.isNotEmpty) {
      isNew = 0;
      for (final other in replaced) {
        final row = await transaction.query(
          'activities',
          columns: const ['is_new'],
          where: HealthStore.isId,
          whereArgs: HealthStore.idArgs(other.id),
        );
        if (row.firstOrNull?['is_new'] == 1) isNew = 1;
      }
    }
    final activity = remote.from(provider);
    final end = track != null && track.end.isAfter(activity.end)
        ? track.end
        : activity.end;
    final batch = transaction.batch()
      ..insert('activities', {
        'source': origin.source,
        'id': origin.id,
        'sport': activity.sport,
        'start_ms': activity.start.millisecondsSinceEpoch,
        'end_ms': end.millisecondsSinceEpoch,
        'duration_ms': activity.duration.inMilliseconds,
        'distance_m': activity.distanceMeters,
        'energy_kcal': activity.energyKcal,
        'source_id': '',
        'source_name': '',
        'is_new': isNew,
        'in_health': 0,
        'seen': 0,
        'from_mac': 0,
        'recorded_ms': remote.start.millisecondsSinceEpoch,
        // As for Apple Health: a change on the Mac is later.
        'changed_s': HealthStore.seconds(end),
        // Also if there is none: nothing is looked for in Apple Health.
        'route': HealthStore.routeJson(track?.route ?? const []),
        'heart_rate': HealthStore.heartRateJson(track?.heartRate ?? const []),
      });
    _standFor(batch, origin.key, replaced);
    HealthStore.addCopy(
      batch,
      origin,
      of: origin.key,
      recorded: remote.start,
      how: HowThere.imported,
      at: at,
    );
    await batch.commit(noResult: true);
    return true;
  });

  /// The activities the provider neither has nor refused, as far as that is known, newest first, with
  /// their copies.
  Future<List<Workout>> missingAt(String provider) async => [
    for (final activity in await _health.activities())
      if (activity.origin.source != provider &&
          activity.copies.every((copy) => copy.place != provider))
        activity,
  ]..sort((a, b) => b.start.compareTo(a.start));

  /// Whether the provider has [activity] through another version of the same recording, such as that
  /// of a second app in Apple Health. That is noted then.
  Future<bool> isThereAsAnother(String provider, Workout activity) async =>
      (await _database).transaction((transaction) async {
        const has = 'place = ? AND how <> ?';
        final args = [provider, HowThere.refused.name];
        final there = [
          for (final row in await transaction.query(
            'activities',
            columns: HealthStore.listed,
            where:
                'source = ? OR EXISTS (SELECT 1 FROM copies WHERE $has '
                'AND copies.source = activities.source AND copies.id = activities.id)',
            whereArgs: [provider, ...args],
          ))
            HealthStore.fromRow(row),
        ];
        // Also of one that was deleted here.
        final starts = [
          for (final row in await transaction.query(
            'copies',
            where: '$has AND NOT ${HealthStore.stands}',
            whereArgs: args,
          ))
            _recorded(row),
        ];
        if (!there.any((other) => sameRecording(other, activity)) &&
            !starts.any((start) => startsLikeFile(start, activity.start))) {
          return false;
        }
        final batch = transaction.batch();
        HealthStore.addCopy(
          batch,
          Origin(provider, ''),
          of: activity.id,
          recorded: activity.start,
          how: HowThere.there,
        );
        await batch.commit(noResult: true);
        return true;
      });

  /// Notes what became of the upload of [activity]. [id] is null if the provider did not tell it, or
  /// refused it.
  Future<void> setUploaded(
    String provider,
    Workout activity,
    HowThere how, {
    String? id,
    DateTime? at,
  }) async => (await _database).transaction((transaction) async {
    // The provider can take another activity of the day for this one.
    final isTaken =
        id != null &&
        (await transaction.query(
          'copies',
          where: 'place = ? AND place_id = ?',
          whereArgs: [provider, id],
        )).isNotEmpty;
    final batch = transaction.batch();
    HealthStore.addCopy(
      batch,
      Origin(provider, isTaken ? '' : id ?? ''),
      of: activity.id,
      recorded: activity.start,
      how: how,
      at: at,
    );
    await batch.commit(noResult: true);
  });
}
