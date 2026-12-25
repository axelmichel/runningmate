import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// A certificate nobody vouches for, like that of the desktop app, and its key. Both are made anew
/// for every run, so that no key is in the repository.
class SelfSigned {
  SelfSigned._(this._certificate, this._key);

  factory SelfSigned() {
    final secret = _secret();
    final public = _multiply(_base, secret);
    final signedWith = _der(0x30, [_oid('2a8648ce3d040302')]);
    final keyType = _der(0x30, [
      _oid('2a8648ce3d0201'),
      _oid('2a8648ce3d030107'),
    ]);
    final name = _der(0x30, [
      _der(0x31, [
        _der(0x30, [
          _oid('550403'),
          _der(0x0c, [utf8.encode('RunningMate test')]),
        ]),
      ]),
    ]);
    final content = _der(0x30, [
      // Version 3.
      _der(0xa0, [_integer(BigInt.two)]),
      _integer(BigInt.one),
      signedWith,
      name,
      _der(0x30, [
        for (final time in ['200101000000Z', '491231235959Z'])
          _der(0x17, [ascii.encode(time)]),
      ]),
      name,
      _der(0x30, [
        keyType,
        _der(0x03, [
          // No unused bits, then an uncompressed point.
          [0, 4],
          _bytes(public.$1),
          _bytes(public.$2),
        ]),
      ]),
    ]);
    return SelfSigned._(
      _der(0x30, [
        content,
        signedWith,
        _der(0x03, [
          [0],
          _sign(content, secret),
        ]),
      ]),
      _der(0x30, [
        _integer(BigInt.zero),
        keyType,
        _der(0x04, [
          _der(0x30, [
            _integer(BigInt.one),
            _der(0x04, [_bytes(secret)]),
          ]),
        ]),
      ]),
    );
  }

  final List<int> _certificate;
  final List<int> _key;

  List<int> get certificatePem => _pem('CERTIFICATE', _certificate);
  List<int> get keyPem => _pem('PRIVATE KEY', _key);
  List<int> get fingerprint => sha256.convert(_certificate).bytes;
}

List<int> _pem(String label, List<int> bytes) {
  final text = base64.encode(bytes);
  return ascii.encode(
    [
      '-----BEGIN $label-----',
      for (var i = 0; i < text.length; i += 64)
        text.substring(i, min(i + 64, text.length)),
      '-----END $label-----\n',
    ].join('\n'),
  );
}

List<int> _der(int tag, List<List<int>> parts) {
  final content = parts.expand((part) => part).toList();
  final length = content.length;
  return [
    tag,
    if (length < 0x80)
      length
    else if (length < 0x100) ...[
      0x81,
      length,
    ] else ...[
      0x82,
      length >> 8,
      length & 0xff,
    ],
    ...content,
  ];
}

List<int> _oid(String hex) => _der(0x06, [
  [
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ],
]);

/// With a leading zero where the number would be read as negative, and no other ones.
List<int> _integer(BigInt number) =>
    _der(0x02, [_bytes(number, length: number.bitLength ~/ 8 + 1)]);

List<int> _bytes(BigInt number, {int length = 32}) => [
  for (var i = length - 1; i >= 0; i--)
    ((number >> (8 * i)) & BigInt.from(0xff)).toInt(),
];

BigInt _number(List<int> bytes) => bytes.fold(
  BigInt.zero,
  (number, byte) => (number << 8) | BigInt.from(byte),
);

BigInt _big(String hex) => BigInt.parse(hex, radix: 16);

// The curve P-256, y^2 = x^3 - 3x + b: its field, its order and its base point.
final _p = _big(
  'ffffffff00000001000000000000000000000000ffffffffffffffffffffffff',
);
final _order = _big(
  'ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551',
);
final _base = (
  _big('6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296'),
  _big('4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5'),
);

typedef _Point = (BigInt, BigInt);

/// Not for two points that cancel each other out, which random numbers do not lead to.
_Point _add(_Point a, _Point b) {
  final slope = a == b
      ? BigInt.from(3) *
            (a.$1 * a.$1 - BigInt.one) *
            (BigInt.two * a.$2).modInverse(_p)
      : (b.$2 - a.$2) * ((b.$1 - a.$1) % _p).modInverse(_p);
  final x = (slope * slope - a.$1 - b.$1) % _p;
  return (x, (slope * (a.$1 - x) - a.$2) % _p);
}

_Point _multiply(_Point point, BigInt scalar) {
  var result = point;
  for (var bit = scalar.bitLength - 2; bit >= 0; bit--) {
    result = _add(result, result);
    if ((scalar >> bit).isOdd) result = _add(result, point);
  }
  return result;
}

BigInt _secret() {
  final random = Random.secure();
  return _number([for (var i = 0; i < 32; i++) random.nextInt(256)]) %
          (_order - BigInt.one) +
      BigInt.one;
}

/// ECDSA with SHA-256.
List<int> _sign(List<int> content, BigInt secret) {
  final once = _secret();
  final r = _multiply(_base, once).$1 % _order;
  final s =
      once.modInverse(_order) *
      (_number(sha256.convert(content).bytes) + r * secret) %
      _order;
  return _der(0x30, [_integer(r), _integer(s)]);
}
