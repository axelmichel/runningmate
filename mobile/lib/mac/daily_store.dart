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

  /// There if the app on the Mac was too old for them the last time, and when it last took some.
  static const isTooOld = 'mac_daily_too_old';
  static const sentAt = 'mac_daily_sent_at';

  static const table = 'sent_days';

  /// [daysSent] is how many days the Mac was sent, all exchanges together.
  Future<
    ({
      bool isOn,
      bool isToDelete,
      bool mayBeThere,
      bool isTooOld,
      DateTime? lastSentAt,
      int daysSent,
    })
  >
  state() async {
    final database = await _database;
    final state = await HealthStore.stateOf(database);
    final days = await sent();
    return (
      isOn: state.containsKey(isOn),
      isToDelete: state.containsKey(isToDelete),
      mayBeThere: days.isNotEmpty,
      isTooOld: state.containsKey(isTooOld),
      lastSentAt: HealthStore.timeOf(state[sentAt]),
      daysSent: days.values.where((sent) => sent.isNotEmpty).length,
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

  /// The Mac has none any more, or cannot have any as its app is too old.
  Future<void> setNoneThere({required bool isTooOld}) async =>
      (await _database).transaction((transaction) async {
        await transaction.delete(table);
        await _unset(transaction, isToDelete);
        await _unset(transaction, sentAt);
        await _setTooOld(transaction, isTooOld);
      });

  static Future<void> _setTooOld(Transaction transaction, bool tooOld) => tooOld
      ? HealthStore.setState(transaction, isTooOld, 1)
      : _unset(transaction, isTooOld);

  static Future<void> _unset(Transaction transaction, String name) =>
      transaction.delete('state', where: 'name = ?', whereArgs: [name]);

  /// The days that were sent, and as what.
  Future<Map<DateTime, String>> sent() async => {
    for (final row in await (await _database).query(table))
      DateTime.parse(row['day']! as String): row['sent']! as String,
  };

  /// What is sent of [days]: empty before that, and as [asSent] once the Mac took them [at] this time.
  Future<void> setSent(Map<DateTime, String> days, {DateTime? at}) async =>
      (await _database).transaction((transaction) async {
        final batch = transaction.batch();
        for (final MapEntry(key: day, value: sent) in days.entries) {
          batch.insert(table, {
            'day': HealthStore.dayKey(day),
            'sent': sent,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await batch.commit(noResult: true);
        if (at == null) return;
        await HealthStore.setState(
          transaction,
          sentAt,
          at.millisecondsSinceEpoch,
        );
        await _setTooOld(transaction, false);
      });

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
