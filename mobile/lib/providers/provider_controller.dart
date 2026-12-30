import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../health/health_controller.dart';
import '../health/health_source.dart';
import '../health/health_store.dart';
import '../health/model.dart';
import '../mac/mac_sync.dart' show Background;
import '../providers.dart';
import 'provider_service.dart';
import 'provider_store.dart';
import 'provider_sync.dart';
import 'web_requests.dart' show jsonOf;

/// Why the last exchange with a provider, or the login there, did not work.
enum ProviderProblem {
  unreachable,

  /// It works differently from what the app knows.
  unavailable,

  /// One has to log in again.
  signInExpired,

  /// The client ID or secret of the user's own app there is not accepted.
  keyRefused,

  /// The user did not allow everything at the login.
  permissionMissing,

  /// Some activities could not be transferred; the others were.
  incomplete,

  /// Something on the iPhone, such as its keychain.
  failed;

  /// Whether only another login helps.
  bool get asksForSignIn => switch (this) {
    signInExpired || keyRefused || permissionMissing => true,
    unreachable || unavailable || incomplete || failed => false,
  };
}

/// What an activity has to do with a provider that is not its source.
enum AtProvider {
  uploaded,
  there,
  refused,

  /// It is uploaded with one of the next exchanges.
  waiting,

  /// The settings of the provider leave it out.
  leftOut,
}

/// How one sync of a provider went: its [problem], or whether it ran to its end. Neither if it
/// could not finish, as the iPhone was locked, or signed out meanwhile.
typedef ProviderSyncResult = ({ProviderProblem? problem, bool isDone});

/// A sync that is not over yet, with what it found so far.
class _Running {
  _Running(this.credentials);

  final String credentials;
  ProviderProblem? problem;
  bool isDone = false;
}

/// What is known of a provider.
class ProviderState {
  _Running? _running;
  String? _credentials;
  ProviderKey? _key;
  ProviderRow? _row;
  ProviderProblem? _problem;
  String? _reason;
  int _busy = 0;

  /// Whether the user logged in there, also if that expired.
  bool get isConnected => _credentials != null;

  /// The client ID of the user's own app there; null as long as none was entered.
  String? get keyId => _key?.id;

  /// What went wrong the last time since the app started, null if nothing did.
  ProviderProblem? get problem => _problem;

  /// Where the provider works differently, for whoever has to repair it.
  String? get reason => _reason;

  /// The last complete exchange.
  DateTime? get syncedAt => _row?.syncedAt;

  /// Whether activities are synced, from the first request to the last, also while it waits for
  /// its turn. One that was begun before the user signed out does not count.
  bool get isSyncing =>
      identical(_running?.credentials, _credentials) && _running != null;

  /// Whether the user is logging in, or something is synced.
  bool get isBusy => _busy > 0 || isSyncing;

  void _fail(ProviderProblem? problem, [String? reason]) {
    if (problem != null) _running?.problem = problem;
    _problem = problem;
    _reason = reason;
  }
}

/// Knows which providers are connected, and exchanges activities with them. If one fails, the others
/// go on, and only this one says so.
class ProviderController extends ChangeNotifier {
  ProviderController({
    required this.providers,
    required this.health,
    required this._source,
    required HealthStore healthStore,
    required this._keychain,
    this._background = Isolate.run,
    this._patience = const Duration(seconds: 10),
  }) : _healthStore = healthStore,
       _store = ProviderStore(healthStore);

  /// How long Apple Health, and then the Mac, wait for the providers. The result is the same in any
  /// order, but what comes first does not have to be replaced.
  final Duration _patience;

  final List<ActivityProvider> providers;
  final HealthController health;
  final HealthSource _source;
  final HealthStore _healthStore;
  final ProviderStore _store;
  final ProviderKeychain _keychain;
  final Background _background;

  late final _states = {
    for (final provider in providers) provider.id: ProviderState(),
  };
  late final _services = {
    for (final provider in providers) provider.id: ?_serviceOf(provider),
  };

  ProviderService? _serviceOf(ActivityProvider provider) {
    final service = provider.service?.call();
    if (service is RenewsCredentials) {
      service.onRenewed = (credentials, renewed) async {
        // Not if it was disconnected meanwhile.
        if (identical(stateOf(provider)._credentials, credentials)) {
          await _keychain.write(provider.id, renewed);
        }
      };
    }
    return service;
  }

  /// The bundle identifiers of the providers' apps, with the ID of the provider.
  static Map<String, String> appsOf(List<ActivityProvider> providers) => {
    for (final provider in providers)
      for (final app in provider.healthApps) app: provider.id,
  };

  ProviderState stateOf(ActivityProvider provider) => _states[provider.id]!;

  /// Whether one can log in there; the others are to come.
  bool canConnect(ActivityProvider provider) =>
      _services.containsKey(provider.id);

  bool isConnected(ActivityProvider provider) => stateOf(provider).isConnected;

  /// What is transferred; before a choice what the design begins with.
  TransferSettings settingsOf(ActivityProvider provider) =>
      stateOf(provider)._row?.settings ??
      TransferSettings.initial(health.now())
          .copyWith(imports: provider.canImport);

  /// What [activity] has to do with [provider]; null if that is neither connected nor has it, so
  /// that there is nothing to say.
  ({AtProvider state, DateTime? at})? at(
    ActivityProvider provider,
    Workout activity,
  ) {
    final copies = activity.copies.where((copy) => copy.place == provider.id);
    // Of several there, one was uploaded at best.
    for (final (how, state) in const [
      (HowThere.uploaded, AtProvider.uploaded),
      (HowThere.imported, AtProvider.there),
      (HowThere.there, AtProvider.there),
      (HowThere.refused, AtProvider.refused),
    ]) {
      final copy = copies.where((copy) => copy.how == how).firstOrNull;
      if (copy != null) {
        return (
          state: state,
          at: state == AtProvider.uploaded ? copy.at : null,
        );
      }
    }
    if (!isConnected(provider)) return null;
    return (
      state: isToUpload(provider, settingsOf(provider), activity)
          ? AtProvider.waiting
          : AtProvider.leftOut,
      at: null,
    );
  }

  /// Whether the providers also sync when the app is opened, and not only by hand.
  bool get keepsAllInSync => _keepsAllInSync;
  bool _keepsAllInSync = false;

  Future<void> setKeepsAllInSync(bool keeps) async {
    await _store.setKeepsAllInSync(keeps);
    _keepsAllInSync = keeps;
    notifyListeners();
  }

  /// Whether a sync of [provider], which is connected, can be started, and would transfer something.
  bool canSync(ActivityProvider provider) =>
      !stateOf(provider).isBusy && transfers(provider);

  /// Whether something is to be transferred with [provider] at all.
  bool transfers(ActivityProvider provider) {
    final settings = settingsOf(provider);
    return settings.sports.isNotEmpty && (settings.imports || settings.exports);
  }

  Future<void>? _opening;

  /// Reads which providers are connected, and whether all are kept in sync.
  Future<void> open() => _opening ??= () async {
    try {
      _keepsAllInSync = await _store.keepsAllInSync();
      notifyListeners();
      if (_services.isEmpty) return;
      final rows = await _store.all();
      for (final provider in providers) {
        final id = provider.id;
        if (!canConnect(provider)) continue;
        final state = stateOf(provider)
          .._row ??= rows[id]
          .._credentials ??= await _keychain.read(id);
        if (provider.ownApp == null) continue;
        final key = await _keychain.read(ProviderKeychain.keyOf(id));
        state._key ??= key == null ? null : _readKey(key);
      }
      notifyListeners();
    } on Exception {
      // The keychain can be locked; asked again the next time.
      _opening = null;
    }
  }();

  static ProviderKey? _readKey(String stored) => switch (jsonOf(stored)) {
    {'id': final String id, 'secret': final String secret} => (
      id: id,
      secret: secret,
    ),
    _ => null,
  };

  /// Whether the user has to enter the key of their own app at [provider] before logging in: there is
  /// none, or it was refused.
  Future<bool> asksForKey(ActivityProvider provider) async {
    if (provider.ownApp == null) return false;
    await open();
    final state = stateOf(provider);
    return state._key == null || state.problem == ProviderProblem.keyRefused;
  }

  /// Stores the key of the user's own app. It counts from the next login on.
  Future<void> enterKey(ActivityProvider provider, ProviderKey key) async {
    await _keychain.write(
      ProviderKeychain.keyOf(provider.id),
      jsonEncode({'id': key.id, 'secret': key.secret}),
    );
    final state = stateOf(provider).._key = key;
    if (state.problem == ProviderProblem.keyRefused) {
      state._fail(state.isConnected ? ProviderProblem.signInExpired : null);
    }
    notifyListeners();
  }

  /// Forgets the key. The credentials of a login contain it, too, until [disconnect].
  Future<void> removeKey(ActivityProvider provider) async {
    final state = stateOf(provider);
    await _keychain.delete(ProviderKeychain.keyOf(provider.id));
    state
      .._key = null
      .._fail(null);
    notifyListeners();
  }

  /// Lets the user log in on the page of [provider]. Returns whether that worked; if not and the
  /// user did not just leave the page, its state says why.
  Future<bool> connect(ActivityProvider provider) async {
    final service = _services[provider.id];
    final state = stateOf(provider);
    if (service == null || state.isBusy) return false;
    return _busyWith(state, () async {
      try {
        await open();
        final credentials = await service.logIn(state._key);
        if (credentials == null) return false;
        // Fixed from now on, so that the first day does not move along.
        await _save(provider, state._row ?? _newRow(provider));
        await _keychain.write(provider.id, credentials);
        state
          .._credentials = credentials
          .._fail(null);
        return true;
      } on Exception catch (error) {
        _note(state, error);
        return false;
      }
    });
  }

  /// Forgets the credentials and the settings. The activities stay, and so does the key of the user's
  /// own app, for the next login.
  Future<void> disconnect(ActivityProvider provider) async {
    final state = stateOf(provider);
    final credentials = state._credentials;
    await _keychain.delete(provider.id);
    state
      .._credentials = null
      .._row = null
      .._fail(null);
    notifyListeners();
    await _store.forget(provider.id);
    if (credentials == null) return;
    try {
      await _services[provider.id]?.logOut(credentials);
    } on Exception {
      // Without the credentials nothing more happens anyway.
    }
  }

  ProviderRow _newRow(ActivityProvider provider) =>
      (settings: settingsOf(provider), listedAt: null, syncedAt: null);

  Future<void> _save(ActivityProvider provider, ProviderRow row) async {
    final state = stateOf(provider);
    final before = state._row;
    // At once: it can be disconnected while this is stored.
    state._row = row;
    notifyListeners();
    try {
      await _store.save(provider.id, row);
    } on Exception {
      if (identical(state._row, row)) state._row = before;
      notifyListeners();
      rethrow;
    }
  }

  /// Stores what is to be transferred from the next exchange on. It then looks at everything since
  /// the first day again if more is to come.
  Future<void> change(ActivityProvider provider, TransferSettings settings) {
    final row = stateOf(provider)._row;
    final before = settingsOf(provider);
    final asksForMore =
        settings.imports && !before.imports ||
        settings.since.isBefore(before.since) ||
        !before.sports.containsAll(settings.sports);
    return _save(provider, (
      settings: settings,
      listedAt: asksForMore ? null : row?.listedAt,
      syncedAt: row?.syncedAt,
    ));
  }

  /// The app is shown: all providers sync if the user wants them kept in sync.
  Future<void> comeBack() async {
    await open();
    if (_keepsAllInSync) await readAll();
  }

  /// Reads everything anew: first the connected providers, then Apple Health, whose copies of the
  /// same activities are left out then. What the providers do not have is uploaded at the end.
  /// Those that sync already are left to that.
  Future<void> readAll() async {
    await open();
    final (:over) = await _exchange(providers);
    await _patiently(over);
  }

  /// The same for [provider] alone. Null if it is not connected, or busy already.
  Future<ProviderSyncResult?> sync(ActivityProvider provider) async {
    await open();
    final state = stateOf(provider);
    if (!state.isConnected || state.isBusy) return null;
    final (:over) = await _exchange([provider]);
    // Set by [_exchange] before it first waits.
    final running = _started[provider.id]!;
    await over;
    return (problem: running.problem, isDone: running.isDone);
  }

  /// The last sync begun of each provider.
  final _started = <String, _Running>{};

  /// Imports from those of [asked] that are connected and not syncing, reads Apple Health and then
  /// uploads; [over] ends with the upload. Apple Health does not wait long for them.
  Future<({Future<void> over})> _exchange(List<ActivityProvider> asked) async {
    final which = [
      for (final provider in asked)
        if (isConnected(provider) && !stateOf(provider).isSyncing) provider,
    ];
    final begun = <ProviderState, _Running>{};
    for (final provider in which) {
      final state = stateOf(provider);
      final running = _Running(state._credentials!);
      begun[state] = state._running = _started[provider.id] = running;
    }
    void end() {
      for (final MapEntry(key: state, value: running) in begun.entries) {
        if (identical(state._running, running)) state._running = null;
      }
      notifyListeners();
    }

    await _patiently(_queued(() => _importAll(which)));
    await health.refresh();
    return (over: _queued(() => _exportAll(which)).whenComplete(end));
  }

  Future<void> _patiently(Future<void> work) =>
      work.timeout(_patience, onTimeout: () {});

  Future<void> _last = Future.value();

  /// One after the other, so that the same recording of two providers is recognised.
  Future<void> _queued(Future<void> Function() work) =>
      _last = _last.then((_) => work());

  Future<T> _busyWith<T>(ProviderState state, Future<T> Function() work) async {
    state._busy++;
    notifyListeners();
    try {
      return await work();
    } finally {
      state._busy--;
      notifyListeners();
    }
  }

  /// The exchange with each provider whose activities were listed, to be ended by [_exportAll].
  final _begun = <String, ({ProviderSync sync, TransferSettings settings})>{};

  Future<void> _importAll(List<ActivityProvider> which) =>
      _forEach(which, (provider, sync, state) async {
        // Fixed on: after a new installation the keychain still has the credentials.
        if (state._row == null) await _save(provider, _newRow(provider));
        final settings = settingsOf(provider);
        if (!settings.imports && !settings.exports) {
          state._fail(null);
          return;
        }
        var mayHaveMore = true;
        try {
          final stored = await sync.import(
            listedAt: state._row?.listedAt,
            onSome: health.reload,
          );
          mayHaveMore = stored > 0;
          _begun[provider.id] = (sync: sync, settings: settings);
        } finally {
          // Also what was stored before it was interrupted.
          if (mayHaveMore) await health.reload();
        }
      });

  Future<void> _exportAll(List<ActivityProvider> which) =>
      _forEach(which, (provider, _, state) async {
        final begun = _begun.remove(provider.id);
        // Without knowing what it has nothing is uploaded.
        if (begun == null) return;
        final (:sync, :settings) = begun;
        // Without knowing what is in Apple Health something could be missing.
        if (health.isWaiting) return;
        await sync.export();
        if (!sync.isConnected()) return;
        final isComplete = sync.failed == 0;
        final at = health.now();
        // Changed meanwhile, it has to be begun anew. Also if Apple Health was not read so far: what it
        // still brings has to be compared with what the provider has.
        final isSettled =
            identical(settings, settingsOf(provider)) &&
            health.hasActivitiesSince(settings.since);
        await _save(provider, (
          settings: settingsOf(provider),
          listedAt: isComplete && isSettled ? at : state._row?.listedAt,
          syncedAt: isComplete ? at : state._row?.syncedAt,
        ));
        state._fail(isComplete ? null : ProviderProblem.incomplete);
        state._running?.isDone = true;
        await health.reload();
      });

  /// Does [work] for each connected one of [which]. What goes wrong with one is noted there.
  Future<void> _forEach(
    List<ActivityProvider> which,
    Future<void> Function(
      ActivityProvider provider,
      ProviderSync sync,
      ProviderState state,
    )
    work,
  ) async {
    for (final provider in which) {
      final state = stateOf(provider);
      final credentials = state._credentials;
      if (credentials == null) continue;
      await _busyWith(state, () async {
        try {
          await work(
            provider,
            ProviderSync(
              provider: provider,
              service: _services[provider.id]!,
              credentials: credentials,
              source: _source,
              health: _healthStore,
              store: _store,
              settings: () => settingsOf(provider),
              isConnected: () => identical(state._credentials, credentials),
              now: health.now,
              background: _background,
            ),
            state,
          );
        } on HealthLocked {
          // It is still to come, as the read of Apple Health.
          return;
        } on Exception catch (error) {
          // Not if it was disconnected meanwhile.
          if (identical(state._credentials, credentials)) _note(state, error);
        }
      });
    }
  }

  static void _note(ProviderState state, Exception error) => switch (error) {
    ProviderUnreachable() => state._fail(ProviderProblem.unreachable),
    ProviderUnavailable(:final reason) => state._fail(
      ProviderProblem.unavailable,
      reason,
    ),
    SignInExpired() => state._fail(ProviderProblem.signInExpired),
    KeyRefused() => state._fail(ProviderProblem.keyRefused),
    PermissionMissing() => state._fail(ProviderProblem.permissionMissing),
    _ => state._fail(ProviderProblem.failed),
  };
}
