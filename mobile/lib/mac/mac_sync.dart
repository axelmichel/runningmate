import 'dart:async';
import 'dart:math';

import '../health/health_reader.dart';
import '../health/health_source.dart';
import '../health/health_store.dart';
import '../health/model.dart';
import '../health/same_recording.dart';
import 'entry_sync.dart' show OnProgress;
import 'mac_link.dart';
import 'mac_store.dart';
import 'tcx.dart';

/// Does what takes long beside the app, so that it stays responsive.
typedef Background = Future<T> Function<T>(FutureOr<T> Function() work);

/// How many activities were exchanged. A version that takes the place of an older one counts, too.
typedef Exchanged = ({
  /// Taken by the Mac.
  int sent,
  int received,

  /// Deleted on one side and now on the other.
  int deleted,

  /// Could not be exchanged; the others were.
  int failed,
});

/// Before anything was, or if that is not known.
const Exchanged nothingExchanged = (
  sent: 0,
  received: 0,
  deleted: 0,
  failed: 0,
);

/// Exchanges activities with the Mac: those of Apple Health go there, those the iPhone does not
/// have come from there. The last change wins; deleting beats changing. What is done stays done if
/// it is interrupted, and the next exchange goes on.
class MacSync {
  MacSync({
    required this._source,
    required this._health,
    required this._store,
    required this._link,
    required this.now,
    required this.background,
    required this.onProgress,
  });

  final HealthSource _source;
  final HealthStore _health;
  final MacStore _store;
  final MacLink _link;
  final DateTime Function() now;

  final Background background;

  /// Called after each activity and deletion.
  final OnProgress onProgress;

  int _done = 0;
  int _total = 0;

  int _sent = 0;
  int _received = 0;
  int _deleted = 0;
  int _failed = 0;

  /// Whether the Mac could not hand over something for now.
  bool _incomplete = false;

  Future<Exchanged> run() async {
    final changes = await _link.changes(await _store.until() ?? 0);
    for (final (:origin, :start) in changes.deleted) {
      if (await _store.deleteAsOnMac(origin, start)) _deleted++;
    }
    final today = now();
    final lookAgain = DateTime(
      today.year,
      today.month,
      today.day - lateArrivalDays,
    );
    final deletions = await _store.deletionsToTell();
    final toSend = await _store.toSend(lookAgain: lookAgain);
    final onMac = {
      for (final listed in changes.activities) listed.origin.key: listed,
    };
    final own = {for (final activity in toSend) activity.origin.key};
    _done = changes.deleted.length;
    _total =
        _done +
        deletions.length +
        toSend.length +
        changes.activities
            .where((listed) => !own.contains(listed.origin.key))
            .length;
    if (_total > 0) onProgress(_done, _total);
    final gone = <String>{};
    for (final (:origin, :macKey, :start, :wasThere) in deletions) {
      await _each(() async {
        // The other way round a failure would be forgotten: the Mac lists what it was told.
        if (macKey != null) await _link.delete(Origin.of(macKey), start);
        await _link.delete(origin, start);
        await _store.setTold(origin);
        // Two copies are one recording on the Mac.
        if (wasThere && gone.add(macKey ?? origin.key)) _deleted++;
      });
    }
    for (final activity in toSend) {
      final listed = onMac.remove(activity.origin.key);
      await _each(() => _send(activity, listed, changes.activities));
    }
    for (final listed in changes.activities) {
      if (!onMac.containsKey(listed.origin.key)) continue;
      await _each(() async {
        await _receive(listed);
        final own = await _store.find(listed.origin);
        if (own == null) return;
        // Something the Mac lacks can have been found only now.
        await _send(own.activity, null, changes.activities);
      });
    }
    await _store.setSynced(now(), until: _incomplete ? null : changes.until);
    return (
      sent: _sent,
      received: _received,
      deleted: _deleted,
      failed: _failed,
    );
  }

  /// An error with one activity does not keep the others from being exchanged.
  Future<void> _each(Future<void> Function() exchange) async {
    try {
      await exchange();
    } on MacRefusal catch (refusal) {
      if (refusal.notPaired) rethrow;
      _failed++;
      _incomplete |= refusal.isTemporary;
    } on MacUnreachable {
      rethrow;
    } on HealthLocked {
      rethrow;
    } catch (_) {
      // Also an error in the app, such as something it cannot store: tried again the next time.
      _failed++;
      _incomplete = true;
    }
    onProgress(++_done, _total);
  }

  /// Sends [stored] if there is something new. [listed] is what the Mac changed of it: that is
  /// received first, unless the change of the iPhone is later.
  Future<void> _send(
    Workout stored,
    MacActivity? listed,
    List<MacActivity> onMac,
  ) async {
    var activity = await readDetails(_source, _health, stored);
    if (listed != null && !await _receive(listed)) return;
    final before = await _store.find(activity.origin);
    if (before == null) return;
    // Both have it from the same provider, and only the Mac can change it: its version stays.
    if (listed != null && activity.origin.source != Origin.health) {
      return _store.setState(
        activity.id,
        MacState.there,
        changed: before.changed,
      );
    }
    final changed = max(before.changed, before.found ?? 0);
    // Often the details were just looked for again.
    if (changed <= (before.macChanged ?? -1)) return;
    if (listed != null) {
      activity = await readDetails(_source, _health, before.activity);
    }
    Future<void> note(MacState state, {DateTime? at, String? macKey}) => _store
        .setState(activity.id, state, changed: changed, at: at, macKey: macKey);
    if (!goesToMac(activity)) return note(MacState.noRoute);
    final MacReply reply;
    try {
      reply = await _link.send(
        activity.origin,
        changed: changed,
        tcx: await _write(background, activity),
      );
    } on MacRefusal catch (refusal) {
      // Asking again would not help until it changes.
      if (!refusal.isTemporary && !refusal.notPaired) {
        await note(MacState.refused);
      }
      rethrow;
    }
    switch (reply.answer) {
      case MacAnswer.imported || MacAnswer.replaced:
        await note(MacState.there, at: now());
        _sent++;
      case MacAnswer.needsRoute:
        await note(MacState.needsRoute, at: now());
        _sent++;
      case MacAnswer.unchanged:
        await note(MacState.there);
      case MacAnswer.similar:
        final kept = reply.kept!;
        await (await _isSameRecording(activity, kept, onMac)
            ? note(MacState.there, macKey: kept.key)
            : note(MacState.similar));
      case MacAnswer.deleted:
        if (await _store.deleteAsOnMac(activity.origin, activity.start)) {
          _deleted++;
        }
    }
  }

  /// The Mac calls every activity of a day with the same distance similar: the way to work and the
  /// way back, too. Only one from the same time is the same.
  Future<bool> _isSameRecording(
    Workout activity,
    Origin kept,
    List<MacActivity> onMac,
  ) async {
    for (final listed in onMac) {
      if (listed.origin.key == kept.key) {
        return startsMatch(activity.start, listed.start);
      }
    }
    try {
      final track = await _read(background, await _link.fetch(kept));
      return startsMatch(activity.start, track.start);
    } on FormatException {
      return false;
    }
  }

  /// Stores what the Mac has if that is newer. Returns false if it cannot be read.
  Future<bool> _receive(MacActivity listed) async {
    if (await _store.isDeleted(listed.origin, listed.start)) return true;
    var own = await _store.find(listed.origin);
    if (own != null &&
        (own.macKey != null ||
            listed.changed <= own.changed ||
            listed.changed <= (own.macChanged ?? 0))) {
      return true;
    }
    final Track track;
    try {
      track = await _read(background, await _link.fetch(listed.origin));
    } on FormatException {
      _failed++;
      return false;
    }
    var activity = own?.activity;
    var isSame = false;
    List<HeartRatePoint>? lacking;
    if (activity != null && activity.inHealth) {
      activity = await readDetails(_source, _health, activity);
      // That can have found something.
      own = await _store.find(listed.origin);
      final macChanged = own?.macChanged;
      // Otherwise the Mac had the heart rate, and it was removed there.
      final neverHadIt = macChanged == null || (own?.found ?? 0) > macChanged;
      if (neverHadIt &&
          track.heartRate.isEmpty &&
          activity.heartRate.isNotEmpty) {
        lacking = activity.heartRate;
        activity = activity.withDetails(activity.route, const []);
      }
      isSame = await _isSameTrack(background, activity, track);
    }
    if (await _store.receive(
      listed,
      track,
      at: now(),
      sameTrack: isSame,
      lacking: lacking,
    )) {
      _received++;
    }
    return true;
  }
}

// Not in the class: what runs in the background takes along everything it can see.

Future<String> _write(Background background, Workout activity) =>
    background(() => writeTcx(activity));

Future<Track> _read(Background background, String tcx) =>
    background(() => readTcx(tcx));

/// Whether [track] is what the iPhone sends for [activity].
Future<bool> _isSameTrack(
  Background background,
  Workout activity,
  Track track,
) => background(() => sameTrack(readTcx(writeTcx(activity)), track));
