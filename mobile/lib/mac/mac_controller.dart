import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../gear/gear_controller.dart';
import '../gear/gear_store.dart';
import '../gear/gear_sync.dart';
import '../goals/goals.dart';
import '../goals/goals_controller.dart';
import '../health/health_controller.dart';
import '../health/health_source.dart';
import '../health/health_store.dart';
import '../health/model.dart';
import '../profile/matching.dart';
import '../profile/profile_controller.dart';
import '../segments/segment_store.dart';
import '../segments/segments_controller.dart';
import '../training/plan.dart' show linkTo;
import '../training/training_controller.dart';
import 'daily_store.dart';
import 'daily_sync.dart';
import 'details_match.dart' as details_match;
import 'details_match.dart' show Choices;
import 'entry_store.dart';
import 'entry_sync.dart';
import 'mac_link.dart';
import 'mac_store.dart';
import 'mac_sync.dart';

/// How an exchange with the Mac ended.
sealed class SyncOutcome {
  const SyncOutcome();
}

class SyncDone extends SyncOutcome {
  const SyncDone(
    this.exchanged, {
    this.details = DetailsMatch.off,
    this.hasGoals = true,
    this.hasGear = true,
    this.hasTraining = true,
    this.isTrainingTold = true,
    this.hasSegments = true,
    this.hasDailyValues = true,
  });

  final Exchanged exchanged;
  final DetailsMatch details;

  /// Whether the goals are the same on both now, with the numbers of the Mac. Otherwise what is
  /// missing follows with the next exchange.
  final bool hasGoals;

  /// The same for the shoes and bikes, and for what was done with them.
  final bool hasGear;

  /// The same for the training plans and their sessions.
  final bool hasTraining;

  /// Whether the Mac took all of them. Without an error some can still wait, such as a session for
  /// its run.
  final bool isTrainingTold;

  /// Whether the segments are those the Mac has now.
  final bool hasSegments;

  /// Whether the Mac has the daily values it is to have.
  final bool hasDailyValues;

  /// Whether nothing is left to exchange, apart from the [details].
  bool get isComplete =>
      exchanged.failed == 0 &&
      hasGoals &&
      hasGear &&
      hasTraining &&
      isTrainingTold &&
      hasSegments &&
      hasDailyValues;
}

/// How the last match of the details went.
enum DetailsMatch {
  /// It is turned off, or was not tried yet.
  off,
  done,

  /// The user has to choose first, see [MacController.comparison].
  differs,

  /// The Mac does not know about it, as its app is older, or had an error.
  failed,
}

class MacNotReached extends SyncOutcome {
  const MacNotReached();
}

/// This iPhone was disconnected on the Mac.
class DisconnectedByMac extends SyncOutcome {
  const DisconnectedByMac();
}

/// Without knowing what is in Apple Health nothing is exchanged.
class HealthNotRead extends SyncOutcome {
  const HealthNotRead();
}

class SyncFailed extends SyncOutcome {
  const SyncFailed();
}

/// Knows the paired Mac, exchanges activities, gear, goals and training with it, takes over its segments,
/// matches the details, and sends the daily values if the user wants that.
class MacController extends ChangeNotifier {
  MacController({
    required this.health,
    required this.profile,
    required this._source,
    required HealthStore healthStore,
    required this.access,
    this.background = Isolate.run,
    this._readAll,
  }) : _healthStore = healthStore,
       _store = MacStore(healthStore),
       _entries = EntryStore(healthStore),
       _gear = GearStore(healthStore),
       _segments = SegmentStore(healthStore),
       _daily = DailyStore(healthStore) {
    goals.addListener(notifyListeners);
    gear.addListener(notifyListeners);
    training.addListener(notifyListeners);
    segments.addListener(notifyListeners);
  }

  /// How long the Mac is looked for before it counts as not reached.
  static const _patience = Duration(seconds: 6);

  final HealthController health;
  final ProfileController profile;
  final HealthSource _source;
  final HealthStore _healthStore;
  final MacStore _store;
  final EntryStore _entries;
  final GearStore _gear;
  final SegmentStore _segments;
  final DailyStore _daily;
  final MacAccess access;
  final Background background;

  /// Reads all there is to read before an exchange, if that is more than Apple Health.
  final Future<void> Function()? _readAll;

  Future<void>? _opening;
  PairedMac? _mac;
  bool get isPaired => _mac != null;

  /// The last complete exchange with the paired Mac.
  DateTime? get syncedAt => _syncedAt;
  DateTime? _syncedAt;

  /// The goals, with or without a paired Mac. A change is exchanged at once, if it is within reach.
  late final goals = GoalsController(
    health,
    _healthStore,
    isPaired: () => isPaired,
    onEdited: () => unawaited(sync()),
  );

  /// The shoes and bikes, as [goals].
  late final gear = GearController(
    health,
    _healthStore,
    isPaired: () => isPaired,
    onEdited: () => unawaited(sync()),
  );

  /// The training plans, as [goals].
  late final training = TrainingController(
    health,
    profile,
    _healthStore,
    isPaired: () => isPaired,
    onGoalAdded: goals.load,
    onEdited: () => unawaited(sync()),
  );

  /// The segments of the Mac, also after it was disconnected.
  late final segments = SegmentsController(health, _healthStore);

  /// Whether the user lets the paired Mac have the daily values.
  bool get sendsDailyValues => _sendsDailyValues;
  bool _sendsDailyValues = false;

  /// Whether it may have some.
  bool get mayHaveDailyValues => _mayHaveDailyValues;
  bool _mayHaveDailyValues = false;

  /// Whether those it has are still to be deleted.
  bool get isToDeleteDailyValues => _isToDeleteDailyValues;
  bool _isToDeleteDailyValues = false;

  /// Whether its app was too old for them at the last exchange.
  bool get isTooOldForDailyValues => _isTooOldForDailyValues;
  bool _isTooOldForDailyValues = false;

  /// Whether the paired Mac has the goals as they are here.
  bool get hasSyncedGoals =>
      goals.isShared &&
      goals.isTold &&
      _syncedAt != null &&
      switch (_outcome) {
        SyncDone(:final hasGoals) => hasGoals,
        _ => true,
      };

  /// Whether it has the training plans as they are here.
  bool get hasSyncedTraining =>
      training.isShared &&
      training.isTold &&
      _syncedAt != null &&
      switch (_outcome) {
        SyncDone(:final hasTraining) => hasTraining,
        _ => true,
      };

  /// How the last exchange since the app started ended. Null before it, and if the iPhone was
  /// locked meanwhile: then it is still to come.
  SyncOutcome? get outcome => _outcome;
  SyncOutcome? _outcome;

  /// Whether Apple Health is read for an exchange, or one is running.
  bool get isSyncing => _syncing > 0;
  int _syncing = 0;

  Future<void> _last = Future.value();

  /// The connection of the running exchange.
  MacLink? _link;

  /// The one of a match on its own, which does not wait for the activities.
  MacLink? _matchLink;
  Future<void> _lastMatch = Future.value();

  DetailsMatch get details => _details;
  DetailsMatch _details = DetailsMatch.off;

  /// In what iPhone and Mac differ as long as the user has to choose, else null.
  Comparison? get comparison => _comparison;
  Comparison? _comparison;

  /// Reads which Mac is paired, what is kept on both, and its segments.
  Future<void> open() => _opening ??= () async {
    try {
      _mac = await access.keychain.read();
      _syncedAt = await _store.syncedAt();
    } on Exception {
      // The keychain can be locked; asked again the next time.
      _opening = null;
    }
    try {
      await goals.load();
      await gear.load();
      await training.load();
      await segments.load();
      await _loadDaily();
    } on Exception {
      _opening = null;
    }
    notifyListeners();
  }();

  /// Reads Apple Health and the providers, and exchanges what is new. Null without a paired Mac, and like [outcome].
  Future<SyncOutcome?> readAndSync() => _shown(() async {
    await (_readAll ?? health.refresh)();
    return sync();
  });

  /// Exchanges what is new, after a running exchange if there is one: that may have begun before
  /// the last read of Apple Health.
  Future<SyncOutcome?> sync() {
    final next = _last.then((_) => _sync());
    _last = next;
    return next;
  }

  Future<T> _shown<T>(Future<T> Function() work) async {
    _syncing++;
    notifyListeners();
    try {
      return await work();
    } finally {
      _syncing--;
      notifyListeners();
    }
  }

  Future<SyncOutcome?> _sync() async {
    await open();
    final mac = _mac;
    if (mac == null) return null;
    return _shown(() async {
      final outcome = await _exchange(mac);
      _link = null;
      // It can have been disconnected meanwhile.
      if (_mac != mac) return null;
      if (outcome is DisconnectedByMac) {
        try {
          await _forget();
        } on Exception {
          // If the keychain still has the Mac, it gives the same answer after the next start.
        }
      }
      return _outcome = outcome;
    });
  }

  Future<SyncOutcome?> _exchange(PairedMac mac) => _reaching(mac, (link) async {
    _link = link;
    try {
      // First, as the activities can take long.
      final details = await _match(link);
      // Before the Mac hears of a run deleted here: it takes the run off its session then, and as the
      // later change that would win over what was entered here before.
      if (await _entries.untold(EntryKind.sessions) != 0 &&
          (await _store.deletionsToTell()).isNotEmpty) {
        // The Mac forgets the goal of a plan that comes first.
        await _exchangeGoals(link);
        await _exchangeTraining(link);
      }
      final exchanged = await MacSync(
        source: _source,
        health: _healthStore,
        store: _store,
        link: link,
        now: health.now,
        background: background,
      ).run();
      // After the activities, as the choices are about them.
      final hasGear = await _exchangeGear(link);
      // Then these, as what was just exchanged counts.
      final hasGoals = await _exchangeGoals(link);
      // Then the plans, which refer to goals, and their sessions, which refer to activities.
      final hasTraining = await _exchangeTraining(link);
      return SyncDone(
        exchanged,
        details: details,
        hasGear: hasGear,
        hasGoals: hasGoals,
        hasTraining: hasTraining,
        isTrainingTold: training.isTold,
        // The Mac has searched the activities it just got.
        hasSegments: await _getSegments(link),
        hasDailyValues: await _sendDailyValues(link),
      );
    } finally {
      link.close();
      // Also what was exchanged before it was interrupted.
      _syncedAt = await _store.syncedAt();
      await health.reload();
    }
  });

  /// Exchanges the shoes and bikes and what was done with them. Returns as [_exchangeGoals].
  Future<bool> _exchangeGear(MacLink link) async {
    var worked = false;
    try {
      worked = await exchangeGear(_entries, _gear, link);
    } on MacUnreachable {
      // What was exchanged until then is shown.
    } on MacRefusal catch (refusal) {
      if (refusal.notPaired) rethrow;
    }
    await gear.load();
    return worked;
  }

  /// Exchanges the goals and gets the numbers for them. Returns whether that worked; the activities
  /// are exchanged anyway.
  Future<bool> _exchangeGoals(MacLink link) async {
    var worked = false;
    try {
      final exchanged = await exchangeEntries(EntryKind.goals, _entries, link);
      await _store.setGoals(await link.goals());
      worked = exchanged;
    } on MacUnreachable {
      // What was exchanged until then is shown.
    } on MacRefusal catch (refusal) {
      if (refusal.notPaired) rethrow;
      if (refusal.isUnknown) {
        await _store.setGoals(null);
        worked = true;
      }
    }
    await goals.load();
    return worked;
  }

  /// Exchanges the plans, then their sessions. Returns as [_exchangeGoals].
  Future<bool> _exchangeTraining(MacLink link) async {
    var worked = false;
    try {
      await training.dropLostLinks();
      final plans = await exchangeEntries(EntryKind.plans, _entries, link);
      final sessions = await exchangeEntries(
        EntryKind.sessions,
        _entries,
        link,
        asOnMac: (session) async => switch (session['activity']) {
          {'source': final String source, 'id': final String id} => {
            ...session,
            'activity': linkTo(await _store.asOnMac(Origin(source, id))),
          },
          _ => session,
        },
      );
      worked = plans && sessions;
    } on MacUnreachable {
      // What was exchanged until then is shown.
    } on MacRefusal catch (refusal) {
      if (refusal.notPaired) rethrow;
    }
    await training.load();
    return worked;
  }

  /// Takes over the segments of the Mac. Returns whether that worked; also if its app is too old to
  /// hand them over.
  Future<bool> _getSegments(MacLink link) async {
    var worked = false;
    try {
      await _segments.replace(await link.segments(), at: health.now());
      worked = true;
    } on MacUnreachable {
      // Those from before are shown.
    } on MacRefusal catch (refusal) {
      if (refusal.notPaired) rethrow;
      worked = refusal.isUnknown;
    }
    await segments.load();
    return worked;
  }

  /// Returns whether the daily values are on the Mac as they are to be, also if its app is too old
  /// for them.
  Future<bool> _sendDailyValues(MacLink link) async {
    var worked = false;
    try {
      _isTooOldForDailyValues = !await exchangeDailyValues(
        health,
        _daily,
        link,
        // So that the Mac counts the same periods of it.
        stepsFrom: goals.firstDayOf(GoalMetric.steps),
        isOn: () => _sendsDailyValues,
      );
      worked = true;
    } on MacUnreachable {
      // The others follow with the next exchange.
    } on MacRefusal catch (refusal) {
      if (refusal.notPaired) rethrow;
    }
    await _loadDaily();
    return worked;
  }

  Future<void> _loadDaily() async {
    final (:isOn, :isToDelete, :mayBeThere) = await _daily.state();
    _sendsDailyValues = isOn;
    _isToDeleteDailyValues = isToDelete;
    _mayHaveDailyValues = mayBeThere;
  }

  /// Lets the paired Mac have the daily values, beginning at once, or stops that, also in a running
  /// exchange. What it has stays there until [deleteDailyValues].
  Future<void> setSendsDailyValues(bool sends) async {
    await _daily.setOn(sends);
    await _loadDaily();
    notifyListeners();
    if (sends) unawaited(sync());
  }

  /// Deletes the daily values on the Mac, with the next exchange if it is not within reach.
  Future<void> deleteDailyValues() async {
    await _daily.setToDelete();
    await _loadDaily();
    notifyListeners();
    unawaited(sync());
  }

  /// Lets the details be matched, beginning at once, or stops that: both keep what they have.
  Future<SyncOutcome?> setMatches(bool matches) async {
    await profile.setMatches(matches);
    _forgetMatch();
    notifyListeners();
    if (!matches) return null;
    // Without knowing what Apple Health has the details would look emptier than they are.
    if (health.readAt == null) await health.refresh();
    return matchDetails();
  }

  /// Matches only the details, with the sides the user chose where they differ. It worked if
  /// [details] is [DetailsMatch.done] then. Null without a paired Mac, and while the iPhone is
  /// locked.
  Future<SyncOutcome?> matchDetails([Choices choices = const {}]) async {
    await open();
    final mac = _mac;
    if (mac == null) return null;
    final outcome = await _reaching(mac, (link) async {
      _matchLink = link;
      try {
        return SyncDone(const (
          sent: 0,
          received: 0,
          deleted: 0,
          failed: 0,
        ), details: await _match(link, choices));
      } finally {
        link.close();
        _matchLink = null;
      }
    });
    if (_mac != mac) return null;
    // The exchange gets the same answer, and forgets the Mac.
    return outcome is DisconnectedByMac ? sync() : outcome;
  }

  /// One after the other: each starts from what the one before stored.
  Future<DetailsMatch> _match(MacLink link, [Choices choices = const {}]) {
    final next = _lastMatch.then((_) => _matchNow(link, choices));
    _lastMatch = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<DetailsMatch> _matchNow(MacLink link, Choices choices) async {
    // Details that cannot be read are not missing ones.
    await profile.open();
    if (!profile.profile.matching.isOn) return _details = DetailsMatch.off;
    try {
      _comparison = await details_match.matchDetails(
        profile,
        link,
        now: HealthStore.seconds(health.now()),
        choices: choices,
      );
      _details = !profile.profile.matching.isOn
          ? DetailsMatch.off
          : _comparison == null
          ? DetailsMatch.done
          : DetailsMatch.differs;
    } on MacRefusal catch (refusal) {
      if (refusal.notPaired) rethrow;
      // The activities can be exchanged all the same.
      _details = DetailsMatch.failed;
    }
    notifyListeners();
    return _details;
  }

  void _forgetMatch() {
    _comparison = null;
    _details = DetailsMatch.off;
  }

  /// Does [work] with a connection to [mac], if it can be reached, and says how that ended.
  Future<SyncOutcome?> _reaching(
    PairedMac mac,
    Future<SyncOutcome> Function(MacLink link) work,
  ) async {
    if (health.isWaiting) return null;
    if (health.error != null) return const HealthNotRead();
    try {
      final address = await _find(mac);
      // Disconnected during the search.
      if (_mac != mac) return null;
      return await work(
        access.connect(address, fingerprint: mac.fingerprint, token: mac.token),
      );
    } on MacUnreachable {
      return const MacNotReached();
    } on MacRefusal catch (refusal) {
      return refusal.notPaired ? const DisconnectedByMac() : const SyncFailed();
    } on HealthLocked {
      return null;
    } on Exception {
      return const SyncFailed();
    }
  }

  Future<MacAddress> _find(PairedMac mac) async {
    try {
      return await access.finder
          .search()
          .where((address) => address.id == mac.id)
          .timeout(_patience)
          .first;
    } on TimeoutException catch (error) {
      throw MacUnreachable(error);
    }
  }

  /// Keeps [mac] as the paired one and exchanges everything with it for the first time, also the
  /// details.
  Future<void> pair(PairedMac mac) async {
    await access.keychain.write(mac);
    await _store.begin();
    // The consent was for the Mac before, also if it came with a backup.
    await _loadDaily();
    await profile.setMatches(true);
    _forgetMatch();
    _mac = mac;
    _syncedAt = null;
    _outcome = null;
    await goals.load();
    await training.load();
    unawaited(readAndSync());
  }

  /// Forgets the Mac; what was exchanged stays on both.
  Future<void> disconnect() async {
    await access.keychain.delete();
    _outcome = null;
    await _forget();
  }

  Future<void> _forget() async {
    _mac = null;
    _syncedAt = null;
    _forgetMatch();
    notifyListeners();
    // Ends a running match and exchange, which must not store anything afterwards.
    _matchLink?.close();
    if (_link case final link?) {
      link.close();
      await _last;
    }
    await access.keychain.delete();
    await _store.forget();
    await _loadDaily();
    await profile.setMatches(false);
    _forgetMatch();
    await goals.load();
    await segments.load();
    await health.reload();
  }

  @override
  void dispose() {
    goals.dispose();
    gear.dispose();
    training.dispose();
    segments.dispose();
    super.dispose();
  }
}
