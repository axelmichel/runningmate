/// Which activities were added since the app was last opened.
library;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'health_source.dart';
import 'model.dart';

/// A return after less than this in the background is not a new opening.
const shortAbsence = Duration(minutes: 30);

/// Apple Health has nothing that starts before this.
final _beginning = DateTime(1970);

/// Remembers which activities the app has seen. An opening takes note of those; what is seen
/// later and was not among them is new until the next opening. Nothing is new before all of Apple
/// Health was read once, as older activities could not be told from added ones. All of it is
/// stored, as iOS can end the app during a short absence.
class NewActivities extends ChangeNotifier {
  NewActivities(this.source, {this.now = DateTime.now}) {
    _ready = _start();
  }

  final HealthSource source;
  final DateTime Function() now;

  /// The ids of every activity seen so far.
  static const _knownKey = 'knownActivities';

  /// Those of them seen before the last opening; missing while there is nothing to compare with.
  static const _beforeKey = 'activitiesBeforeOpening';

  /// Set once all of Apple Health was read, so that the ids seen are not only those of a month.
  static const _allSeenKey = 'allActivitiesSeen';

  /// When the app went to the background; missing while it is shown.
  static const _leftKey = 'leftAt';

  late final Future<SharedPreferences> _ready;

  /// The ids of the new activities.
  Set<String> get ids => _ids;
  Set<String> _ids = const {};

  Future<SharedPreferences> _start() async {
    final stored = await SharedPreferences.getInstance();
    _show(stored);
    return stored;
  }

  /// The app is shown, after a start or from the background.
  void _show(SharedPreferences stored) {
    final left = stored.getInt(_leftKey);
    stored.remove(_leftKey);
    final opening =
        left == null ||
        now().difference(DateTime.fromMillisecondsSinceEpoch(left)) >=
            shortAbsence;
    if (opening && (stored.getBool(_allSeenKey) ?? false)) {
      stored.setStringList(_beforeKey, stored.getStringList(_knownKey)!);
    }
    _compare(stored);
  }

  void _compare(SharedPreferences stored) {
    final before = stored.getStringList(_beforeKey)?.toSet();
    final ids = before == null
        ? const <String>{}
        : stored.getStringList(_knownKey)!.toSet().difference(before);
    if (setEquals(ids, _ids)) return;
    _ids = ids;
    notifyListeners();
  }

  /// The app goes to the background.
  Future<void> leave() async {
    final at = now().millisecondsSinceEpoch;
    await (await _ready).setInt(_leftKey, at);
  }

  /// The app comes back from the background.
  Future<void> comeBack() async => _show(await _ready);

  /// Looks for activities that were not seen yet in all of Apple Health: an old one can have been
  /// added too. A failed read changes nothing.
  Future<void> read() async {
    final List<Workout> found;
    try {
      found = await source.workouts(
        _beginning,
        now().add(const Duration(days: 1)),
      );
    } on Exception {
      return;
    }
    await see(found);
    // Apple Health also answers with nothing when it may not be read.
    if (found.isNotEmpty) await (await _ready).setBool(_allSeenKey, true);
  }

  /// Takes note of activities that were read.
  Future<void> see(List<Workout> activities) async {
    final stored = await _ready;
    if (activities.isEmpty) return;
    await stored.setStringList(_knownKey, [
      ...{
        ...?stored.getStringList(_knownKey),
        for (final activity in activities) activity.id,
      },
    ]);
    _compare(stored);
  }
}
