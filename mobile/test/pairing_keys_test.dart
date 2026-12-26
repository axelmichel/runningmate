import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/mac/pairing_keys.dart';

String hex(List<int> bytes) =>
    [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();

List<int> bytes(String hex) => [
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

void main() {
  final certificate = List.filled(32, 7);

  /// The desktop app answered this message with its own implementation, AWS-LC.
  test('agrees with the desktop app', () {
    final attempt = CodeTry(
      '482913',
      certificate,
      random: List.generate(64, (i) => i * 3 % 256),
    );
    expect(
      hex(attempt.message),
      '82170ae4c54d6c9f1137388fc20f8e194332c350fcf390d07550661820f6f2fa',
    );
    final keys = attempt.keys(
      bytes('912b24d4f96f25be47855c27d4df62194470a03b89b3ea97bf7741669f3f4356'),
    )!;
    expect(
      hex(keys.macConfirmation),
      'bf9296f181318c985f3af3389a39214a53acee793f23740dae8455dea43ba3e7',
    );
    expect(
      hex(keys.iphoneConfirmation),
      '3fa22ceb06cc944e7c0a41fb48233b469bc56017c7a515f2ca1b98acc5f3a496',
    );
    expect(
      hex(keys.token),
      '230eb078dacd7d9aed642b9535801c42dd317ec4370ff61077c6780d29c09c05',
    );
  });

  for (final (what, code, seen, same) in [
    ('the same code and certificate', '482913', certificate, true),
    ('another code', '482914', certificate, false),
    ('a certificate in between', '482913', List.filled(32, 8), false),
  ]) {
    test('$what gives ${same ? 'the same' : 'another'} key', () {
      final iphone = CodeTry('482913', seen);
      final mac = CodeTry.onMac(code, certificate);
      final here = iphone.keys(mac.message)!;
      final there = mac.keys(iphone.message)!;
      expect(sameBytes(here.token, there.token), same);
      expect(sameBytes(here.macConfirmation, there.macConfirmation), same);
      expect(
        sameBytes(here.iphoneConfirmation, there.iphoneConfirmation),
        same,
      );
    });
  }

  test('no two messages are the same', () {
    final messages = {
      for (var i = 0; i < 5; i++) hex(CodeTry('482913', certificate).message),
    };
    expect(messages, hasLength(5));
  });

  test('what is no message gives no key', () {
    final attempt = CodeTry('482913', certificate);
    expect(attempt.keys(const [1, 2, 3]), isNull);
    // Is not on the curve.
    expect(attempt.keys([2, ...List.filled(31, 0)]), isNull);
  });

  test('compares every byte', () {
    expect(sameBytes([1, 2], [1, 2]), isTrue);
    expect(sameBytes([1, 2], [1, 3]), isFalse);
    expect(sameBytes([1, 2], [1]), isFalse);
  });
}
