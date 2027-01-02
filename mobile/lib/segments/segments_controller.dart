import 'dart:async';

import 'package:flutter/foundation.dart';

import '../health/health_controller.dart';
import '../health/health_store.dart';
import '../health/model.dart';
import 'segment.dart';
import 'segment_store.dart';

/// The segments of the Mac with every pass over them, as of the last exchange.
class SegmentsController extends ChangeNotifier {
  SegmentsController(this._health, HealthStore store)
    : _store = SegmentStore(store) {
    _health.addListener(_followActivities);
  }

  final HealthController _health;
  final SegmentStore _store;

  StoredSegments _stored = (all: const [], at: null, isOfMac: false);

  /// What the passes were read for: another version of an activity can have taken its place since.
  List<Workout>? _activities;
  bool _isDisposed = false;

  /// By title, as on the Mac.
  List<Segment> get all => _stored.all;

  /// When they were handed over.
  DateTime? get at => _stored.at;

  /// Whether they are those of the paired Mac. Not so after disconnecting.
  bool get isOfMac => _stored.isOfMac;

  /// Null if the Mac deleted it.
  Segment? find(int id) => all.where((segment) => segment.id == id).firstOrNull;

  /// The passes in [activity], in the order in which they were done.
  List<Passed> passesIn(Workout activity) => passesOf(all, activity.id);

  /// The activity of a pass; null if only the Mac has it.
  Workout? activityOf(Effort effort) => _health.allActivities
      .where((activity) => activity.id == effort.activity)
      .firstOrNull;

  /// How many passes of the activities added since the app was last opened are among the fastest.
  int get newTrophies => [
    for (final segment in all)
      for (final effort in segment.efforts)
        if (effort.earnsTrophy && _health.newIds.contains(effort.activity))
          effort,
  ].length;

  /// Reads what is stored.
  Future<void> load() async {
    final activities = _health.allActivities;
    final stored = await _store.read();
    if (_isDisposed) return;
    _activities = activities;
    _stored = stored;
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

  @override
  void dispose() {
    _isDisposed = true;
    _health.removeListener(_followActivities);
    super.dispose();
  }
}
