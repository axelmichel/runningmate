import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/profile_store.dart';
import 'package:runningmate_companion/profile/zones.dart';

import 'fake_store.dart';

/// The rules of the details and zones, with the examples of `docs/metrics/heart-rate-zones.md` and
/// of the tests in `db/users.rs` and `analysis/zones.rs` of the desktop app.
void main() {
  final today = DateTime(2026, 12, 24, 9);
  Profile profile({
    Map<Detail, Object?> entered = const {},
    Map<Detail, HealthValue> health = const {},
    bool fills = false,
    ZoneMethod? method,
    List<int>? bounds,
  }) => Profile(
    today: today,
    entered: entered,
    health: health,
    fillsFromHealth: fills,
    chosenMethod: method,
    customBounds: bounds,
  );

  /// The start of zone 1, then all upper bounds.
  List<int> of(ZoneBounds? zones) => [zones!.floor, ...zones.upper];

  group('the zones', () {
    test('are shares of the maximum heart rate', () {
      final zones = resolveZones(
        ZoneMethod.percentMax,
        maximum: 185,
        resting: 50,
        custom: [1, 2, 3, 4, 5],
      )!;
      expect(of(zones), [92, 111, 129, 148, 166, 185]);
      expect(zones.ranges, [
        (from: 92, to: 111),
        (from: 112, to: 129),
        (from: 130, to: 148),
        (from: 149, to: 166),
        (from: 167, to: 185),
      ]);
    });

    test('are shares of the reserve after Karvonen', () {
      expect(of(resolveZones(ZoneMethod.karvonen, maximum: 185, resting: 50)), [
        117,
        131,
        144,
        158,
        171,
        185,
      ]);
    });

    test('are the own bounds, from half of the last one', () {
      final zones = resolveZones(
        ZoneMethod.custom,
        custom: [98, 114, 131, 147, 164],
      )!;
      expect(of(zones), [82, 98, 114, 131, 147, 164]);
      expect(zones.ranges[1], (from: 99, to: 114));
      expect(
        of(resolveZones(ZoneMethod.custom, custom: [111, 129, 148, 166, 185]))
            .first,
        92,
      );
    });

    test('are missing without what the method needs', () {
      for (final (method, resting, maximum) in [
        (ZoneMethod.custom, 50, 185),
        (ZoneMethod.percentMax, 50, null),
        (ZoneMethod.percentMax, null, 0),
        (ZoneMethod.karvonen, null, 185),
        (ZoneMethod.karvonen, 0, 185),
        (ZoneMethod.karvonen, 50, null),
        (ZoneMethod.karvonen, 50, 0),
        (ZoneMethod.karvonen, 185, 185),
        (ZoneMethod.karvonen, 190, 185),
      ]) {
        expect(
          resolveZones(method, resting: resting, maximum: maximum),
          isNull,
          reason: '$method, $resting, $maximum',
        );
      }
    });

    test('name what is missing', () {
      const maximum = Detail.maximumHeartRate;
      const resting = Detail.restingHeartRate;
      for (final (method, entered, missing) in [
        (null, <Detail, Object?>{}, [maximum]),
        (ZoneMethod.percentMax, {resting: 50}, [maximum]),
        (ZoneMethod.percentMax, {maximum: 185}, <Detail>[]),
        (ZoneMethod.karvonen, <Detail, Object?>{}, [maximum, resting]),
        (ZoneMethod.karvonen, {maximum: 185}, [resting]),
        (ZoneMethod.karvonen, {resting: 50}, [maximum]),
        (ZoneMethod.karvonen, {resting: 50, maximum: 185}, <Detail>[]),
        // As the desktop app stores a missing one.
        (ZoneMethod.percentMax, {maximum: 0}, [maximum]),
        (ZoneMethod.karvonen, {resting: 0, maximum: 185}, [resting]),
      ]) {
        final known = profile(entered: entered, method: method);
        expect(known.missing, missing, reason: '$method, $entered');
        expect(known.zones == null, missing.isNotEmpty);
      }
    });
  });

  group('own bounds', () {
    test('begin with the maximum heart rate, else the age', () {
      // Born 56 years ago.
      final birthday = DateTime(1970, 3, 15);
      expect(
        profile(
          entered: {Detail.birthday: birthday, Detail.maximumHeartRate: 185},
        ).boundsToBeginWith,
        [111, 129, 148, 166, 185],
      );
      expect(profile(entered: {Detail.birthday: birthday}).boundsToBeginWith, [
        98,
        114,
        131,
        147,
        164,
      ]);
      expect(profile().boundsToBeginWith, [108, 126, 144, 162, 180]);
    });

    test('begin with valid ones at every age', () {
      for (var year = 1901; year <= 2026; year++) {
        final known = profile(entered: {Detail.birthday: DateTime(year)});
        expect(validBounds(known.boundsToBeginWith), isTrue, reason: '$year');
      }
    });

    test('lie between 40 and 240, each above the one before', () {
      expect(validBounds([40, 41, 42, 43, 240]), isTrue);
      expect(validBounds([39, 41, 42, 43, 240]), isFalse);
      expect(validBounds([40, 41, 42, 43, 241]), isFalse);
      expect(validBounds([40, 41, 41, 43, 240]), isFalse);
      final known = profile(bounds: [40, 41, 100, 239, 240]);
      expect(known.movedBounds(0, -1), isNull);
      expect(known.movedBounds(0, 1), isNull);
      expect(known.movedBounds(4, 1), isNull);
      expect(known.movedBounds(2, 1), [40, 41, 101, 239, 240]);
      expect(profile().movedBounds(2, 1), isNull);
    });
  });

  test('the age counts whole years, also of a birthday on February 29', () {
    final birthday = DateTime(1975, 10, 31);
    expect(ageOn(birthday, DateTime(2026, 10, 30)), 50);
    expect(ageOn(birthday, DateTime(2026, 10, 31)), 51);
    final leapDay = DateTime(2000, 2, 29);
    expect(ageOn(leapDay, DateTime(2026, 2, 28)), 25);
    expect(ageOn(leapDay, DateTime(2026, 3)), 26);
    expect(ageOn(leapDay, DateTime(2028, 2, 29)), 28);
  });

  test('the limits are those of the desktop app', () {
    final known = profile();
    for (final (detail, least, most, step) in [
      (Detail.weight, 20.0, 300.0, 0.1),
      (Detail.restingHeartRate, 30, 120, 1),
      (Detail.maximumHeartRate, 100, 230, 1),
    ]) {
      expect(known.isValid(detail, least), isTrue);
      expect(known.isValid(detail, most), isTrue);
      expect(known.isValid(detail, least - step), isFalse);
      expect(known.isValid(detail, most + step), isFalse);
    }
    for (final (day, isValid) in [
      (DateTime(1900, 12, 31), false),
      (DateTime(1901), true),
      (DateTime(2026, 12, 24), true),
      (DateTime(2026, 12, 25), false),
    ]) {
      expect(known.isValid(Detail.birthday, day), isValid, reason: '$day');
    }
  });

  test('the maximum heart rate stays above the resting one', () {
    final low = profile(entered: {Detail.maximumHeartRate: 110});
    expect(low.isValid(Detail.restingHeartRate, 109), isTrue);
    expect(low.isValid(Detail.restingHeartRate, 110), isFalse);
    final high = profile(entered: {Detail.restingHeartRate: 110});
    expect(high.isValid(Detail.maximumHeartRate, 111), isTrue);
    expect(high.isValid(Detail.maximumHeartRate, 110), isFalse);
    // Up to where they cannot meet.
    expect(
      profile(entered: {Detail.restingHeartRate: 99})
          .limits(Detail.maximumHeartRate)
          .lowest,
      100,
    );
    expect(
      profile(entered: {Detail.maximumHeartRate: 121})
          .limits(Detail.restingHeartRate)
          .highest,
      120,
    );
  });

  test('a stored heart rate of 0 counts as missing', () async {
    final store = ProfileStore(testStore);
    await store.save(
      profile(
        entered: {Detail.maximumHeartRate: 0, Detail.restingHeartRate: 0},
      ),
    );
    final known = await store.read(today);
    expect(known[Detail.maximumHeartRate], isNull);
    expect(known[Detail.restingHeartRate], isNull);
    expect(known.zones, isNull);
    expect(known.boundsToBeginWith, [108, 126, 144, 162, 180]);
    expect(known.limits(Detail.maximumHeartRate), (lowest: 100, highest: 230));
    expect(known.limits(Detail.restingHeartRate), (lowest: 30, highest: 120));
  });

  group('Apple Health', () {
    final health = <Detail, HealthValue>{
      Detail.birthday: (value: DateTime(1984, 6, 12), day: null),
      Detail.sex: (value: Sex.female, day: null),
      Detail.weight: (value: 72.1, day: DateTime(2026, 12, 21)),
      Detail.restingHeartRate: (value: 51, day: null),
    };

    test('fills what was not entered, but not the resting heart rate', () {
      final known = profile(
        health: health,
        fills: true,
        entered: {Detail.weight: 70.0},
      );
      expect(known.birthday, DateTime(1984, 6, 12));
      expect(known[Detail.sex], Sex.female);
      expect(known[Detail.weight], 70);
      expect(known.filled(Detail.weight), isNull);
      expect(known.restingHeartRate, isNull);
      expect(known.offered(Detail.restingHeartRate)!.value, 51);
    });

    test('fills nothing unless that is turned on', () {
      final known = profile(health: health);
      for (final detail in Detail.values) {
        expect(known[detail], isNull);
      }
      expect(known.offered(Detail.weight)!.value, 72.1);
    });

    test('does not fill what was removed', () {
      final known = profile(
        health: health,
        fills: true,
        entered: {Detail.weight: null},
      );
      expect(known[Detail.weight], isNull);
      expect(known.offered(Detail.weight)!.value, 72.1);
    });

    test('does not offer what could not be entered', () {
      final known = profile(
        fills: true,
        entered: {Detail.maximumHeartRate: 100},
        health: {
          Detail.birthday: (value: DateTime(2027), day: null),
          Detail.sex: (value: Sex.other, day: null),
          Detail.weight: (value: 19.9, day: null),
          Detail.restingHeartRate: (value: 100, day: null),
        },
      );
      for (final detail in Detail.values) {
        expect(known.offered(detail), isNull, reason: detail.name);
      }
      expect(known.birthday, isNull);
      expect(known[Detail.weight], isNull);
    });
  });

  test('is empty without anything to delete', () {
    expect(profile().isEmpty, isTrue);
    expect(profile(entered: {Detail.weight: null}).isEmpty, isTrue);
    expect(profile(entered: {Detail.weight: 70.0}).isEmpty, isFalse);
    expect(profile(fills: true).isEmpty, isFalse);
    expect(profile(method: ZoneMethod.karvonen).isEmpty, isFalse);
    expect(profile(bounds: [50, 60, 70, 80, 90]).isEmpty, isFalse);
  });

  test('is stored as a whole', () async {
    final store = ProfileStore(testStore);
    expect((await store.read(today)).isEmpty, isTrue);
    await store.save(
      profile(
        entered: {
          Detail.birthday: DateTime(2000, 2, 29),
          Detail.sex: Sex.male,
          Detail.weight: 70.0,
          Detail.maximumHeartRate: 185,
          Detail.restingHeartRate: null,
        },
        health: {
          Detail.birthday: (value: DateTime(1984, 6, 12), day: null),
          Detail.sex: (value: Sex.other, day: null),
          // A daily value, which is stored as such.
          Detail.weight: (value: 72.1, day: null),
        },
        fills: true,
        method: ZoneMethod.custom,
        bounds: [50, 60, 70, 80, 90],
      ),
    );
    final read = await store.read(today);
    expect(read.entered, {
      Detail.birthday: DateTime(2000, 2, 29),
      Detail.sex: Sex.male,
      Detail.weight: 70.0,
      Detail.maximumHeartRate: 185,
      Detail.restingHeartRate: null,
    });
    expect(read.health, {
      Detail.birthday: (value: DateTime(1984, 6, 12), day: null),
      Detail.sex: (value: Sex.other, day: null),
    });
    expect(read.fillsFromHealth, isTrue);
    expect(read.method, ZoneMethod.custom);
    expect(read.customBounds, [50, 60, 70, 80, 90]);

    await store.save(profile());
    expect((await store.read(today)).isEmpty, isTrue);
    expect((await store.read(today)).health, isEmpty);
  });
}
