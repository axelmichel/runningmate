import 'package:flutter/foundation.dart';

import '../health/daily.dart';
import '../health/health_controller.dart';
import '../health/health_source.dart';
import '../health/health_store.dart';
import '../health/model.dart';
import '../health/period.dart';
import 'matching.dart';
import 'profile.dart';
import 'profile_store.dart';
import 'zones.dart';

/// Over how many days the resting heart rate is averaged that is offered.
const _restingDays = 7;

/// Knows what the user entered or lets Apple Health fill, and changes it. A change is shown at once;
/// its future fails if it could not be stored, and then it is taken back.
class ProfileController extends ChangeNotifier {
  ProfileController({
    required this._health,
    required this._source,
    required HealthStore healthStore,
  }) : _store = ProfileStore(healthStore) {
    // It has the weight and the resting heart rate, and follows the clock.
    _health.addListener(notifyListeners);
  }

  final HealthController _health;
  final HealthSource _source;
  final ProfileStore _store;

  Future<void>? _opening;

  /// What was entered and chosen, without what [HealthController] has.
  late Profile _stored = Profile(today: _health.now());

  /// The last one that could be stored, to go back to.
  late Profile _saved = _stored;

  Profile get profile {
    final today = dayOf(_health.now());
    final history = _health.history;
    final weight = history.latest(HealthKind.weight, today);
    final resting = averageOf(
      history.measured(
        HealthKind.restingHeartRate,
        daysAfter(today, 1 - _restingDays),
        daysAfter(today, 1),
      ),
    );
    return Profile(
      today: today,
      entered: _stored.entered,
      health: {
        ..._stored.health,
        if (weight != null)
          Detail.weight: (
            // As exact as it can be entered.
            value: (weight.value * 10).round() / 10,
            day: weight.day,
          ),
        if (resting != null)
          Detail.restingHeartRate: (value: resting.round(), day: null),
      },
      fillsFromHealth: _stored.fillsFromHealth,
      chosenMethod: _stored.chosenMethod,
      customBounds: _stored.customBounds,
      changed: _stored.changed,
      removed: _stored.removed,
      matching: _stored.matching,
    );
  }

  int get _seconds => HealthStore.seconds(_health.now());

  /// Reads what is stored; asked again the next time if that fails.
  Future<void> open() => _opening ??= () async {
    try {
      _stored = _saved = await _store.read(_health.now());
      notifyListeners();
    } on Exception {
      _opening = null;
      rethrow;
    }
  }();

  Future<void> _change(Profile Function(Profile stored) change) async {
    // Saving replaces everything, so what is stored has to be known.
    await open();
    final changed = _stored = change(_stored);
    notifyListeners();
    try {
      await _store.save(changed);
      _saved = changed;
    } on Exception {
      _stored = _saved;
      notifyListeners();
      rethrow;
    }
  }

  /// Keeps [value] as entered, which takes precedence over Apple Health.
  Future<void> enter(Detail detail, Object value) => _change(
    (stored) => stored
        .copyWith(entered: {...stored.entered, detail: value})
        .noting([Matched.of(detail)], at: _seconds),
  );

  /// Uses what Apple Health has now. If it fills the detail, it is no longer an entered one and
  /// follows Apple Health.
  Future<void> takeOffered(Detail detail) async {
    final offered = profile.offered(detail);
    if (offered == null) return;
    if (!profile.fills(detail)) return enter(detail, offered.value);
    return _change(
      (stored) => stored
          .copyWith(entered: {...stored.entered}..remove(detail))
          .noting([Matched.of(detail)], at: _seconds),
    );
  }

  /// Leaves [detail] empty, also if Apple Health has a value.
  Future<void> remove(Detail detail) async {
    if (profile[detail] == null) return;
    return _change(
      (stored) => stored
          .copyWith(entered: {...stored.entered, detail: null})
          .noting([Matched.of(detail)], at: _seconds, isRemoved: true),
    );
  }

  /// Lets Apple Health fill what was not entered, also what was removed before, or stops that. iOS
  /// asks for access to birthday and sex only now. False if Apple Health could not be read.
  Future<bool> setFillsFromHealth(bool fills) async {
    await _change(
      (stored) => stored.copyWith(
        fillsFromHealth: fills,
        entered: fills
            ? ({...stored.entered}..removeWhere((_, value) => value == null))
            : null,
        health: fills ? null : const {},
      ),
    );
    if (!fills) return true;
    try {
      await _source.requestAccessToCharacteristics();
      await readHealth();
      return true;
    } on Exception {
      return false;
    }
  }

  /// Reads birthday and sex from Apple Health, if it fills what was not entered.
  Future<void> readHealth() async {
    await open();
    if (!_stored.fillsFromHealth) return;
    final (:birthday, :sex) = await _source.characteristics();
    // It can have been turned off meanwhile.
    if (!_stored.fillsFromHealth) return;
    // Without an answer, access can be missing: what was read before stays.
    final found = {
      ..._stored.health,
      if (birthday != null) Detail.birthday: (value: birthday, day: null),
      if (sex != null) Detail.sex: (value: sex, day: null),
    };
    if (mapEquals(found, _stored.health)) return;
    await _change((stored) => stored.copyWith(health: found));
  }

  /// The first own bounds are the suggested ones.
  Future<void> choose(ZoneMethod method) {
    final first = profile.boundsToBeginWith;
    return _change(
      (stored) => stored
          .copyWith(
            chosenMethod: method,
            customBounds: method == ZoneMethod.custom
                ? stored.customBounds ?? first
                : null,
          )
          .noting(const [Matched.zones], at: _seconds),
    );
  }

  /// Moves the upper bound of the zone at [index], as far as its neighbours allow.
  Future<void> moveBound(int index, int steps) => _change(
    (stored) => stored
        .copyWith(customBounds: stored.movedBounds(index, steps))
        .noting(const [Matched.zones], at: _seconds),
  );

  /// Deletes everything, also the zones, and no longer lets Apple Health fill anything. What was
  /// matched with the Mac is removed there, too, with the next match.
  Future<void> clear() => _change(
    (stored) => Profile(
      today: stored.today,
      matching: stored.matching,
    ).noting(Matched.values, at: _seconds, isRemoved: true),
  );

  /// Lets the details be matched with the Mac, from the beginning, or stops that.
  Future<void> setMatches(bool matches) =>
      _change((stored) => stored.copyWith(matching: Matching(isOn: matches)));

  /// Takes over what applies to both, see [Profile.agreeing], unless matching was turned off
  /// meanwhile.
  Future<void> agree(
    Map<Matched, Object?> agreed, {
    required Profile compared,
  }) => _change((stored) {
    if (!stored.matching.isOn) return stored;
    // With what Apple Health fills now, which is not stored here.
    return profile
        .agreeing(agreed, compared: compared, at: _health.now())
        .copyWith(health: stored.health);
  });

  @override
  void dispose() {
    _health.removeListener(notifyListeners);
    super.dispose();
  }
}
