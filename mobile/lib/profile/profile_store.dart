import 'dart:convert';

import '../health/health_store.dart';
import '../health/model.dart';
import 'profile.dart';
import 'zones.dart';

/// Keeps the [Profile] in the database of the [HealthStore]: what was entered and chosen, and what
/// Apple Health says of birthday and sex. Its weight and resting heart rate are daily values.
class ProfileStore {
  ProfileStore(this._health);

  final HealthStore _health;

  static const _fills = 'fills_from_health';
  static const _method = 'zone_method';
  static const _bounds = 'zone_bounds';
  static const _fromHealth = 'health_';

  /// The details Apple Health has no daily values of.
  static const _characteristics = [Detail.birthday, Detail.sex];

  static Object? _toColumn(Object? value) => switch (value) {
    // The day alone, which is the same in every time zone.
    final DateTime day => day.toIso8601String().substring(0, 10),
    final Sex sex => sex.name,
    _ => value,
  };

  static Object? _fromColumn(Detail detail, Object? value) => switch (detail) {
    _ when value == null => null,
    Detail.birthday => DateTime.parse(value as String),
    Detail.sex => Sex.values.byName(value as String),
    Detail.weight => (value as num).toDouble(),
    Detail.maximumHeartRate || Detail.restingHeartRate => value as int,
  };

  Future<Profile> read(DateTime today) async {
    final rows = {
      for (final row in await (await _health.database).query('profile'))
        row['name']! as String: row['value'],
    };
    return Profile(
      today: today,
      entered: {
        for (final detail in Detail.values)
          if (rows.containsKey(detail.name))
            detail: _fromColumn(detail, rows[detail.name]),
      },
      health: {
        for (final detail in _characteristics)
          if (_fromColumn(detail, rows['$_fromHealth${detail.name}'])
              case final value?)
            detail: (value: value, day: null),
      },
      fillsFromHealth: rows[_fills] == 1,
      chosenMethod: switch (rows[_method]) {
        final String name => ZoneMethod.values.byName(name),
        _ => null,
      },
      customBounds: switch (rows[_bounds]) {
        final String json => (jsonDecode(json) as List<dynamic>).cast<int>(),
        _ => null,
      },
    );
  }

  /// Takes the place of everything stored before.
  Future<void> save(Profile profile) async {
    final rows = {
      for (final MapEntry(key: detail, :value) in profile.entered.entries)
        detail.name: _toColumn(value),
      for (final detail in _characteristics)
        if (profile.health[detail] case final found?)
          '$_fromHealth${detail.name}': _toColumn(found.value),
      if (profile.fillsFromHealth) _fills: 1,
      _method: ?profile.chosenMethod?.name,
      if (profile.customBounds case final bounds?) _bounds: jsonEncode(bounds),
    };
    await (await _health.database).transaction((transaction) async {
      final batch = transaction.batch()..delete('profile');
      for (final MapEntry(key: name, :value) in rows.entries) {
        batch.insert('profile', {'name': name, 'value': value});
      }
      await batch.commit(noResult: true);
    });
  }
}
