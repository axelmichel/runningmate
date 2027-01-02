import 'dart:async';

import 'package:flutter/foundation.dart';

import 'mac_link.dart';
import 'pairing_keys.dart';

/// What the screen says while a code is shown. The code can still be used up to [taken].
enum PairingStatus {
  searching,

  /// None was found yet; the search goes on.
  notFound,

  /// A Mac waits for the code to be entered.
  waiting,

  /// Another code was entered; it can be tried again.
  wrongCode,

  /// The only Mac found is paired with another iPhone.
  taken,
  tooManyTries,
  expired,

  /// The Mac is paired, but this iPhone could not keep it.
  notStored,
  paired;

  bool get isOver => index > taken.index;
}

/// Shows one code and pairs with the Mac on which it is entered (ADR-0009). Every Mac that is found
/// is asked, as it is not known which one is meant; only the one with the code gets the same key.
class MacPairing extends ChangeNotifier {
  MacPairing(
    this._access, {
    required this.onPaired,
    this.now = DateTime.now,
    String Function() newCode = randomCode,
  }) : code = newCode() {
    _expires = now().add(codeValidFor);
    _timers
      ..add(Timer(_patience, () => _update(() => _impatient = true)))
      ..add(Timer(codeValidFor, () => _end(PairingStatus.expired)));
    _search = _access.finder.search().listen(
      _found,
      onError: (_) => _update(() => _impatient = true),
    );
  }

  /// How long the search takes before the screen says that there is no Mac.
  static const _patience = Duration(seconds: 10);

  /// How often a Mac is asked.
  static const _pause = Duration(seconds: 1);

  /// The name of the iPhone itself is private, and iOS does not tell it.
  static const _device = 'iPhone';

  final MacAccess _access;

  /// Keeps the paired Mac.
  final Future<void> Function(PairedMac mac) onPaired;
  final DateTime Function() now;

  final String code;
  int get triesLeft => _triesLeft;
  int _triesLeft = codeTries;

  late final DateTime _expires;
  late final StreamSubscription<MacAddress> _search;
  final _timers = <Timer>[];

  /// By their IDs, with the address they were found at.
  final _macs = <String, (String, MacLink)>{};

  /// The Macs that wait for the code, and those paired with another iPhone.
  final _waiting = <MacLink>{};
  final _taken = <MacLink>{};
  bool _impatient = false;
  PairingStatus? _ended;
  bool _disposed = false;

  PairingStatus get status =>
      _ended ??
      (_waiting.isNotEmpty
          ? _triesLeft < codeTries
                ? PairingStatus.wrongCode
                : PairingStatus.waiting
          : _taken.isNotEmpty
          ? PairingStatus.taken
          : _impatient
          ? PairingStatus.notFound
          : PairingStatus.searching);

  bool get _goesOn {
    // The timer stands still while the iPhone sleeps.
    if (_ended == null && !now().isBefore(_expires)) {
      _end(PairingStatus.expired);
    }
    return _ended == null && !_disposed;
  }

  void _update(void Function() change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  void _end(PairingStatus status) {
    if (_ended != null) return;
    _stop();
    _update(() => _ended = status);
  }

  void _cancelTimers() {
    for (final timer in _timers) {
      timer.cancel();
    }
  }

  void _stop() {
    _cancelTimers();
    unawaited(_search.cancel());
    for (final (_, link) in _macs.values) {
      link.close();
    }
  }

  @override
  void dispose() {
    if (_ended == null) _stop();
    _disposed = true;
    super.dispose();
  }

  Future<void> _found(MacAddress address) async {
    if (!_goesOn) return;
    final (:id, :hosts, :port) = address;
    final at = '${[...hosts]..sort()} $port';
    if (_macs[id] case (final known, final old)?) {
      if (known == at) return;
      // It was started again, or is in another network. Asked twice, one request would end the
      // other.
      old.close();
    }
    final link = _access.connect(address);
    _macs[id] = (at, link);
    while (_goesOn && _macs[id]!.$2 == link) {
      var isTaken = false;
      try {
        await _ask(link, address);
      } on MacUnreachable {
        // Asked again, too.
      } on MacRefusal catch (refusal) {
        isTaken = refusal.taken;
      }
      _update(() {
        _waiting.remove(link);
        isTaken ? _taken.add(link) : _taken.remove(link);
      });
      if (_goesOn) await Future<void>.delayed(_pause);
    }
  }

  /// Asks the Mac to be paired, until its request ends.
  Future<void> _ask(MacLink link, MacAddress address) async {
    final fingerprint = await link.fingerprint();
    // Each try needs an exchange of its own.
    final tries = [
      for (var i = 0; i < _triesLeft; i++) CodeTry(code, fingerprint),
    ];
    final request = await link.beginPairing(_device, [
      for (final attempt in tries) attempt.message,
    ]);
    _update(() => _waiting.add(link));
    for (final attempt in tries) {
      final proof = await _proof(link, request);
      if (proof == null) return;
      final keys = attempt.keys(proof.message);
      if (keys != null && sameBytes(keys.macConfirmation, proof.confirmation)) {
        final mac = PairedMac(
          id: _idOf(fingerprint),
          fingerprint: fingerprint,
          token: keys.token,
        );
        // The Mac may count it as paired from now on.
        _cancelTimers();
        if (await _confirm(link, address, request, keys, mac)) {
          await _keep(mac);
        }
        return;
      }
      // Whatever the Mac answers now: without the right key this is no pairing. It is told only so
      // that it can say that the code was wrong.
      _update(() => _triesLeft--);
      try {
        await link.confirm(request, keys?.iphoneConfirmation ?? const []);
      } finally {
        if (_triesLeft <= 0) _end(PairingStatus.tooManyTries);
      }
      if (!_goesOn) return;
    }
  }

  /// The first 16 hex digits of the certificate's fingerprint, as the Mac announces itself.
  static String _idOf(List<int> fingerprint) => [
    for (final byte in fingerprint.take(8))
      byte.toRadixString(16).padLeft(2, '0'),
  ].join();

  /// Waits for a code to be entered on the Mac; null if this ended before.
  Future<MacProof?> _proof(MacLink link, String request) async {
    while (_goesOn) {
      final proof = await link.proof(request);
      if (!_goesOn) return null;
      if (proof != null) return proof;
      await Future<void>.delayed(_pause);
    }
    return null;
  }

  /// Convinces the Mac. If its answer is lost, the token tells whether it worked.
  Future<bool> _confirm(
    MacLink link,
    MacAddress address,
    String request,
    PairingKeys keys,
    PairedMac mac,
  ) async {
    try {
      return await link.confirm(request, keys.iphoneConfirmation);
    } on MacUnreachable {
      final paired = _access.connect(
        address,
        fingerprint: mac.fingerprint,
        token: mac.token,
      );
      try {
        await paired.changes(now().millisecondsSinceEpoch ~/ 1000);
        return true;
      } on MacRefusal {
        return false;
      } finally {
        paired.close();
      }
    }
  }

  Future<void> _keep(PairedMac mac) async {
    if (_ended != null) return;
    try {
      await onPaired(mac);
      _end(PairingStatus.paired);
    } on Exception {
      _end(PairingStatus.notStored);
    }
  }
}
