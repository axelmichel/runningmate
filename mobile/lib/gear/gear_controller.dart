import 'dart:async';

import 'package:flutter/foundation.dart';

import '../health/health_controller.dart';
import '../health/health_store.dart';
import '../health/model.dart';
import '../health/values.dart';
import '../mac/entry_store.dart';
import 'gear.dart';
import 'gear_store.dart';

/// The shoes and bikes of the user, and which activity was done with them.
class GearController extends ChangeNotifier {
  GearController(
    this._health,
    HealthStore store, {
    required this._isPaired,
    required this._onEdited,
  }) : _entries = EntryStore(store),
       _store = GearStore(store) {
    _health.addListener(_followActivities);
  }

  final HealthController _health;
  final EntryStore _entries;
  final GearStore _store;
  final bool Function() _isPaired;

  /// Called after the user changed something, to tell the Mac.
  final VoidCallback _onEdited;

  Map<GearKind, List<Gear>> _all = const {};

  /// By the id of the activity.
  Map<String, Gear> _chosen = const {};

  /// By the ID of the shoes or the bike.
  Map<String, int> _meters = const {};

  /// What the choices were read for: another version of an activity can have taken its place since.
  List<Workout>? _activities;
  bool _isMatched = false;
  bool _isDisposed = false;

  /// Those of a kind in the order in which they came, also those not in use.
  List<Gear> of(GearKind kind) => _all[kind] ?? const [];

  int get count =>
      [for (final kind in GearKind.values) of(kind).length]
          .reduce((a, b) => a + b);

  /// Whether they are kept on a paired Mac, too.
  bool get isShared => _isPaired() && _isMatched;

  /// The kilometres of all activities done with [gear].
  double kilometers(Gear gear) => (_meters[gear.id] ?? 0) / 1000;

  Gear? chosenFor(Workout activity) => _chosen[activity.id];

  /// Whether to ask for them. The Mac counts every other sport as a walk and can have shoes for it.
  bool isAskedFor(Workout activity) =>
      sportFamily(activity.sport) != SportFamily.other ||
      chosenFor(activity) != null;

  /// What can be chosen for [activity]: all in use, and what it was done with.
  List<Gear> offeredFor(Workout activity) => [
    for (final gear in of(GearKind.of(activity.sport)))
      if (gear.isInUse || gear.id == chosenFor(activity)?.id) gear,
  ];

  /// Reads what is stored.
  Future<void> load() async {
    final activities = _health.allActivities;
    final all = {
      for (final kind in GearKind.values)
        kind: [
          for (final entry in await _entries.all(kind.entries))
            ?Gear.tryParse(kind, entry),
        ],
    };
    final choices = await _store.choices();
    final isMatched = await _entries.isMatched(EntryKind.shoes);
    if (_isDisposed) return;
    final byId = {
      for (final gear in all.values.expand((gear) => gear)) gear.id: gear,
    };
    _activities = activities;
    _all = all;
    _isMatched = isMatched;
    _chosen = {
      for (final MapEntry(key: activity, value: (:gear, changed: _))
          in choices.entries)
        activity: ?byId[gear],
    };
    final meters = <String, int>{};
    for (final activity in activities) {
      if (chosenFor(activity) case final gear?) {
        meters[gear.id] =
            (meters[gear.id] ?? 0) + (activity.distanceMeters ?? 0);
      }
    }
    _meters = meters;
    notifyListeners();
  }

  Future<void> _followActivities() async {
    if (identical(_activities, _health.allActivities)) return;
    try {
      await load();
    } on Exception {
      // Tried again when it says something the next time.
    }
  }

  /// Stores new shoes or a new bike, or changes [gear].
  Future<void> save(
    GearKind kind, {
    Gear? gear,
    required String name,
    required double? weight,
    required bool isInUse,
  }) {
    final value = {
      ...?gear?.value,
      'name': name.trim(),
      'weight': weight,
      'inUse': isInUse,
    };
    return _edit(
      () => gear == null
          ? _entries.add(kind.entries, value)
          : _entries.change(kind.entries, gear.id, value),
    );
  }

  /// The activities done with it have none then.
  Future<void> delete(Gear gear) =>
      _edit(() => _entries.delete(gear.kind.entries, gear.id));

  /// Says what [activity] was done with; null for no answer.
  Future<void> choose(Workout activity, Gear? gear) =>
      _edit(() => _store.choose(activity.id, gear?.id));

  Future<void> _edit(Future<void> Function() change) async {
    await change();
    await load();
    _onEdited();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _health.removeListener(_followActivities);
    super.dispose();
  }
}
