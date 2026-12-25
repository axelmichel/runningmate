import 'package:flutter/foundation.dart';

import '../health/model.dart';
import 'profile.dart';
import 'zones.dart';

/// What is matched with the Mac: each [Detail], and how the zones are set as a whole.
enum Matched {
  birthday(Detail.birthday),
  sex(Detail.sex),
  weight(Detail.weight),
  maximumHeartRate(Detail.maximumHeartRate),
  restingHeartRate(Detail.restingHeartRate),

  /// A [ZoneChoice], never the calculated zones.
  zones(null);

  const Matched(this.detail);

  final Detail? detail;

  static Matched of(Detail detail) =>
      values.firstWhere((matched) => matched.detail == detail);

  /// [value] as JSON: for the Mac (`db/details.rs` of the desktop app) and for the database.
  Object? toJson(Object? value) => switch (value) {
    // The day alone, which is the same in every time zone.
    final DateTime day => day.toIso8601String().substring(0, 10),
    final Sex sex => sex.name,
    ZoneChoice(:final method, :final bounds) => {
      'method': method.name,
      'bounds': bounds,
    },
    _ => value,
  };

  /// Throws a [FormatException] or [TypeError] for what is none.
  Object? fromJson(Object? json) => switch (this) {
    _ when json == null => null,
    birthday => DateTime.parse(json as String),
    sex => Sex.values.asNameMap()[json as String],
    weight => (json as num).toDouble(),
    maximumHeartRate || restingHeartRate => json as int,
    zones => switch (json as Map<String, dynamic>) {
      {'method': final String method, 'bounds': final List<dynamic>? bounds} =>
        ZoneChoice(
          ZoneMethod.values.asNameMap()[method] ??
              (throw const FormatException('unknown method')),
          bounds?.cast<int>().toList(),
        ),
      _ => throw const FormatException('no zones'),
    },
  };
}

/// How the zones are set: the method, and the own upper bounds, also while another one is chosen.
@immutable
class ZoneChoice {
  const ZoneChoice(this.method, [this.bounds]);

  final ZoneMethod method;
  final List<int>? bounds;

  /// Another method takes no own bounds away: without any, those of [other] stay.
  ZoneChoice completedBy(ZoneChoice other) =>
      ZoneChoice(method, bounds ?? other.bounds);

  @override
  bool operator ==(Object other) =>
      other is ZoneChoice &&
      other.method == method &&
      listEquals(other.bounds, bounds);

  @override
  int get hashCode => Object.hash(method, Object.hashAll(bounds ?? const []));
}

/// What a device says about something: its value and when that changed, in Unix seconds, if that is
/// known. Without a value but with a time it was removed; with neither the device says nothing.
typedef Said = ({Object? value, int? changed});

const Said saysNothing = (value: null, changed: null);

enum Side { iphone, mac }

/// Something in which iPhone and Mac differ.
typedef Difference = ({Object iphone, Object mac});

/// Whether and how far the details are matched with the paired Mac.
@immutable
class Matching {
  const Matching({this.isOn = false, this.agreed, this.at});

  final bool isOn;

  /// What both had after the last match: a side changed something if it has something else now.
  /// Null before the first one.
  final Map<Matched, Object?>? agreed;

  /// When they were last matched.
  final DateTime? at;
}

/// What each side says, and what applies to both after that. This is the one place for the rule:
///
/// - The first time, what only one side has applies. Where both differ, the user chooses.
/// - After that, what only one side changed or removed applies, and of two changes the later one.
///   A side that says nothing changes nothing.
class Comparison {
  factory Comparison(
    Map<Matched, Said> iphone,
    Map<Matched, Said> mac, {
    required Map<Matched, Object?>? agreed,
    required int now,
  }) {
    final differences = <Matched, Difference>{};
    final settled = <Matched, Object?>{};
    for (final matched in Matched.values) {
      final here = iphone[matched]!;
      final there = mac[matched]!;
      if (agreed != null) {
        settled[matched] = switch (_later(here, there, agreed[matched], now)) {
          Side.iphone => _completed(here.value, there.value),
          Side.mac => _completed(there.value, here.value),
        };
        continue;
      }
      final (a, b) = (
        _completed(here.value, there.value),
        _completed(there.value, here.value),
      );
      if (a != null && b != null && a != b) {
        differences[matched] = (iphone: here.value!, mac: there.value!);
      } else {
        settled[matched] = a ?? b;
      }
    }
    // Together the heart rates have to be possible. As each side's are, those of one apply: the
    // first time those of the Mac, which loses nothing without being asked.
    if (!_arePossible(settled)) {
      int changed(Map<Matched, Said> side) =>
          [for (final rate in _heartRates) _time(side[rate]!, now)]
              .reduce((a, b) => a > b ? a : b);
      final later = agreed != null && changed(iphone) > changed(mac)
          ? iphone
          : mac;
      for (final rate in _heartRates) {
        settled[rate] = later[rate]!.value;
      }
    }
    return Comparison._(iphone, mac, differences, settled);
  }

  const Comparison._(this.iphone, this.mac, this.differences, this._settled);

  final Map<Matched, Said> iphone;
  final Map<Matched, Said> mac;

  /// Where the user has to choose.
  final Map<Matched, Difference> differences;
  final Map<Matched, Object?> _settled;

  static const _heartRates = [
    Matched.maximumHeartRate,
    Matched.restingHeartRate,
  ];

  static Object? _completed(Object? value, Object? other) =>
      value is ZoneChoice && other is ZoneChoice
      ? value.completedBy(other)
      : value;

  /// When something changed. The clock of the other device can be ahead: a time to come is now.
  static int _time(Said said, int now) => switch (said.changed) {
    null => 0,
    final changed => changed > now ? now : changed,
  };

  static Side _later(Said here, Said there, Object? agreed, int now) {
    if (here == saysNothing) return Side.mac;
    if (there == saysNothing) return Side.iphone;
    // The clocks only have to decide if both changed it.
    if (here.value == agreed) return Side.mac;
    if (there.value == agreed) return Side.iphone;
    return _time(here, now) > _time(there, now) ? Side.iphone : Side.mac;
  }

  static bool _arePossible(Map<Matched, Object?> details) =>
      switch ([for (final rate in _heartRates) details[rate]]) {
        [final int maximum, final int resting] => maximum > resting,
        _ => true,
      };

  /// What applies to both once a side is [chosen] for each of the [differences]; null if the heart
  /// rates would not go together then. With another choice they always do.
  Map<Matched, Object?>? agreedWith(Map<Matched, Side> chosen) {
    final agreed = {
      ..._settled,
      for (final MapEntry(key: matched, value: (iphone: here, mac: there))
          in differences.entries)
        matched: switch (chosen[matched]!) {
          Side.iphone => _completed(here, there),
          Side.mac => _completed(there, here),
        },
    };
    return _arePossible(agreed) ? agreed : null;
  }

  /// What only [side] has, and the other one will take over.
  List<Matched> onlyOn(Side side) {
    final (own, other) = side == Side.iphone ? (iphone, mac) : (mac, iphone);
    return [
      for (final matched in Matched.values)
        if (other[matched]!.value == null &&
            own[matched]!.value != null &&
            _settled[matched] != null)
          matched,
    ];
  }
}
