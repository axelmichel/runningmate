import 'dart:math';

import '../health/model.dart';
import '../health/period.dart';
import 'matching.dart';
import 'zones.dart';

/// What one can say about oneself; all of it is optional.
enum Detail {
  /// A [DateTime], the day as local midnight.
  birthday,

  /// A [Sex], for the comparison of VO2max.
  sex,

  /// In kg with one decimal, a [double].
  weight,

  /// In bpm, an [int].
  maximumHeartRate,

  /// In bpm, an [int].
  restingHeartRate,
}

/// A value Apple Health has for a [Detail]; [day] is when it was measured, if it was.
typedef HealthValue = ({Object value, DateTime? day});

/// The maximum heart rate own bounds are suggested from if neither it nor the birthday is known.
const _assumedMaximum = 180;

/// What is known of the user, and the heart rate zones that follow from it. This is the one place
/// for its rules.
class Profile {
  const Profile({
    required this.today,
    this.entered = const {},
    this.health = const {},
    this.fillsFromHealth = false,
    this.chosenMethod,
    this.customBounds,
    this.changed = const {},
    this.removed = const {},
    this.matching = const Matching(),
  });

  final DateTime today;

  /// What was entered in the app. Null for a detail that was removed: Apple Health does not fill
  /// it either.
  final Map<Detail, Object?> entered;

  /// What Apple Health has, whether it is used or not.
  final Map<Detail, HealthValue> health;

  /// Whether Apple Health fills what was not entered.
  final bool fillsFromHealth;

  /// Null until one is chosen.
  final ZoneMethod? chosenMethod;

  /// The own upper bounds; they stay when another method is chosen.
  final List<int>? customBounds;

  /// When something was last entered, chosen or removed in the app, in Unix seconds.
  final Map<Matched, int> changed;

  /// What the user removed since the last match with the Mac, which has to go there, too. Anything
  /// else that is missing here just is not known.
  final Set<Matched> removed;

  final Matching matching;

  Profile copyWith({
    Map<Detail, Object?>? entered,
    Map<Detail, HealthValue>? health,
    bool? fillsFromHealth,
    ZoneMethod? chosenMethod,
    List<int>? customBounds,
    Map<Matched, int>? changed,
    Set<Matched>? removed,
    Matching? matching,
  }) => Profile(
    today: today,
    entered: entered ?? this.entered,
    health: health ?? this.health,
    fillsFromHealth: fillsFromHealth ?? this.fillsFromHealth,
    chosenMethod: chosenMethod ?? this.chosenMethod,
    customBounds: customBounds ?? this.customBounds,
    changed: changed ?? this.changed,
    removed: removed ?? this.removed,
    matching: matching ?? this.matching,
  );

  /// The lowest and highest value of a detail that is a number, as `validation.ts` of the desktop
  /// app has them. The maximum heart rate has to be above the resting one.
  ({num lowest, num highest}) limits(Detail detail) => switch (detail) {
    Detail.weight => (lowest: 20, highest: 300),
    Detail.maximumHeartRate => (
      lowest: switch (restingHeartRate) {
        final resting? when resting >= 100 => resting + 1,
        _ => 100,
      },
      highest: 230,
    ),
    Detail.restingHeartRate => (
      lowest: 30,
      highest: switch (maximumHeartRate) {
        final maximum? when maximum <= 120 => maximum - 1,
        _ => 120,
      },
    ),
    Detail.birthday || Detail.sex => throw ArgumentError.value(detail),
  };

  /// The first and last day for a birthday.
  static final firstBirthday = DateTime(1901);
  DateTime get lastBirthday => dayOf(today);

  bool isValid(Detail detail, Object value) => switch (value) {
    final DateTime day =>
      !day.isBefore(firstBirthday) && !day.isAfter(lastBirthday),
    // There is no comparison for others.
    final Sex sex => sex != Sex.other,
    final num number =>
      number >= limits(detail).lowest && number <= limits(detail).highest,
    _ => false,
  };

  /// What Apple Health has for [detail], if it can be used.
  HealthValue? offered(Detail detail) => switch (health[detail]) {
    final found? when isValid(detail, found.value) => found,
    _ => null,
  };

  /// Whether Apple Health fills [detail]. The resting heart rate changes from day to day, and with
  /// it the zones would: it is only offered.
  bool fills(Detail detail) =>
      fillsFromHealth && detail != Detail.restingHeartRate;

  /// What Apple Health fills [detail] with; null if it does not.
  HealthValue? filled(Detail detail) =>
      fills(detail) && !entered.containsKey(detail) ? offered(detail) : null;

  /// The value of [detail]; null without one.
  Object? operator [](Detail detail) =>
      switch (entered[detail] ?? filled(detail)?.value) {
        final int bpm => knownHeartRate(bpm),
        final value => value,
      };

  DateTime? get birthday => this[Detail.birthday] as DateTime?;
  int? get maximumHeartRate => this[Detail.maximumHeartRate] as int?;
  int? get restingHeartRate => this[Detail.restingHeartRate] as int?;

  int? get age => switch (birthday) {
    final birthday? => ageOn(birthday, today),
    null => null,
  };

  ZoneMethod get method => chosenMethod ?? ZoneMethod.percentMax;

  /// The zones in effect; null as long as [method] lacks something.
  ZoneBounds? get zones => resolveZones(
    method,
    custom: customBounds,
    resting: restingHeartRate,
    maximum: maximumHeartRate,
  );

  /// What [method] needs and does not have.
  List<Detail> get missing => [
    if (method != ZoneMethod.custom && maximumHeartRate == null)
      Detail.maximumHeartRate,
    if (method == ZoneMethod.karvonen && restingHeartRate == null)
      Detail.restingHeartRate,
  ];

  /// Own bounds to begin with: from the maximum heart rate, else from 220 minus the age.
  List<int> get boundsToBeginWith => suggestedBounds(
    maximumHeartRate ??
        switch (age) {
          final age? => 220 - age,
          null => _assumedMaximum,
        },
  );

  /// The own bounds with that of the zone at [index] moved by [steps]; null if that is not
  /// possible.
  List<int>? movedBounds(int index, int steps) {
    final moved = [...?customBounds];
    if (moved.isEmpty) return null;
    moved[index] += steps;
    return validBounds(moved) ? moved : null;
  }

  /// Notes that the user changed [matched] at the time [at], or removed it.
  Profile noting(
    Iterable<Matched> matched, {
    required int at,
    bool isRemoved = false,
  }) => copyWith(
    changed: {...changed, for (final one in matched) one: at},
    removed: isRemoved
        ? {...removed, ...matched}
        : removed.difference(matched.toSet()),
  );

  /// Without any choice of zones there is none; they are not set then.
  ZoneChoice? get zoneChoice => switch (chosenMethod) {
    final method? => ZoneChoice(method, customBounds),
    null => null,
  };

  /// What this iPhone says about [matched]. A value of Apple Health is from the day it was measured.
  Said said(Matched matched) {
    final detail = matched.detail;
    final value = detail == null ? zoneChoice : this[detail];
    final changed = this.changed[matched];
    if (value == null) {
      return removed.contains(matched)
          ? (value: null, changed: changed ?? 0)
          : saysNothing;
    }
    final measured = detail == null ? null : filled(detail)?.day;
    if (measured == null) return (value: value, changed: changed);
    return (
      value: value,
      changed: max(measured.millisecondsSinceEpoch ~/ 1000, changed ?? 0),
    );
  }

  /// Compares this with what the [mac] says. What could not be entered here does not count there.
  Comparison compare(Map<Matched, Said> mac, {required int now}) {
    // Its two heart rates are looked at together, not with those of this iPhone.
    var there = Profile(today: today);
    final usable = <Matched, Said>{};
    for (final matched in Matched.values) {
      final (:value, :changed) = mac[matched] ?? saysNothing;
      final Object? known = switch (value) {
        // As exact as it can be entered here.
        final double weight => (weight * 10).round() / 10,
        ZoneChoice(:final method, :final bounds?) when !validBounds(bounds) =>
          method == ZoneMethod.custom ? null : ZoneChoice(method),
        ZoneChoice(method: ZoneMethod.custom, bounds: null) => null,
        _ => value,
      };
      final detail = matched.detail;
      final isUsable =
          known != null && (detail == null || there.isValid(detail, known));
      if (isUsable && detail != null) {
        there = there.copyWith(entered: {...there.entered, detail: known});
      }
      usable[matched] = value == null
          ? (value: null, changed: changed)
          : isUsable
          ? (value: known, changed: changed)
          : saysNothing;
    }
    return Comparison(
      {for (final matched in Matched.values) matched: said(matched)},
      usable,
      agreed: matching.agreed,
      now: now,
    );
  }

  /// Takes over what applies to both since they were matched [at] this time. What changed since
  /// [compared] stays, and is matched the next time. What Apple Health fills goes on following it if
  /// it is the same.
  Profile agreeing(
    Map<Matched, Object?> agreed, {
    required Profile compared,
    required DateTime at,
  }) {
    final settled = {
      for (final matched in Matched.values)
        if (said(matched).value == compared.said(matched).value) matched,
    };
    final taken = {
      for (final matched in settled)
        if (said(matched).value != agreed[matched]) matched,
    };
    final zones = taken.contains(Matched.zones)
        ? agreed[Matched.zones] as ZoneChoice?
        : zoneChoice;
    return Profile(
      today: today,
      entered: {
        ...entered,
        for (final detail in Detail.values)
          if (taken.contains(Matched.of(detail)))
            detail: agreed[Matched.of(detail)],
      },
      health: health,
      fillsFromHealth: fillsFromHealth,
      chosenMethod: zones?.method,
      customBounds: zones?.bounds,
      changed: changed,
      removed: removed.difference(settled),
      matching: Matching(isOn: true, agreed: agreed, at: at),
    );
  }

  /// Whether there is nothing that could be deleted.
  bool get isEmpty =>
      entered.values.every((value) => value == null) &&
      !fillsFromHealth &&
      chosenMethod == null &&
      customBounds == null;
}
