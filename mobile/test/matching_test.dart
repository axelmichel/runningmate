import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/profile/matching.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/zones.dart';

/// The rule for what applies to iPhone and Mac.
void main() {
  const now = 1000;

  Map<Matched, Said> says(Map<Matched, Said> some) => {
    for (final matched in Matched.values) matched: some[matched] ?? saysNothing,
  };
  Said at(int? changed, Object? value) => (value: value, changed: changed);

  Comparison compare(
    Map<Matched, Said> iphone,
    Map<Matched, Said> mac, {
    Map<Matched, Object?>? agreed,
  }) => Comparison(says(iphone), says(mac), agreed: agreed, now: now);

  /// What applies to the weight.
  Object? weightOf(Said iphone, Said mac, {required Object? agreed}) {
    final compared = compare(
      {Matched.weight: iphone},
      {Matched.weight: mac},
      agreed: {Matched.weight: agreed},
    );
    expect(compared.differences, isEmpty);
    return compared.agreedWith(const {})![Matched.weight];
  }

  group('the first time', () {
    test('what is the same or missing on both needs no question', () {
      final compared = compare(
        {Matched.weight: at(5, 70.0)},
        {Matched.weight: at(null, 70.0)},
      );
      expect(compared.differences, isEmpty);
      final agreed = compared.agreedWith(const {})!;
      expect(agreed.keys, unorderedEquals(Matched.values));
      expect(agreed.remove(Matched.weight), 70.0);
      expect(agreed.values, everyElement(isNull));
      for (final side in Side.values) {
        expect(compared.onlyOn(side), isEmpty);
      }
    });

    test('what only one side has applies, also if the other removed it', () {
      final compared = compare(
        {
          Matched.weight: at(5, 70.0),
          Matched.birthday: at(900, null),
          Matched.sex: at(900, null),
        },
        {
          Matched.weight: at(900, null),
          Matched.birthday: at(5, DateTime(1980)),
          Matched.maximumHeartRate: at(null, 180),
        },
      );
      expect(compared.differences, isEmpty);
      final agreed = compared.agreedWith(const {})!;
      expect(agreed[Matched.weight], 70.0);
      expect(agreed[Matched.birthday], DateTime(1980));
      expect(agreed[Matched.maximumHeartRate], 180);
      expect(agreed[Matched.sex], isNull);
      expect(compared.onlyOn(Side.iphone), [Matched.weight]);
      expect(compared.onlyOn(Side.mac), [
        Matched.birthday,
        Matched.maximumHeartRate,
      ]);
    });

    test('the user chooses where both differ, whatever the clocks say', () {
      final compared = compare(
        {Matched.weight: at(900, 70.0), Matched.sex: at(5, Sex.female)},
        {Matched.weight: at(5, 74.0), Matched.sex: at(900, Sex.male)},
      );
      expect(compared.differences, {
        Matched.weight: (iphone: 70.0, mac: 74.0),
        Matched.sex: (iphone: Sex.female, mac: Sex.male),
      });
      final agreed = compared.agreedWith({
        Matched.weight: Side.mac,
        Matched.sex: Side.iphone,
      })!;
      expect((agreed[Matched.weight], agreed[Matched.sex]), (74.0, Sex.female));
    });

    test('own limits join the same method without a question', () {
      const own = [110, 128, 146, 164, 182];
      const plain = ZoneChoice(ZoneMethod.percentMax);
      const withOwn = ZoneChoice(ZoneMethod.percentMax, own);
      for (final (iphone, mac) in [(plain, withOwn), (withOwn, plain)]) {
        final compared = compare(
          {Matched.zones: at(5, iphone)},
          {Matched.zones: at(6, mac)},
        );
        expect(compared.differences, isEmpty);
        expect(compared.agreedWith(const {})![Matched.zones], withOwn);
      }
      // Another method is a question, and takes no own limits away.
      final compared = compare(
        {Matched.zones: at(5, plain)},
        {Matched.zones: at(6, const ZoneChoice(ZoneMethod.custom, own))},
      );
      expect(compared.differences.keys, [Matched.zones]);
      expect(
        compared.agreedWith({Matched.zones: Side.iphone})![Matched.zones],
        withOwn,
      );
    });
  });

  group('after that', () {
    const nothing = saysNothing;
    for (final (name, iphone, mac, agreed, applies) in [
      ('changed on the iPhone', at(5, 71.0), at(900, 70.0), 70.0, 71.0),
      ('changed on the Mac', at(900, 70.0), at(5, 71.0), 70.0, 71.0),
      ('removed on the iPhone', at(5, null), at(900, 70.0), 70.0, null),
      ('removed on the Mac', at(900, 70.0), at(5, null), 70.0, null),
      ('added on the iPhone', at(5, 71.0), at(900, null), null, 71.0),
      ('added on the Mac', at(900, null), at(5, 71.0), null, 71.0),
      ('both, the iPhone later', at(20, 71.0), at(10, 72.0), 70.0, 71.0),
      ('both, the Mac later', at(10, 71.0), at(20, 72.0), 70.0, 72.0),
      ('both, removed later here', at(20, null), at(10, 72.0), 70.0, null),
      ('both, removed later there', at(10, 71.0), at(20, null), 70.0, null),
      ('both, removed earlier here', at(10, null), at(20, 72.0), 70.0, 72.0),
      ('both at the same time', at(10, 71.0), at(10, 72.0), 70.0, 72.0),
      ('both the same', at(10, 71.0), at(20, 71.0), 70.0, 71.0),
      // The clock of the iPhone is ahead, that of the Mac by less.
      ('both in the future', at(5000, 71.0), at(2000, 72.0), 70.0, 72.0),
      ('both, unknown there', at(10, 71.0), at(null, 72.0), 70.0, 71.0),
      ('an empty iPhone', nothing, at(5, 70.0), 70.0, 70.0),
      ('an empty Mac', at(5, 70.0), nothing, 70.0, 70.0),
      ('both empty', nothing, nothing, 70.0, null),
    ]) {
      test(name, () => expect(weightOf(iphone, mac, agreed: agreed), applies));
    }
  });

  group('heart rates that do not go together', () {
    const maximum = Matched.maximumHeartRate;
    const resting = Matched.restingHeartRate;

    test('are those of the Mac the first time', () {
      final compared = compare({maximum: at(900, 105)}, {resting: at(5, 110)});
      expect(compared.differences, isEmpty);
      final agreed = compared.agreedWith(const {})!;
      expect((agreed[maximum], agreed[resting]), (null, 110));
      // Then nothing of the iPhone is taken over, and the screen does not say so.
      expect(compared.onlyOn(Side.iphone), isEmpty);
      expect(compared.onlyOn(Side.mac), [resting]);
    });

    test('are those of the side that changed one last', () {
      for (final (iphone, mac, pair) in [
        (20, 10, (105, 60)),
        (10, 20, (180, 110)),
      ]) {
        final agreed = compare(
          {maximum: at(iphone, 105), resting: at(1, 60)},
          {maximum: at(1, 180), resting: at(mac, 110)},
          agreed: {maximum: 180, resting: 60},
        ).agreedWith(const {})!;
        expect((agreed[maximum], agreed[resting]), pair);
      }
    });

    test('cannot be chosen', () {
      final compared = compare(
        {maximum: at(1, 105), resting: at(1, 60)},
        {maximum: at(1, 180), resting: at(1, 110)},
      );
      Map<Matched, Object?>? choose(Side a, Side b) =>
          compared.agreedWith({maximum: a, resting: b});
      expect(choose(Side.iphone, Side.mac), isNull);
      expect(choose(Side.iphone, Side.iphone), isNotNull);
      expect(choose(Side.mac, Side.mac), isNotNull);
      expect(choose(Side.mac, Side.iphone), isNotNull);
    });
  });

  group('what the Mac says', () {
    final today = DateTime(2030, 5, 20);
    Object? taken(Matched matched, Object? value) =>
        Profile(today: today)
            .compare({matched: at(5, value)}, now: now)
            .agreedWith(const {})![matched];

    test('counts as far as it could be entered here', () {
      expect(taken(Matched.weight, 72.26), 72.3);
      expect(taken(Matched.weight, 500.0), isNull);
      expect(taken(Matched.birthday, DateTime(2040)), isNull);
      expect(taken(Matched.sex, Sex.other), isNull);
      expect(taken(Matched.maximumHeartRate, 20), isNull);
      expect(
        taken(Matched.zones, const ZoneChoice(ZoneMethod.custom, [5, 4])),
        isNull,
      );
      expect(taken(Matched.zones, const ZoneChoice(ZoneMethod.custom)), isNull);
      expect(
        taken(Matched.zones, const ZoneChoice(ZoneMethod.karvonen, [5, 4])),
        const ZoneChoice(ZoneMethod.karvonen),
      );
    });

    test('counts without heart rates that contradict each other', () {
      final agreed = Profile(today: today)
          .compare({
            Matched.maximumHeartRate: at(5, 105),
            Matched.restingHeartRate: at(5, 110),
          }, now: now)
          .agreedWith(const {})!;
      expect(agreed[Matched.maximumHeartRate], 105);
      expect(agreed[Matched.restingHeartRate], isNull);
    });

    test('does not remove anything here if it could not be entered', () {
      final compared = Profile(
        today: today,
        entered: const {Detail.weight: 70.0},
        matching: const Matching(isOn: true, agreed: {Matched.weight: 70.0}),
      ).compare({Matched.weight: at(500, 500.0)}, now: now);
      expect(compared.agreedWith(const {})![Matched.weight], 70.0);
    });
  });

  test('goes through JSON and back', () {
    for (final (matched, value, json) in [
      (Matched.birthday, DateTime(1980, 6, 2), '1980-06-02'),
      (Matched.sex, Sex.female, 'female'),
      (Matched.weight, 70.5, 70.5),
      (Matched.maximumHeartRate, 180, 180),
      (
        Matched.zones,
        const ZoneChoice(ZoneMethod.custom, [1, 2]),
        {
          'method': 'custom',
          'bounds': [1, 2],
        },
      ),
      (
        Matched.zones,
        const ZoneChoice(ZoneMethod.percentMax),
        {'method': 'percentMax', 'bounds': null},
      ),
      (Matched.weight, null, null),
    ]) {
      expect(matched.toJson(value), json);
      expect(matched.fromJson(json), value);
    }
    expect(
      () => Matched.zones.fromJson({'method': 'new', 'bounds': null}),
      throwsFormatException,
    );
  });
}
