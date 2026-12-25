import 'dart:convert';

import '../health/health_store.dart';
import '../health/model.dart';
import 'matching.dart';
import 'profile.dart';
import 'zones.dart';

/// Keeps the [Profile] in the database of the [HealthStore]: what was entered and chosen, what Apple
/// Health says of birthday and sex, and how far it is matched with the Mac. The weight and resting
/// heart rate of Apple Health are daily values.
class ProfileStore {
  ProfileStore(this._health);

  final HealthStore _health;

  static const _fills = 'fills_from_health';
  static const _method = 'zone_method';
  static const _bounds = 'zone_bounds';
  static const _fromHealth = 'health_';
  static const _changed = 'changed_';
  static const _removed = 'removed_';
  static const _matches = 'matches';
  static const _matchedAt = 'matched_at';

  /// Followed by the name of what both have, as JSON; there for all of it or none.
  static const _agreed = 'agreed_';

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
      changed: {
        for (final matched in Matched.values)
          if (rows['$_changed${matched.name}'] case final int at) matched: at,
      },
      removed: {
        for (final matched in Matched.values)
          if (rows.containsKey('$_removed${matched.name}')) matched,
      },
      matching: Matching(
        isOn: rows[_matches] == 1,
        agreed: rows.containsKey(_matchedAt)
            ? {
                for (final matched in Matched.values)
                  matched: matched.fromJson(
                    jsonDecode(rows['$_agreed${matched.name}']! as String),
                  ),
              }
            : null,
        at: HealthStore.timeOf(rows[_matchedAt]),
      ),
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
      for (final MapEntry(key: matched, value: at) in profile.changed.entries)
        '$_changed${matched.name}': at,
      for (final matched in profile.removed) '$_removed${matched.name}': 1,
      if (profile.matching.isOn) _matches: 1,
      if (profile.matching case Matching(:final agreed?, :final at?)) ...{
        _matchedAt: at.millisecondsSinceEpoch,
        for (final matched in Matched.values)
          '$_agreed${matched.name}': jsonEncode(
            matched.toJson(agreed[matched]),
          ),
      },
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
