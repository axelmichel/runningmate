import 'dart:async';

import 'mac_link.dart';

/// Follows one exchange: says how far it is where it is shown and to the Mac, at most ten times a second
/// (ADR-0017). The exchange never fails or waits because of it, except shortly at its end.
class SyncReport {
  SyncReport(
    this._link, {
    required this.id,
    required this.startedAt,
    required this.onChanged,
  });

  static const _interval = Duration(milliseconds: 100);

  /// How long the Mac has to answer before nothing more is told.
  static const _patience = Duration(seconds: 5);

  final MacLink _link;

  /// Tells this exchange from others.
  final String id;
  final DateTime startedAt;
  final void Function() onChanged;

  SyncProgress? get progress => _progress;
  SyncProgress? _progress;
  SyncProgress? _shown;
  SyncProgress? _told;

  /// Runs as long as the next change has to wait.
  Timer? _timer;

  /// What is being told right now, whether the Mac takes it, and whether its app is too old for that.
  Future<void>? _telling;
  bool _listens = true;
  bool _isTooOld = false;

  /// [done] of [total] are done in [phase]; without a [total] there is nothing to count.
  void at(SyncPhase phase, [int done = 0, int total = 0]) {
    _progress = (phase: phase, done: done, total: total);
    if (_timer == null) _next();
  }

  void _next() {
    _timer = null;
    final progress = _progress!;
    final isNew = progress != _shown;
    final isLeft = _listens && progress != _told;
    if (!isNew && !isLeft) return;
    _timer = Timer(_interval, _next);
    if (isLeft && _telling == null) {
      _told = progress;
      _telling = _tell(_link.tellProgress(id, startedAt, progress))
          .whenComplete(() => _telling = null);
    }
    if (isNew) {
      _shown = progress;
      onChanged();
    }
  }

  Future<void> _tell(Future<void> request) async {
    try {
      await request.timeout(_patience);
    } on MacRefusal catch (refusal) {
      _listens = false;
      _isTooOld = refusal.isUnknown;
    } catch (_) {
      // Whatever it is, the exchange itself finds out if it matters.
      _listens = false;
    }
  }

  /// Tells the Mac how it ended, also if it did not take the progress for a moment.
  Future<void> finish(SyncResult result) async {
    close();
    await _telling;
    if (!_isTooOld) await _tell(_link.tellResult(id, result));
  }

  void close() {
    _timer?.cancel();
    _timer = null;
  }
}
