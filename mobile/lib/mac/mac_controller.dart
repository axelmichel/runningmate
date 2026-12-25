import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../health/health_controller.dart';
import '../health/health_source.dart';
import '../health/health_store.dart';
import 'mac_link.dart';
import 'mac_store.dart';
import 'mac_sync.dart';

/// How an exchange with the Mac ended.
sealed class SyncOutcome {
  const SyncOutcome();
}

class SyncDone extends SyncOutcome {
  const SyncDone(this.exchanged);

  final Exchanged exchanged;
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

/// Knows the paired Mac and exchanges activities with it.
class MacController extends ChangeNotifier {
  MacController({
    required this.health,
    required this._source,
    required HealthStore healthStore,
    required this.access,
    this.background = Isolate.run,
  }) : _healthStore = healthStore,
       _store = MacStore(healthStore);

  /// How long the Mac is looked for before it counts as not reached.
  static const _patience = Duration(seconds: 6);

  final HealthController health;
  final HealthSource _source;
  final HealthStore _healthStore;
  final MacStore _store;
  final MacAccess access;
  final Background background;

  Future<void>? _opening;
  PairedMac? _mac;
  bool get isPaired => _mac != null;

  /// The last complete exchange with the paired Mac.
  DateTime? get syncedAt => _syncedAt;
  DateTime? _syncedAt;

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

  /// Reads which Mac is paired.
  Future<void> open() => _opening ??= () async {
    try {
      _mac = await access.keychain.read();
      _syncedAt = await _store.syncedAt();
      notifyListeners();
    } on Exception {
      // The keychain can be locked; asked again the next time.
      _opening = null;
    }
  }();

  /// Reads Apple Health and exchanges what is new. Null without a paired Mac, and like [outcome].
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

  Future<SyncOutcome?> _exchange(PairedMac mac) async {
    if (health.isWaiting) return null;
    if (health.error != null) return const HealthNotRead();
    try {
      final address = await _find(mac);
      // Disconnected during the search.
      if (_mac != mac) return null;
      final link = _link = access.connect(
        address,
        fingerprint: mac.fingerprint,
        token: mac.token,
      );
      try {
        return SyncDone(
          await MacSync(
            source: _source,
            health: _healthStore,
            store: _store,
            link: link,
            now: health.now,
            background: background,
          ).run(),
        );
      } finally {
        link.close();
        // Also what was exchanged before it was interrupted.
        _syncedAt = await _store.syncedAt();
        await health.reload();
      }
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

  /// Keeps [mac] as the paired one and exchanges everything with it for the first time.
  Future<void> pair(PairedMac mac) async {
    await access.keychain.write(mac);
    await _store.begin();
    _mac = mac;
    _syncedAt = null;
    _outcome = null;
    notifyListeners();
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
    notifyListeners();
    // Ends a running exchange, which must not store anything afterwards.
    if (_link case final link?) {
      link.close();
      await _last;
    }
    await access.keychain.delete();
    await _store.forget();
    await health.reload();
  }
}
