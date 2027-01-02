import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'spake2.dart';

/// How long a code is valid and how often it may be entered, as on the Mac. The iPhone keeps to
/// it too, since a stranger could pose as the Mac.
const codeValidFor = Duration(minutes: 5);
const codeTries = 3;

final _iphoneName = ascii.encode('runningmate iphone');
final _macName = ascii.encode('runningmate mac ');

/// A code of six digits.
String randomCode() =>
    Random.secure().nextInt(1000000).toString().padLeft(6, '0');

/// What both sides derive from the exchanged key (ADR-0009).
class PairingKeys {
  PairingKeys._(this.iphoneConfirmation, this.macConfirmation, this.token);

  factory PairingKeys.derive(
    List<int> key,
    List<int> iphoneMessage,
    List<int> macMessage,
  ) {
    final secret = Hmac(
      sha256,
      ascii.encode('runningmate pairing v1'),
    ).convert(key).bytes;
    // One block of HKDF, which is as long as every key here.
    List<int> expand(String label) =>
        Hmac(sha256, secret).convert([...ascii.encode(label), 1]).bytes;
    List<int> confirm(String label) => Hmac(
      sha256,
      expand(label),
    ).convert([...iphoneMessage, ...macMessage]).bytes;
    return PairingKeys._(
      confirm('iphone confirms'),
      confirm('mac confirms'),
      expand('token'),
    );
  }

  /// Proves to the Mac that the iPhone has the key, and the other way round.
  final List<int> iphoneConfirmation;
  final List<int> macConfirmation;

  /// Sent with every later request.
  final List<int> token;
}

/// One try of a code with the Mac whose certificate has this [fingerprint]. The certificate is part
/// of the Mac's name: someone in between with one of their own ends up with another key.
class CodeTry {
  CodeTry(String code, List<int> fingerprint, {List<int>? random})
    : _exchange = Spake2(
        myName: _iphoneName,
        theirName: [..._macName, ...fingerprint],
        code: code,
        random: random,
      );

  /// The Mac's side.
  @visibleForTesting
  CodeTry.onMac(String code, List<int> fingerprint)
    : _exchange = Spake2(
        myName: [..._macName, ...fingerprint],
        theirName: _iphoneName,
        code: code,
        isMac: true,
      );

  final Spake2 _exchange;

  Uint8List get message => _exchange.message;

  /// Null if [theirMessage] is none.
  PairingKeys? keys(List<int> theirMessage) =>
      switch (_exchange.finish(theirMessage)) {
        final key? when _exchange.isMac => PairingKeys.derive(
          key,
          theirMessage,
          message,
        ),
        final key? => PairingKeys.derive(key, message, theirMessage),
        null => null,
      };
}

/// Whether both are the same, in a time that does not tell where they differ.
bool sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a[i] ^ b[i];
  }
  return difference == 0;
}
