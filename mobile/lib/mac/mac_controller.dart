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
import 'captions.dart';
import 'daily_store.dart';
import 'daily_sync.dart';
import 'details_match.dart' as details_match;
import 'details_match.dart' show Choices;
import 'entry_store.dart';
import 'entry_sync.dart';
import 'mac_link.dart';
import 'mac_store.dart';
import 'mac_sync.dart';
import 'sync_report.dart';

/// How an exchange with the Mac ended.
sealed class SyncOutcome {
  const SyncOutcome();
}

/// How the daily values on the paired Mac stand: of how many days it was sent some, and when it last took
/// some. Without any day [DailyValuesState.sent] says that they are still to be sent.
typedef DailyValuesOnMac = ({
  DailyValuesState state,
  int days,
  DateTime? lastSentAt,
});

/// What is exchanged after the activities, in this order. Each is exchanged even if one before failed.
enum SyncStep { captions, gear, goals, training, segments, dailyValues }

class SyncDone extends SyncOutcome {
  const SyncDone(
    this.exchanged, {
    this.details = DetailsMatch.off,
    this.failed = const {},
    this.isTrainingTold = true,
    this.dailyValues = (state: DailyValuesState.off, days: 0, lastSentAt: null),
  });

  final Exchanged exchanged;
  final DetailsMatch details;

  /// The steps that did not work.
  final Set<SyncStep> failed;

  /// Whether the goals are the same on both now, with the numbers of the Mac. Otherwise what is
  /// missing follows with the next exchange.
  bool get hasGoals => !failed.contains(SyncStep.goals);

  /// The same for the shoes and bikes, and for what was done with them.
  bool get hasGear => !failed.contains(SyncStep.gear);

  /// The same for the training plans and their sessions.
  bool get hasTraining => !failed.contains(SyncStep.training);

  /// Whether the Mac took all of them. Without an error some can still wait, such as a session for
  /// its run.
  final bool isTrainingTold;

  /// Whether the segments are those the Mac has now.
  bool get hasSegments => !failed.contains(SyncStep.segments);

  /// How the daily values stood then.
  final DailyValuesOnMac dailyValues;

  /// Whether the Mac has the daily values it is to have. Its app can be too old for them.
  bool get hasDailyValues =>
      !failed.contains(SyncStep.dailyValues) &&
      dailyValues.state != DailyValuesState.tooOld;

  /// Whether nothing is left to exchange, apart from the [details].
  bool get isComplete =>
      exchanged.failed == 0 &&
      failed.isEmpty &&
      hasDailyValues &&
      isTrainingTold;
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
  const MacNotReached({this.wasFound = false});

  /// Whether it was found in the network, but did not answer, or not to the end.
  final bool wasFound;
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
  }) : _healthStore = healthStore,
       _store = MacStore(healthStore),
       _entries = EntryStore(healthStore),
       _captions = CaptionStore(healthStore),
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
  final CaptionStore _captions;
  final GearStore _gear;
  final SegmentStore _segments;
  final DailyStore _daily;
  final MacAccess access;
  final Background background;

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

  /// Changes these parts of what the user says about [activity], and tells the Mac.
  Future<void> describe(
    Workout activity,
    Map<CaptionPart, String> typed,
  ) async {
    await _captions.change(activity.id, typed);
    await health.showEdited();
    unawaited(sync());
  }

  /// Whether the user lets the paired Mac have the daily values.
  bool get sendsDailyValues => _sendsDailyValues;
  bool _sendsDailyValues = false;

  /// Whether it may have some.
  bool get mayHaveDailyValues => _mayHaveDailyValues;
  bool _mayHaveDailyValues = false;

  /// Whether those it has are still to be deleted.
  bool get isToDeleteDailyValues => _isToDeleteDailyValues;
  bool _isToDeleteDailyValues = false;

  /// Whether its app was too old for them the last time, also before the app was started.
  bool _isTooOldForDailyValues = false;
  int _daysSent = 0;
  DateTime? _daysSentAt;

  /// How they stand on the paired Mac, as of the last exchange.
  DailyValuesOnMac get dailyValues => _dailyValues(
    hasFailed: switch (_outcome) {
      SyncDone(:final failed) => failed.contains(SyncStep.dailyValues),
      _ => false,
    },
  );

  DailyValuesOnMac _dailyValues({required bool hasFailed}) => (
    state: !_sendsDailyValues
        ? DailyValuesState.off
        : _isTooOldForDailyValues
        ? DailyValuesState.tooOld
        : hasFailed
        ? DailyValuesState.failed
        : DailyValuesState.sent,
    days: _daysSent,
    lastSentAt: _daysSentAt,
  );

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

  /// The connection of the running exchange, and what is told about it.
  MacLink? _link;
  SyncReport? _report;

  /// How far the running exchange is. Null without one, and until the Mac is reached.
  SyncProgress? get progress => _report?.progress;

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
      _searchForWishes();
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

  /// Reads Apple Health, and exchanges what is new. Null without a paired Mac, and like [outcome].
  Future<SyncOutcome?> readAndSync() => _shown(() async {
    await health.refresh();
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
    final report = _report = SyncReport(
      link,
      id: EntryStore.newId(),
      startedAt: health.now(),
      onChanged: notifyListeners,
    );
    try {
      final done = await _exchangeAll(link, report);
      await report.finish(_result(done));
      return done;
    } on MacUnreachable {
      rethrow;
    } catch (error) {
      if (error is! MacRefusal || !error.notPaired) {
        await report.finish(_result(null));
      }
      rethrow;
    } finally {
      report.close();
      _report = null;
      link.close();
      // Also what was exchanged before it was interrupted.
      _syncedAt = await _store.syncedAt();
      await health.reload();
    }
  });

  /// What the Mac is told of the end; [done] is null if something ended the exchange before.
  SyncResult _result(SyncDone? done) {
    final dailyValues = done?.dailyValues ?? this.dailyValues;
    final isComplete =
        done != null &&
        done.isComplete &&
        (done.details == DetailsMatch.off || done.details == DetailsMatch.done);
    return (
      finishedAt: health.now(),
      outcome: done == null
          ? SyncEnd.interrupted
          : isComplete
          ? SyncEnd.complete
          : SyncEnd.incomplete,
      counts: done?.exchanged ?? nothingExchanged,
      dailyValues: dailyValues.state,
      days: dailyValues.days,
    );
  }

  Future<SyncDone> _exchangeAll(MacLink link, SyncReport report) async {
    // First, as the activities can take long.
    final details = await _match(link);
    // Before the Mac hears of a run deleted here: it takes the run off its session then, and as the
    // later change that would win over what was entered here before.
    if (await _entries.untold(EntryKind.sessions) != 0 &&
        (await _store.deletionsToTell()).isNotEmpty) {
      // The Mac forgets the goal of a plan that comes first.
      await _exchangeGoals(link, report);
      await _exchangeTraining(link, report);
    }
    report.at(SyncPhase.activities);
    final exchanged = await MacSync(
      source: _source,
      health: _healthStore,
      store: _store,
      link: link,
      now: health.now,
      background: background,
      onProgress: (done, total) => report.at(SyncPhase.activities, done, total),
    ).run();
    final failed = {
      // After the activities, as these and the choices of gear are about them.
      if (!await _exchangeCaptions(link, report)) SyncStep.captions,
      if (!await _exchangeGear(link, report)) SyncStep.gear,
      // Then these, as what was just exchanged counts.
      if (!await _exchangeGoals(link, report)) SyncStep.goals,
      // Then the plans, which refer to goals, and their sessions, which refer to activities.
      if (!await _exchangeTraining(link, report)) SyncStep.training,
      // The Mac has searched the activities it just got.
      if (!await _getSegments(link, report)) SyncStep.segments,
      if (!await _sendDailyValues(link, report)) SyncStep.dailyValues,
    };
    return SyncDone(
      exchanged,
      details: details,
      failed: failed,
      isTrainingTold: training.isTold,
      dailyValues: _dailyValues(
        hasFailed: failed.contains(SyncStep.dailyValues),
      ),
    );
  }

  /// Does one step and shows what is stored then with [load], also what was exchanged before it was
  /// interrupted. Returns whether both worked; whatever went wrong, the next step can go on.
  Future<bool> _step(
    SyncReport report,
    SyncPhase phase,
    Future<bool> Function(OnProgress onProgress) exchange,
    Future<void> Function() load,
  ) async {
    report.at(phase);
    final worked = await _attempt(
      () => exchange((done, total) => report.at(phase, done, total)),
    );
    final isShown = await _attempt(() async {
      await load();
      return true;
    });
    return worked && isShown;
  }

  static Future<bool> _attempt(Future<bool> Function() work) async {
    try {
      return await work();
    } on MacRefusal catch (refusal) {
      if (refusal.notPaired) rethrow;
      return false;
    } on HealthLocked {
      rethrow;
    } catch (_) {
      return false;
    }
  }

  /// Exchanges titles, comments and corrected effect scores of the activities. They are shown at the
  /// end of the exchange, with the activities.
  Future<bool> _exchangeCaptions(MacLink link, SyncReport report) => _step(
    report,
    // An older app on the Mac would not know a name of their own.
    SyncPhase.activities,
    (onProgress) => exchangeCaptions(_captions, link, onProgress: onProgress),
    () async {},
  );

  /// Exchanges the shoes and bikes and what was done with them.
  Future<bool> _exchangeGear(MacLink link, SyncReport report) => _step(
    report,
    SyncPhase.gear,
    (onProgress) => exchangeGear(_entries, _gear, link, onProgress: onProgress),
    gear.load,
  );

  /// Exchanges the goals and gets the numbers for them.
  Future<bool> _exchangeGoals(MacLink link, SyncReport report) =>
      _step(report, SyncPhase.goals, (onProgress) async {
        try {
          final exchanged = await exchangeEntries(
            EntryKind.goals,
            _entries,
            link,
            onProgress: onProgress,
          );
          await _store.setGoals(await link.goals());
          return exchanged;
        } on MacRefusal catch (refusal) {
          if (!refusal.isUnknown) rethrow;
          await _store.setGoals(null);
          return true;
        }
      }, goals.load);

  /// Exchanges the plans, then their sessions.
  Future<bool> _exchangeTraining(MacLink link, SyncReport report) =>
      _step(report, SyncPhase.training, (onProgress) async {
        await training.dropLostLinks();
        final plans = await exchangeEntries(
          EntryKind.plans,
          _entries,
          link,
          onProgress: onProgress,
        );
        final sessions = await exchangeEntries(
          EntryKind.sessions,
          _entries,
          link,
          onProgress: onProgress,
          asOnMac: (session) async => switch (session['activity']) {
            {'source': final String source, 'id': final String id} => {
              ...session,
              'activity': linkTo(await _store.asOnMac(Origin(source, id))),
            },
            _ => session,
          },
        );
        return plans && sessions;
      }, training.load);

  /// Takes over the segments of the Mac; those from before are shown if that fails. An app that is too
  /// old to hand them over is no failure.
  Future<bool> _getSegments(MacLink link, SyncReport report) =>
      _step(report, SyncPhase.segments, (_) async {
        try {
          await _segments.replace(await link.segments(), at: health.now());
        } on MacRefusal catch (refusal) {
          if (!refusal.isUnknown) rethrow;
        }
        return true;
      }, segments.load);

  /// Brings the daily values on the Mac to what they are to be. An app that is too old for them is no
  /// failure, but known then.
  Future<bool> _sendDailyValues(MacLink link, SyncReport report) async {
    // Turned off there is nothing to say about them.
    if (!_sendsDailyValues && !_isToDeleteDailyValues) return true;
    return _step(report, SyncPhase.dailyValues, (onProgress) async {
      await exchangeDailyValues(
        health,
        _daily,
        link,
        // So that the Mac counts the same periods of it.
        stepsFrom: goals.firstDayOf(GoalMetric.steps),
        isOn: () => _sendsDailyValues,
        onProgress: onProgress,
      );
      return true;
    }, _loadDaily);
  }

  Future<void> _loadDaily() async {
    final state = await _daily.state();
    _sendsDailyValues = state.isOn;
    _isToDeleteDailyValues = state.isToDelete;
    _mayHaveDailyValues = state.mayBeThere;
    _isTooOldForDailyValues = state.isTooOld;
    _daysSent = state.daysSent;
    _daysSentAt = state.lastSentAt;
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
        return SyncDone(nothingExchanged, details: await _match(link, choices));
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
    // Not a match on its own.
    if (link == _link) _report?.at(SyncPhase.details);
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
    var wasFound = false;
    try {
      final address = await _find(mac);
      wasFound = true;
      // Disconnected during the search.
      if (_mac != mac) return null;
      return await work(
        access.connect(address, fingerprint: mac.fingerprint, token: mac.token),
      );
    } on MacUnreachable {
      return MacNotReached(wasFound: wasFound);
    } on MacRefusal catch (refusal) {
      return refusal.notPaired ? const DisconnectedByMac() : const SyncFailed();
    } on HealthLocked {
      return null;
    } catch (_) {
      // Also an error in the app: without an outcome nobody would know, and no exchange would follow.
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

  /// How often the Mac is asked whether it wants an exchange, and how long after it did not answer.
  static const _wishPause = Duration(seconds: 3);
  static const _wishPauseAfterError = Duration(seconds: 15);

  /// How long it has to answer that.
  static const _wishPatience = Duration(seconds: 10);

  bool _heedsWishes = false;
  StreamSubscription<MacAddress>? _wishSearch;
  MacAddress? _wishAddress;
  MacLink? _wishLink;
  Timer? _wishTimer;

  /// Begins an exchange whenever the paired Mac wants one (ADR-0023), until [ignoreWishes]: as long as
  /// the app is shown. The Mac knows by the questions that the iPhone is connected.
  void heedWishes() {
    _heedsWishes = true;
    _searchForWishes();
  }

  void ignoreWishes() {
    _heedsWishes = false;
    _endWishes();
  }

  void _endWishes() {
    unawaited(_wishSearch?.cancel());
    _wishSearch = null;
    _wishAddress = null;
    _wishTimer?.cancel();
    _wishTimer = null;
    _wishLink?.close();
    _wishLink = null;
  }

  /// Stays open, as the Mac can come later, or with another address.
  void _searchForWishes() {
    final mac = _mac;
    if (!_heedsWishes || mac == null || _wishSearch != null) return;
    _wishSearch = access.finder
        .search()
        .where((address) => address.id == mac.id)
        .listen((address) {
          _wishAddress = address;
          _wishLink?.close();
          _wishLink = null;
          _wishTimer?.cancel();
          unawaited(_heedWish());
        }, onError: (_) {});
  }

  Future<void> _heedWish() async {
    final search = _wishSearch;
    final (mac, address) = (_mac, _wishAddress);
    if (search == null || mac == null || address == null) return;
    var pause = _wishPause;
    // The running exchange says enough.
    if (!isSyncing) {
      final link = _wishLink ??= access.connect(
        address,
        fingerprint: mac.fingerprint,
        token: mac.token,
      );
      try {
        final isWanted = await link.wantsSync().timeout(_wishPatience);
        if (isWanted && identical(search, _wishSearch)) await readAndSync();
      } on MacRefusal catch (refusal) {
        if (!identical(search, _wishSearch)) return;
        if (!refusal.notPaired) {
          // Its app is too old for that; asked again when this one is shown the next time.
          return _endWishes();
        }
        // Gets the same answer, and forgets the Mac.
        await sync();
      } catch (_) {
        // The Mac is gone, or this was ended.
        link.close();
        if (identical(link, _wishLink)) _wishLink = null;
        pause = _wishPauseAfterError;
      }
    }
    // Not if it was ended meanwhile, or the Mac was found at another address, which asks on its own.
    if (identical(search, _wishSearch) && _wishTimer?.isActive != true) {
      _wishTimer = Timer(pause, () => unawaited(_heedWish()));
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
    _endWishes();
    _searchForWishes();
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
    _endWishes();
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
    ignoreWishes();
    goals.dispose();
    gear.dispose();
    training.dispose();
    segments.dispose();
    super.dispose();
  }
}
