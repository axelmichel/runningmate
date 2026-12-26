/// SPAKE2 over edwards25519 exactly as BoringSSL and AWS-LC have it (`spake25519.c`), which the
/// desktop app uses (`iphone/spake2.rs`, ADR-0009): the iPhone's side, "Alice". Both sides get the
/// same key only with the same code and names; a wrong code can be tried once per exchange and
/// never offline.
///
/// This is not a design of its own, and the tests check it against values made by AWS-LC. Big
/// numbers in Dart take a time that depends on their value; what is secret here is used for a
/// single exchange and gone after it.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

BigInt _big(String hex) => BigInt.parse(hex, radix: 16);

/// The prime of the field, 2^255 - 19.
final _p = (BigInt.one << 255) - BigInt.from(19);

/// The order of the prime-order subgroup.
final _order = (BigInt.one << 252) + _big('14def9dea2f79cd65812631a5cf5d3ed');
final _d = (-BigInt.from(121665) * BigInt.from(121666).modInverse(_p)) % _p;
final _rootOfMinusOne = BigInt.two.modPow(
  (_p - BigInt.one) ~/ BigInt.from(4),
  _p,
);

final _base = _Point.decode(
  _bytes(
    _big('6666666666666666666666666666666666666666666666666666666666666658'),
  ),
)!;

/// Masks the message of the iPhone and that of the Mac.
final _m = _Point.decode(
  _hex('5ada7e4bf6ddd9adb6626d32131c6b5c51a1e347a3478f53cfcf441b88eed12e'),
)!;
final _n = _Point.decode(
  _hex('10e3df0ae37d8e7a99b5fe74b44672103dbddcbd06af680d71329a11693bc778'),
)!;

Uint8List _hex(String text) => Uint8List.fromList([
  for (var i = 0; i < text.length; i += 2)
    int.parse(text.substring(i, i + 2), radix: 16),
]);

/// Little-endian, as everything here is written.
BigInt _number(List<int> bytes) => bytes.reversed.fold(
  BigInt.zero,
  (number, byte) => (number << 8) | BigInt.from(byte),
);

Uint8List _bytes(BigInt number) {
  final bytes = Uint8List(32);
  for (var i = 0; i < 32; i++) {
    bytes[i] = ((number >> (8 * i)) & BigInt.from(255)).toInt();
  }
  return bytes;
}

/// A point on the curve in extended coordinates.
class _Point {
  const _Point(this.x, this.y, this.z, this.t);

  static final _zero = _Point(BigInt.zero, BigInt.one, BigInt.one, BigInt.zero);

  final BigInt x, y, z, t;

  /// Null if the bytes are no point.
  static _Point? decode(List<int> bytes) {
    final number = _number(bytes);
    final odd = (number >> 255) == BigInt.one;
    final y = (number & ((BigInt.one << 255) - BigInt.one)) % _p;
    final u = (y * y - BigInt.one) % _p;
    final v = (_d * y * y + BigInt.one) % _p;
    final square = u * v.modInverse(_p) % _p;
    var x = square.modPow((_p + BigInt.from(3)) >> 3, _p);
    if (x * x % _p != square) x = x * _rootOfMinusOne % _p;
    if (x * x % _p != square) return null;
    if (x.isOdd != odd) x = (-x) % _p;
    return _Point(x, y, BigInt.one, x * y % _p);
  }

  Uint8List encode() {
    final inverse = z.modInverse(_p);
    final bytes = _bytes(y * inverse % _p);
    if ((x * inverse % _p).isOdd) bytes[31] |= 0x80;
    return bytes;
  }

  _Point operator -() => _Point((-x) % _p, y, z, (-t) % _p);

  _Point operator +(_Point other) {
    final a = (y - x) * (other.y - other.x) % _p;
    final b = (y + x) * (other.y + other.x) % _p;
    final c = BigInt.two * t * other.t % _p * _d % _p;
    final d = BigInt.two * z * other.z % _p;
    final (e, f, g, h) = (b - a, d - c, d + c, b + a);
    return _Point(e * f % _p, g * h % _p, f * g % _p, e * h % _p);
  }

  _Point operator *(BigInt scalar) {
    var result = _zero;
    for (var bit = scalar.bitLength - 1; bit >= 0; bit--) {
      result += result;
      if ((scalar >> bit).isOdd) result += this;
    }
    return result;
  }
}

/// One exchange. Its [message] goes to the Mac; [finish] can be used once.
class Spake2 {
  /// [random] are 64 random bytes; only tests bring their own.
  Spake2({
    required this.myName,
    required this.theirName,
    required String code,
    List<int>? random,
    this.isMac = false,
  }) : _secret =
           // Times the cofactor, so that it clears what the other's point has of it.
           (_number(random ?? _randomBytes(64)) % _order) << 3,
       _codeHash = sha512.convert(ascii.encode(code)).bytes {
    message = (_base * _secret + (isMac ? _n : _m) * _mask).encode();
  }

  final List<int> myName;
  final List<int> theirName;

  /// Only tests are the Mac, "Bob".
  final bool isMac;
  final BigInt _secret;
  final List<int> _codeHash;
  late final Uint8List message;

  /// Made a multiple of eight by adding the order, as BoringSSL does.
  late final BigInt _mask = () {
    var mask = _number(_codeHash) % _order;
    for (var bit = 0; bit < 3; bit++) {
      if ((mask >> bit).isOdd) mask += _order << bit;
    }
    return mask;
  }();

  static List<int> _randomBytes(int count) {
    final random = Random.secure();
    return [for (var i = 0; i < count; i++) random.nextInt(256)];
  }

  /// The shared key of 64 bytes, from the other side's message; null if that is none. A wrong code
  /// gives another key instead.
  Uint8List? finish(List<int> theirMessage) {
    if (theirMessage.length != 32) return null;
    final theirs = _Point.decode(theirMessage);
    if (theirs == null) return null;
    final shared = ((theirs + -((isMac ? _m : _n) * _mask)) * _secret).encode();
    final transcript = BytesBuilder();
    for (final part in [
      // The iPhone always comes first.
      if (isMac) ...[
        theirName,
        myName,
        theirMessage,
        message,
      ] else ...[
        myName,
        theirName,
        message,
        theirMessage,
      ],
      shared,
      _codeHash,
    ]) {
      transcript
        ..add(
          Uint8List(8)
            ..buffer.asByteData().setUint32(0, part.length, Endian.little),
        )
        ..add(part);
    }
    return Uint8List.fromList(sha512.convert(transcript.takeBytes()).bytes);
  }
}
