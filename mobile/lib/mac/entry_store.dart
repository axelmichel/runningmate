import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../health/health_store.dart';

/// What is kept on both devices and exchanged by the same rules (ADR-0015), in the order in which
/// it is exchanged: gear, goals, training. What refers to something else comes after it.
enum EntryKind {
  shoes(_isSameGear),
  bikes(_isSameGear),
  goals(_isSameGoal),
  plans(_isSamePlan),
  sessions(_isSameSession);

  const EntryKind(this.isSame);

  /// Whether two entries made apart from each other are the same one, by their values.
  final bool Function(Map<String, dynamic> one, Map<String, dynamic> other)
  isSame;

  /// What refers to entries of this kind, and in which field of its value it has their ID.
  (EntryKind, String)? get _referredBy => switch (this) {
    goals => (plans, 'goal'),
    plans => (sessions, 'plan'),
    _ => null,
  };
}

bool _areSame(
  Map<String, dynamic> one,
  Map<String, dynamic> other,
  List<String> fields,
) => fields.every(
  (field) => switch ((one[field], other[field])) {
    (final List<dynamic> one, final List<dynamic> other) => listEquals(
      one,
      other,
    ),
    (final one, final other) => one == other,
  },
);

bool _isSamePlan(Map<String, dynamic> one, Map<String, dynamic> other) =>
    _areSame(one, other, const [
      'name',
      'target',
      'distance',
      'targetTime',
      'start',
      'weeks',
      'days',
      'longDay',
    ]);

/// The plans are matched before, so they have the same ID by now.
bool _isSameSession(Map<String, dynamic> one, Map<String, dynamic> other) =>
    _areSame(one, other, const ['plan', 'date', 'kind']);

bool _isSameGoal(Map<String, dynamic> one, Map<String, dynamic> other) {
  Map<String, Object?> spec(Map<String, dynamic> goal) => {
    for (final MapEntry(:key, :value) in (goal['spec'] as Map).entries)
      key as String: ?value,
  };
  return const [
        'name',
        'view',
        'start',
        'end',
      ].every((field) => one[field] == other[field]) &&
      mapEquals(spec(one), spec(other));
}

bool _isSameGear(Map<String, dynamic> one, Map<String, dynamic> other) =>
    switch ((one['name'], other['name'])) {
      (final String one, final String other) => one.trim() == other.trim(),
      _ => false,
    };

/// Something that is kept on both. [value] is what the user set, also if this version of the app
/// does not know its kind; [changed] the last change in Unix seconds.
typedef Entry = ({String id, int changed, Map<String, dynamic> value});

/// Something new under an ID of [EntryStore.newId].
typedef NewEntry = (EntryKind kind, String id, Map<String, dynamic> value);

/// All the Mac has of a kind, and the IDs of what was deleted.
typedef MacEntries = ({List<Entry> entries, List<String> deleted});

/// Keeps the entries in the database of the [HealthStore], with those that were deleted: they must
/// not come back from the Mac.
class EntryStore {
  EntryStore(this._health);

  final HealthStore _health;

  Future<Database> get _database => _health.database;

  static const _isEntry = 'kind = ? AND id = ?';

  /// In the state: there if the Mac of the last exchange knew this kind.
  static String matched(EntryKind kind) => 'mac_entries_${kind.name}';

  /// In the state: how often something was changed here since all of it was last on the Mac, too. At
  /// least 1 as long as an exchange found something the Mac did not take yet.
  static String _untold(EntryKind kind) => 'mac_untold_${kind.name}';

  /// Changes something as the user says, in one go with the note that the Mac has to be told.
  Future<void> _edit(
    Set<EntryKind> kinds,
    Future<void> Function(Transaction transaction) change,
  ) async => (await _database).transaction((transaction) async {
    await change(transaction);
    final state = await HealthStore.stateOf(transaction);
    for (final kind in kinds) {
      await HealthStore.setState(
        transaction,
        _untold(kind),
        (state[_untold(kind)] ?? 0) + 1,
      );
    }
  });

  /// The changes the Mac was not told of; 0 for none. To be handed to [setTold].
  Future<int> untold(EntryKind kind) async =>
      (await HealthStore.stateOf(await _database))[_untold(kind)] ?? 0;

  /// The Mac has everything up to these [untold] changes. What was changed since then stays.
  Future<void> setTold(EntryKind kind, int untold) async =>
      (await _database).delete(
        'state',
        where: 'name = ? AND value = ?',
        whereArgs: [_untold(kind), untold],
      );

  static Future<List<Entry>> _read(
    DatabaseExecutor database,
    EntryKind kind,
  ) async => [
    for (final row in await database.query(
      'entries',
      where: 'kind = ?',
      whereArgs: [kind.name],
      orderBy: 'rowid',
    ))
      (
        id: row['id']! as String,
        changed: row['changed_s']! as int,
        value: jsonDecode(row['value']! as String) as Map<String, dynamic>,
      ),
  ];

  /// In the order in which they came here.
  Future<List<Entry>> all(EntryKind kind) async => _read(await _database, kind);

  static Map<String, Object> _row(EntryKind kind, Entry entry) => {
    'kind': kind.name,
    'id': entry.id,
    'changed_s': entry.changed,
    'value': jsonEncode(entry.value),
  };

  static String newId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  /// Stores something new and returns its ID.
  Future<String> add(EntryKind kind, Map<String, dynamic> value) async {
    final id = newId();
    await addAll([(kind, id, value)]);
    return id;
  }

  /// Stores all of it or, if that fails, nothing.
  Future<void> addAll(List<NewEntry> entries) {
    final changed = HealthStore.seconds(_health.now());
    return _edit({for (final (kind, _, _) in entries) kind}, (
      transaction,
    ) async {
      final batch = transaction.batch();
      for (final (kind, id, value) in entries) {
        batch.insert(
          'entries',
          _row(kind, (id: id, changed: changed, value: value)),
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Stores another [value], if the entry is still there. The change is later than the one before,
  /// whatever the clock says: it was made knowing that one.
  Future<void> change(EntryKind kind, String id, Map<String, dynamic> value) =>
      _edit({kind}, (transaction) => _change(transaction, kind, id, value));

  /// Stores other values for some fields of an entry, if it is still there. The others stay as they
  /// are now, also those the Mac changed since the entry was shown. The change is as late as with
  /// [change]. If it is not [byUser], it is only just later than the one before: what the Mac changed
  /// since then wins.
  Future<void> changeFields(
    EntryKind kind,
    String id,
    Map<String, Object?> fields, {
    bool byUser = true,
  }) => _edit({kind}, (transaction) async {
    for (final entry in await _read(transaction, kind)) {
      if (entry.id != id) continue;
      await _change(transaction, kind, id, {
        ...entry.value,
        ...fields,
      }, byUser: byUser);
    }
  });

  Future<void> _change(
    Transaction transaction,
    EntryKind kind,
    String id,
    Map<String, dynamic> value, {
    bool byUser = true,
  }) {
    final json = jsonEncode(value);
    return transaction.rawUpdate(
      'UPDATE entries SET changed_s = MAX(?, changed_s + 1), value = ? '
      'WHERE $_isEntry AND value <> ?',
      [
        byUser ? HealthStore.seconds(_health.now()) : 0,
        json,
        kind.name,
        id,
        json,
      ],
    );
  }

  /// Puts what [next] makes in the place of the entries for which [isGone], all of it or, if that
  /// fails, nothing. [next] gets those that stay.
  Future<void> replace(
    EntryKind kind, {
    required bool Function(Entry entry) isGone,
    required List<Map<String, dynamic>> Function(List<Entry> left) next,
  }) => _edit({kind}, (transaction) async {
    final batch = transaction.batch();
    final left = <Entry>[];
    for (final entry in await _read(transaction, kind)) {
      isGone(entry) ? _delete(batch, kind, entry.id) : left.add(entry);
    }
    final changed = HealthStore.seconds(_health.now());
    for (final value in next(left)) {
      batch.insert(
        'entries',
        _row(kind, (id: newId(), changed: changed, value: value)),
      );
    }
    await batch.commit(noResult: true);
  });

  /// Deletes an entry; a plan takes its sessions along.
  Future<void> delete(EntryKind kind, String id) =>
      _edit({kind}, (transaction) async {
        final batch = transaction.batch();
        _delete(batch, kind, id);
        await _deleteSessions(transaction, batch, kind, {id});
        await batch.commit(noResult: true);
      });

  /// Deletes the sessions of the [plans], if they are some. The Mac does the same, also with those
  /// it has alone.
  static Future<void> _deleteSessions(
    DatabaseExecutor database,
    Batch batch,
    EntryKind kind,
    Set<String> plans,
  ) async {
    if (kind != EntryKind.plans || plans.isEmpty) return;
    for (final session in await _read(database, EntryKind.sessions)) {
      if (plans.contains(session.value['plan'])) {
        _delete(batch, EntryKind.sessions, session.id);
      }
    }
  }

  static void _delete(Batch batch, EntryKind kind, String id) => batch
    ..delete('entries', where: _isEntry, whereArgs: [kind.name, id])
    ..insert('deleted_entries', {
      'kind': kind.name,
      'id': id,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);

  static Future<Set<String>> _deleted(
    DatabaseExecutor database,
    EntryKind kind,
  ) async => {
    for (final row in await database.query(
      'deleted_entries',
      where: 'kind = ?',
      whereArgs: [kind.name],
    ))
      row['id']! as String,
  };

  /// Whether the entries were matched with the Mac in the last exchange. Not so if its app was too
  /// old for that.
  Future<bool> isMatched(EntryKind kind) async =>
      (await HealthStore.stateOf(await _database)).containsKey(matched(kind));

  /// The app on the Mac is too old to know them.
  Future<void> setUnmatched(EntryKind kind) async => (await _database).delete(
    'state',
    where: 'name = ?',
    whereArgs: [matched(kind)],
  );

  /// Takes over what counts of the Mac and returns what it has to be told: the last change wins,
  /// that of the Mac if both are equally late, and deleting beats changing. If nothing was
  /// changed here, what it has to be told is marked as one change: another Mac can lack it.
  Future<({List<Entry> changed, List<String> deleted, bool isMarked})> match(
    EntryKind kind,
    MacEntries mac,
  ) async => (await _database).transaction((transaction) async {
    final own = {
      for (final entry in await _read(transaction, kind)) entry.id: entry,
    };
    final deleted = await _deleted(transaction, kind);
    final onMac = {for (final entry in mac.entries) entry.id: entry};
    final batch = transaction.batch();

    for (final id in mac.deleted) {
      own.remove(id);
      _delete(batch, kind, id);
    }
    await _deleteSessions(transaction, batch, kind, mac.deleted.toSet());

    final renamed = <String, String>{};
    for (final theirs in mac.entries) {
      if (own.containsKey(theirs.id) || deleted.contains(theirs.id)) continue;
      // Set on both by hand, or the Mac has it from a backup without its ID.
      final same = own.values
          .where(
            (entry) =>
                !onMac.containsKey(entry.id) &&
                kind.isSame(entry.value, theirs.value),
          )
          .firstOrNull;
      if (same == null) continue;
      own.remove(same.id);
      renamed[same.id] = theirs.id;
      own[theirs.id] = (
        id: theirs.id,
        changed: same.changed,
        value: same.value,
      );
      batch.update(
        'entries',
        {'id': theirs.id},
        where: _isEntry,
        whereArgs: [kind.name, same.id],
      );
      // The activities done with it, if it is a pair of shoes or a bike.
      batch.update(
        'activity_gear',
        {'gear': theirs.id},
        where: 'gear = ?',
        whereArgs: [same.id],
      );
    }
    if (kind._referredBy case (final other, final field)
        when renamed.isNotEmpty) {
      for (final entry in await _read(transaction, other)) {
        final id = renamed[entry.value[field]];
        if (id == null) continue;
        // No change by the user, so its time stays.
        batch.update(
          'entries',
          {
            'value': jsonEncode({...entry.value, field: id}),
          },
          where: _isEntry,
          whereArgs: [other.name, entry.id],
        );
      }
    }

    for (final theirs in mac.entries) {
      if (deleted.contains(theirs.id)) continue;
      final entry = own[theirs.id];
      if (entry == null) {
        batch.insert('entries', _row(kind, theirs));
      } else if (theirs.changed >= entry.changed) {
        own.remove(theirs.id);
        batch.update(
          'entries',
          _row(kind, theirs),
          where: _isEntry,
          whereArgs: [kind.name, theirs.id],
        );
      }
    }
    await batch.commit(noResult: true);
    await HealthStore.setState(transaction, matched(kind), 1);
    // What is left is later than on the Mac, or not there.
    final changed = own.values.toList();
    final toDelete = deleted.difference(mac.deleted.toSet()).toList();
    final isMarked =
        (changed.isNotEmpty || toDelete.isNotEmpty) &&
        !(await HealthStore.stateOf(transaction)).containsKey(_untold(kind));
    if (isMarked) await HealthStore.setState(transaction, _untold(kind), 1);
    return (changed: changed, deleted: toDelete, isMarked: isMarked);
  });
}
