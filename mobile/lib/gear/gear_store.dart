import 'package:sqflite/sqflite.dart';

import '../health/health_store.dart';
import '../health/model.dart';
import '../mac/entry_store.dart';
import '../mac/mac_link.dart';
import '../mac/mac_store.dart';
import 'gear.dart';

/// What was chosen for an activity: the ID of the shoes or the bike, null for none, and when, in Unix
/// seconds.
typedef GearChoice = ({String? gear, int changed});

/// Keeps in the database of the [HealthStore] which shoes or bike each activity was done with. The
/// shoes and bikes themselves are entries, see [EntryStore].
class GearStore {
  GearStore(this._health);

  final HealthStore _health;

  Future<Database> get _database => _health.database;

  static String _keyOf(Map<String, Object?> row) =>
      Origin(row['source']! as String, row['id']! as String).key;

  /// The choices by the id of the activity.
  Future<Map<String, GearChoice>> choices() async =>
      (await _database).transaction(_choices);

  /// One whose shoes or bike were deleted, or are not for the sport the activity has now, is dropped
  /// for good. That is no choice of the user, so its time stays: the Mac does the same.
  static Future<Map<String, GearChoice>> _choices(
    Transaction transaction,
  ) async {
    final choices = <String, GearChoice>{};
    for (final row in await transaction.rawQuery(
      'SELECT activity_gear.source, activity_gear.id, gear, activity_gear.changed_s, sport, '
      'entries.kind FROM activity_gear '
      'JOIN activities ON activities.source = activity_gear.source '
      'AND activities.id = activity_gear.id '
      'LEFT JOIN entries ON entries.id = gear AND entries.kind IN (?, ?)',
      [for (final kind in GearKind.values) kind.entries.name],
    )) {
      final activity = _keyOf(row);
      var gear = row['gear'] as String?;
      final kind = GearKind.of(row['sport']! as String);
      if (gear != null && row['kind'] != kind.entries.name) {
        gear = null;
        await transaction.update(
          'activity_gear',
          const {'gear': null},
          where: HealthStore.isId,
          whereArgs: HealthStore.idArgs(activity),
        );
      }
      choices[activity] = (gear: gear, changed: row['changed_s']! as int);
    }
    return choices;
  }

  static Future<void> _set(
    Transaction transaction,
    String activity,
    GearChoice choice,
  ) {
    final [source, id] = HealthStore.idArgs(activity);
    return transaction.insert('activity_gear', {
      'source': source,
      'id': id,
      'gear': choice.gear,
      'changed_s': choice.changed,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// The user says that the [activity] was done with this [gear]. That is later than the choice
  /// before, whatever the clock says.
  Future<void> choose(String activity, String? gear) async =>
      (await _database).transaction((transaction) async {
        final before = (await _choices(transaction))[activity];
        if (before?.gear == gear) return;
        final now = HealthStore.seconds(_health.now());
        await _set(transaction, activity, (
          gear: gear,
          changed: before != null && before.changed >= now
              ? before.changed + 1
              : now,
        ));
      });

  /// Takes over what counts of the Mac and returns what it has to be told: the last choice wins, that
  /// of the Mac if both are equally late. One for an activity that only one of them has waits there.
  Future<List<MacGearChoice>> match(
    List<MacGearChoice> mac,
  ) async => (await _database).transaction((transaction) async {
    final own = await _choices(transaction);
    // Under which key the Mac has each activity, null if it does not.
    final onMac = <String, String?>{
      for (final row in await transaction.query(
        'activities',
        columns: const ['source', 'id', 'mac_key', 'mac_state'],
      ))
        _keyOf(row): row['mac_state'] == MacState.there.name
            ? row['mac_key'] as String? ?? _keyOf(row)
            : null,
    };
    final onBoth = <String, MacGearChoice>{};
    for (final theirs in mac) {
      final key = theirs.origin.key;
      final activity = onMac.containsKey(key)
          ? key
          : await MacStore.activityOf(transaction, key);
      if (activity == null) continue;
      // The Mac can have two of what is one here: then not that of the copy.
      if (key == onMac[activity] || !onBoth.containsKey(activity)) {
        onBoth[activity] = theirs;
      }
    }
    final toTell = <MacGearChoice>[];
    for (final MapEntry(key: activity, value: theirs) in onBoth.entries) {
      final mine = own[activity];
      if (mine != null && mine.changed > theirs.changed) {
        toTell.add((
          origin: theirs.origin,
          gear: mine.gear,
          changed: mine.changed,
        ));
      } else {
        await _set(transaction, activity, (
          gear: theirs.gear,
          changed: theirs.changed,
        ));
      }
    }
    for (final MapEntry(key: activity, value: (:gear, :changed))
        in own.entries) {
      if (onBoth.containsKey(activity)) continue;
      if (onMac[activity] case final there?) {
        toTell.add((origin: Origin.of(there), gear: gear, changed: changed));
      }
    }
    return toTell;
  });
}
