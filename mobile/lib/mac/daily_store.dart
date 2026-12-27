import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../health/health_store.dart';
import '../health/model.dart';

/// Whether the user lets the paired Mac have the daily values, and which of them it was sent, in the
/// database of the [HealthStore]. `MacStore.forget` forgets all of it with the Mac.
class DailyStore {
  DailyStore(this._health);

  final HealthStore _health;

  Future<Database> get _database => _health.database;

  /// In the state: there if they are to be sent, and if those on the Mac are to be deleted.
  static const isOn = 'mac_daily';
  static const isToDelete = 'mac_daily_delete';

  static const table = 'sent_days';

  Future<({bool isOn, bool isToDelete, bool mayBeThere})> state() async {
    final database = await _database;
    final state = await HealthStore.stateOf(database);
    return (
      isOn: state.containsKey(isOn),
      isToDelete: state.containsKey(isToDelete),
      mayBeThere: (await database.query(table, limit: 1)).isNotEmpty,
    );
  }

  /// Turned on, all of them are sent again: they can have been deleted on the Mac.
  Future<void> setOn(bool on) async =>
      (await _database).transaction((transaction) async {
        if (on) {
          await HealthStore.setState(transaction, isOn, 1);
          await transaction.update(table, const {'sent': ''});
        } else {
          await _unset(transaction, isOn);
        }
      });

  Future<void> setToDelete() async =>
      HealthStore.setState(await _database, isToDelete, 1);

  /// The Mac has none any more.
  Future<void> setNoneThere() async =>
      (await _database).transaction((transaction) async {
        await transaction.delete(table);
        await _unset(transaction, isToDelete);
      });

  static Future<void> _unset(Transaction transaction, String name) =>
      transaction.delete('state', where: 'name = ?', whereArgs: [name]);

  /// The days that were sent, and as what.
  Future<Map<DateTime, String>> sent() async => {
    for (final row in await (await _database).query(table))
      DateTime.parse(row['day']! as String): row['sent']! as String,
  };

  /// What is sent of [days]: empty before that, and as [asSent] once the Mac has them.
  Future<void> setSent(Map<DateTime, String> days) async {
    final batch = (await _database).batch();
    for (final MapEntry(key: day, value: sent) in days.entries) {
      batch.insert(table, {
        'day': HealthStore.dayKey(day),
        'sent': sent,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  /// By this the days that changed are told. [training] is when the steps were training, null if
  /// that was not told.
  static String asSent(DailyValues day, List<TimeRange>? training) =>
      jsonEncode([
        day.steps,
        day.sleep?.inMilliseconds,
        day.restingHeartRate,
        day.hrvMs,
        day.weightKg,
        day.vo2max,
        training == null
            ? null
            : [
                for (final (:from, :to) in training)
                  [HealthStore.seconds(from), HealthStore.seconds(to)],
              ],
      ]);
}
