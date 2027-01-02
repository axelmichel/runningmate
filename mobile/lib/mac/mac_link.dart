import 'dart:async';

import '../goals/goals.dart';
import '../health/model.dart';
import '../profile/matching.dart';
import '../segments/segment.dart';
import 'entry_store.dart';
import 'mac_sync.dart' show Exchanged;

/// Where a Mac was found in the local network. [id] tells it from others: the first 16 hex digits
/// of its certificate's fingerprint. It can have several [hosts], not all within reach.
typedef MacAddress = ({String id, List<String> hosts, int port});

/// The Mac this iPhone is paired with: the SHA-256 of its certificate, by which it is recognised,
/// and the secret that lets the iPhone in.
class PairedMac {
  const PairedMac({
    required this.id,
    required this.fingerprint,
    required this.token,
  });

  final String id;
  final List<int> fingerprint;
  final List<int> token;
}

/// Finds Macs in the local network.
abstract interface class MacFinder {
  /// Every Mac that is announced, again when its address changes, until nobody listens.
  Stream<MacAddress> search();
}

/// Keeps the paired Mac in a safe place.
abstract interface class MacKeychain {
  Future<PairedMac?> read();
  Future<void> write(PairedMac mac);
  Future<void> delete();
}

/// Reaches the Mac at an address. Only the one whose certificate has the [fingerprint] is talked
/// to; without one, that is whoever answers first.
typedef ConnectToMac = MacLink Function(
  MacAddress address, {
  List<int>? fingerprint,
  List<int>? token,
});

/// What the app needs to reach a Mac; tests use fakes.
typedef MacAccess = ({
  MacFinder finder,
  MacKeychain keychain,
  ConnectToMac connect,
});

/// An activity on the Mac, as it lists it.
typedef MacActivity = ({
  Origin origin,
  DateTime start,
  String sport,
  int? distanceMeters,
  Duration duration,

  /// Unix seconds.
  int changed,
});

typedef MacDeletion = ({Origin origin, DateTime start});

/// [until] is where the next list begins, in seconds of the Mac's clock.
typedef MacChanges = ({
  int until,
  List<MacActivity> activities,
  List<MacDeletion> deleted,
});

enum MacAnswer { imported, replaced, unchanged, similar, needsRoute, deleted }

/// [kept] is the activity the Mac has instead of a [MacAnswer.similar] one.
typedef MacReply = ({MacAnswer answer, Origin? kept});

/// The Mac's side of a try of the code.
typedef MacProof = ({List<int> message, List<int> confirmation});

/// A detail to store on the Mac, null to remove it. It stays if it changed there since [seen], the
/// time of its last change when that was asked.
typedef DetailChange = ({Object? value, int? seen});

/// What an activity on the Mac was done with: the ID of the shoes or the bike, null for none, and when
/// that was chosen, in Unix seconds.
typedef MacGearChoice = ({Origin origin, String? gear, int changed});

/// A title, comment or corrected effect score, null if it was cleared, and when that was changed, in Unix seconds.
typedef CaptionText = ({String? text, int changed});

/// What is said about an activity on the Mac; a part that was never changed is missing.
typedef MacCaption = ({Origin origin, Map<CaptionPart, CaptionText> texts});

/// The parts of an exchange, in its order. The Mac knows them by these names.
enum SyncPhase {
  details,
  activities,
  gear,
  goals,
  training,
  segments,
  dailyValues,
}

/// How far an exchange is. [total] is 0 if there is nothing to count.
typedef SyncProgress = ({SyncPhase phase, int done, int total});

/// How an exchange ended: with everything, with something left for the next one, or before its end.
enum SyncEnd { complete, incomplete, interrupted }

/// How the daily values on the Mac stand.
enum DailyValuesState {
  /// The user does not want them there.
  off,
  sent,

  /// Its app does not know them.
  tooOld,
  failed,
}

/// What the Mac is told at the end; [days] is how many days of daily values it was sent so far.
typedef SyncResult = ({
  DateTime finishedAt,
  SyncEnd outcome,
  Exchanged counts,
  DailyValuesState dailyValues,
  int days,
});

/// The requests of ADR-0009, ADR-0015 to ADR-0018 and ADR-0023. Each can throw [MacUnreachable] and [MacRefusal].
abstract interface class MacLink {
  /// The SHA-256 of the Mac's certificate.
  Future<List<int>> fingerprint();

  /// Asks to be paired; returns the ID of the request.
  Future<String> beginPairing(String device, List<List<int>> messages);

  /// Null until a code was entered on the Mac.
  Future<MacProof?> proof(String request);

  /// Whether the Mac is convinced, too.
  Future<bool> confirm(String request, List<int> confirmation);

  /// What changed since, in seconds of the Mac's clock.
  Future<MacChanges> changes(int since);

  Future<String> fetch(Origin origin);
  Future<MacReply> send(
    Origin origin, {
    required int changed,
    required String tcx,
  });
  Future<void> delete(Origin origin, DateTime start);

  /// What the Mac says about the user.
  Future<Map<Matched, Said>> details();
  Future<void> changeDetails(Map<Matched, DetailChange> changes);

  /// The activities that count for the goals, as the Mac has them. With them come its goals, for
  /// which a Mac too old for [entries] has no other way.
  Future<MacGoals> goals();

  /// All the Mac has of a kind that is kept on both.
  Future<MacEntries> entries(EntryKind kind);

  /// The Mac keeps its own if that changed later, or was deleted.
  Future<void> sendEntry(EntryKind kind, Entry entry);
  Future<void> deleteEntry(EntryKind kind, String id);

  /// What was chosen for the activities, shoes for some and a bike for others.
  Future<List<MacGearChoice>> gearChoices();

  /// The Mac keeps its own if that was chosen later, or if it cannot use this one.
  Future<void> sendGearChoice(MacGearChoice choice);

  /// What the user said about the activities, as far as it was ever changed.
  Future<List<MacCaption>> captions();

  /// The Mac keeps its own of each part that was changed there as late or later.
  Future<void> sendCaption(MacCaption caption);

  /// All its segments by title, with the activities under the [Origin.key]s the Mac knows them by.
  Future<List<Segment>> segments();

  /// These take the place of what it has of the same days. [readAt] is when they were read.
  Future<void> sendDailyValues(DateTime readAt, List<WholeDay> days);

  /// Deletes all daily values it has.
  Future<void> deleteDailyValues();

  /// Whether someone asked for an exchange on the Mac. That is said once.
  Future<bool> wantsSync();

  /// Says how far the exchange with this ID is.
  Future<void> tellProgress(
    String id,
    DateTime startedAt,
    SyncProgress progress,
  );

  /// Says how it ended.
  Future<void> tellResult(String id, SyncResult result);

  void close();
}

/// The Mac does not answer: it is off, elsewhere, or not the one that is known.
class MacUnreachable implements Exception {
  const MacUnreachable([this.reason]);

  final Object? reason;

  @override
  String toString() => 'MacUnreachable: $reason';
}

/// The Mac answers a request with an error.
class MacRefusal implements Exception {
  const MacRefusal(this.status);

  /// The HTTP status.
  final int status;

  /// This iPhone is not, or no longer, paired.
  bool get notPaired => status == 401;

  /// The Mac does not have it. Its app can be too old to know the request.
  bool get isUnknown => status == 404;

  /// Another iPhone is paired.
  bool get taken => status == 409;

  /// Another try could work.
  bool get isTemporary => status >= 500;

  @override
  String toString() => 'MacRefusal: $status';
}
