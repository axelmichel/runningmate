import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/heart_range.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/profile/matching.dart';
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
  List<int> of(ZoneBounds zones) => [zones.floor, ...zones.upper];

  group('the zones', () {
    test('follow what is entered, and age and sex without', () {
      final person = {
        Detail.birthday: DateTime(1985, 6, 12),
        Detail.sex: Sex.male,
      };
      // 208 − 0.7 · 41.
      expect(profile(entered: person).range, (
        min: 89,
        max: 179,
        source: HeartRangeSource.ageAndSex,
      ));
      final entered = profile(
        entered: {
          ...person,
          Detail.minimumHeartRate: 50,
          Detail.maximumHeartRate: 185,
        },
      );
      expect(of(entered.zones), [50, 111, 129, 148, 166, 185]);
      expect(entered.zones.ranges, [
        (from: 50, to: 111),
        (from: 112, to: 129),
        (from: 130, to: 148),
        (from: 149, to: 166),
        (from: 167, to: 185),
      ]);
      expect(of(profile().zones), [90, 108, 126, 144, 162, 180]);
    });

    test('are calculated with the resting heart rate of Apple Health after '
        'Karvonen', () {
      Profile karvonen(double? measured) => Profile(
        today: today,
        entered: const {
          Detail.maximumHeartRate: 185,
          Detail.minimumHeartRate: 70,
        },
        measuredResting: measured,
        chosenMethod: ZoneMethod.karvonen,
      );
      expect(of(karvonen(50).zones), [117, 131, 144, 158, 171, 185]);
      expect(karvonen(null).resting, (bpm: 60, isMeasured: false));
      expect(of(karvonen(null).zones), [122, 135, 147, 160, 172, 185]);
    });

    test('are the own bounds, from the minimum', () {
      final own = profile(
        method: ZoneMethod.custom,
        bounds: [98, 114, 131, 147, 164],
      );
      expect(of(own.zones), [90, 98, 114, 131, 147, 164]);
    });
  });

  group('own bounds', () {
    test('begin with the maximum heart rate, else age and sex', () {
      // Born 56 years ago.
      final birthday = DateTime(1970, 3, 15);
      expect(
        profile(
          entered: {Detail.birthday: birthday, Detail.maximumHeartRate: 185},
        ).boundsToBeginWith,
        [111, 129, 148, 166, 185],
      );
      // 208 − 0.7 · 56.
      expect(
        profile(entered: {Detail.birthday: birthday, Detail.sex: Sex.male})
            .boundsToBeginWith,
        [101, 118, 135, 152, 169],
      );
      expect(profile().boundsToBeginWith, [108, 126, 144, 162, 180]);
    });

    test('begin with valid ones at every age', () {
      for (var year = 1901; year <= 2026; year++) {
        for (final sex in [Sex.female, Sex.male]) {
          final known = profile(
            entered: {Detail.birthday: DateTime(year), Detail.sex: sex},
          );
          expect(validBounds(known.boundsToBeginWith), isTrue, reason: '$year');
        }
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
      (Detail.minimumHeartRate, 40, 150, 1),
      (Detail.maximumHeartRate, 120, 230, 1),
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

  test('the minimum heart rate stays below the maximum', () {
    final low = profile(entered: {Detail.maximumHeartRate: 125});
    expect(low.isValid(Detail.minimumHeartRate, 124), isTrue);
    expect(low.isValid(Detail.minimumHeartRate, 125), isFalse);
    final high = profile(entered: {Detail.minimumHeartRate: 140});
    expect(high.isValid(Detail.maximumHeartRate, 141), isTrue);
    expect(high.isValid(Detail.maximumHeartRate, 140), isFalse);
    // Up to where they cannot meet.
    int lowest(int minimum) =>
        profile(entered: {Detail.minimumHeartRate: minimum})
            .limits(Detail.maximumHeartRate)
            .lowest
            .toInt();
    expect((lowest(119), lowest(120)), (120, 121));
    int highest(int maximum) =>
        profile(entered: {Detail.maximumHeartRate: maximum})
            .limits(Detail.minimumHeartRate)
            .highest
            .toInt();
    expect((highest(151), highest(150)), (150, 149));
    // Also below a maximum that was not entered: 206 − 0.88 · 90.
    final old = profile(
      entered: {Detail.birthday: DateTime(1936, 1, 1), Detail.sex: Sex.female},
    );
    expect(old.limits(Detail.minimumHeartRate).highest, 126);
  });

  test('a change or a match keeps the measured resting heart rate', () {
    final before = Profile(today: today, measuredResting: 48);
    final after = before.copyWith(entered: {Detail.weight: 70.0});
    final agreed = after.agreeing(
      {for (final matched in Matched.values) matched: null},
      compared: after,
      at: today,
    );
    expect((after.resting.bpm, agreed.resting.bpm), (48, 48));
  });

  test('a stored heart rate of 0 counts as missing', () async {
    final store = ProfileStore(testStore);
    await store.save(
      profile(
        entered: {Detail.maximumHeartRate: 0, Detail.minimumHeartRate: 0},
      ),
    );
    final known = await store.read(today);
    expect(known[Detail.maximumHeartRate], isNull);
    expect(known[Detail.minimumHeartRate], isNull);
    expect(of(known.zones), [90, 108, 126, 144, 162, 180]);
    expect(known.boundsToBeginWith, [108, 126, 144, 162, 180]);
    expect(known.limits(Detail.maximumHeartRate), (lowest: 120, highest: 230));
    expect(known.limits(Detail.minimumHeartRate), (lowest: 40, highest: 150));
  });

  group('Apple Health', () {
    final health = <Detail, HealthValue>{
      Detail.birthday: (value: DateTime(1984, 6, 12), day: null),
      Detail.sex: (value: Sex.female, day: null),
      Detail.weight: (value: 72.1, day: DateTime(2026, 12, 21)),
    };

    test('fills what was not entered', () {
      final known = profile(
        health: health,
        fills: true,
        entered: {Detail.weight: 70.0},
      );
      expect(known.birthday, DateTime(1984, 6, 12));
      expect(known[Detail.sex], Sex.female);
      expect(known[Detail.weight], 70);
      expect(known.filled(Detail.weight), isNull);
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
        health: {
          Detail.birthday: (value: DateTime(2027), day: null),
          Detail.sex: (value: Sex.other, day: null),
          Detail.weight: (value: 19.9, day: null),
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
          Detail.minimumHeartRate: null,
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
      Detail.minimumHeartRate: null,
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
