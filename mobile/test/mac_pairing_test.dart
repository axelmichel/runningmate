import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/mac/mac_link.dart';
import 'package:runningmate_companion/mac/mac_pairing.dart';
import 'package:runningmate_companion/mac/pairing_keys.dart';

import 'fake_mac.dart';

void main() {
  const second = Duration(seconds: 1);
  late DateTime now;
  late FakeMac mac;
  late List<PairedMac> kept;
  Exception? keepError;
  MacPairing? pairing;

  setUp(() {
    now = DateTime(2030, 5, 20, 15);
    mac = FakeMac(now: () => now);
    kept = [];
    keepError = null;
  });

  MacPairing begin([MacAccess? access]) => pairing = MacPairing(
    access ?? mac.access,
    onPaired: (mac) async =>
        keepError == null ? kept.add(mac) : throw keepError!,
    now: () => now,
    newCode: () => '482913',
  );

  Future<void> wait(WidgetTester tester, Duration time) async {
    now = now.add(time);
    await tester.pump(time);
  }

  /// Ends what still waits, which a test may not leave behind.
  Future<void> leave(WidgetTester tester) async {
    pairing!.dispose();
    await tester.pump(const Duration(seconds: 2));
    expect((mac.openLinks, mac.searching), (0, 0));
  }

  test('the code has six digits, also with zeros at its start', () {
    for (var i = 0; i < 50; i++) {
      expect(randomCode(), matches(r'^\d{6}$'));
    }
  });

  testWidgets('pairs with the Mac on which the code is entered', (
    tester,
  ) async {
    final pairing = begin();
    expect(pairing.status, PairingStatus.searching);
    await wait(tester, second);
    expect(pairing.status, PairingStatus.waiting);
    // The name of the iPhone is private.
    expect(mac.asking!.$1, 'iPhone');
    expect(mac.asking!.$2, hasLength(codeTries));
    mac.enter('482913');
    await wait(tester, second);
    expect(pairing.status, PairingStatus.paired);
    final paired = kept.single;
    expect(paired.id, mac.id);
    expect(paired.fingerprint, mac.certificate);
    expect(paired.token, mac.token);
    await leave(tester);
  });

  testWidgets('says after ten seconds that no Mac is found, and goes on', (
    tester,
  ) async {
    mac.found = [];
    final pairing = begin();
    await wait(tester, const Duration(seconds: 9));
    expect(pairing.status, PairingStatus.searching);
    await wait(tester, second);
    expect(pairing.status, PairingStatus.notFound);
    mac.announce(mac.address);
    await wait(tester, second);
    expect(pairing.status, PairingStatus.waiting);
    await leave(tester);
  });

  testWidgets('says at once if it may not search', (tester) async {
    mac
      ..found = []
      ..searchError = const MacUnreachable('not allowed');
    final pairing = begin();
    await wait(tester, second);
    expect(pairing.status, PairingStatus.notFound);
    await leave(tester);
  });

  testWidgets('a wrong code can be corrected', (tester) async {
    final pairing = begin();
    await wait(tester, second);
    mac.enter('111111');
    await wait(tester, second);
    expect((pairing.status, pairing.triesLeft), (PairingStatus.wrongCode, 2));
    mac.enter('482913');
    await wait(tester, second);
    expect(pairing.status, PairingStatus.paired);
    await leave(tester);
  });

  testWidgets('three wrong codes end it', (tester) async {
    final pairing = begin();
    await wait(tester, second);
    for (var i = 0; i < codeTries; i++) {
      mac.enter('11111$i');
      await wait(tester, second);
    }
    expect(pairing.status, PairingStatus.tooManyTries);
    expect(mac.token, isNull);
    expect(kept, isEmpty);
    // The search and the questions have ended.
    expect((mac.openLinks, mac.searching), (0, 0));
    await leave(tester);
  });

  testWidgets('tries are not given back by a new request', (tester) async {
    final pairing = begin();
    await wait(tester, second);
    mac.enter('111111');
    await wait(tester, second);
    // The Mac was started again and knows nothing of it.
    mac.asking = null;
    await wait(tester, second);
    await wait(tester, second);
    await wait(tester, second);
    expect(mac.asking!.$2, hasLength(2));
    expect(pairing.triesLeft, 2);
    await leave(tester);
  });

  testWidgets('a code ends after five minutes', (tester) async {
    final pairing = begin();
    await wait(tester, second);
    await wait(tester, codeValidFor - const Duration(seconds: 2));
    expect(pairing.status, PairingStatus.waiting);
    await wait(tester, second);
    expect(pairing.status, PairingStatus.expired);
    mac.enter('482913');
    await wait(tester, second);
    expect(mac.token, isNull);
    expect(kept, isEmpty);
    await leave(tester);
  });

  testWidgets('also without any Mac', (tester) async {
    mac.found = [];
    final pairing = begin();
    await wait(tester, codeValidFor);
    expect(pairing.status, PairingStatus.expired);
    await leave(tester);
  });

  testWidgets('a right code still counts if the time ends while the Mac '
      'confirms', (tester) async {
    final pairing = begin();
    await wait(tester, second);
    mac
      ..onRequest = ((request) async {
        if (request == 'confirm') await Future<void>.delayed(codeValidFor);
      })
      ..enter('482913');
    await wait(tester, second);
    await wait(tester, codeValidFor);
    expect(mac.token, isNotNull);
    expect(pairing.status, PairingStatus.paired);
    expect(kept, hasLength(1));
    await leave(tester);
  });

  testWidgets('says the reason that came first', (tester) async {
    final pairing = begin();
    await wait(tester, second);
    for (var i = 0; i < codeTries; i++) {
      if (i == codeTries - 1) {
        mac.onRequest = (request) async {
          if (request == 'confirm') await Future<void>.delayed(codeValidFor);
        };
      }
      mac.enter('11111$i');
      await wait(tester, second);
    }
    await wait(tester, codeValidFor);
    expect(pairing.status, PairingStatus.expired);
    await leave(tester);
  });

  testWidgets('also if the iPhone slept meanwhile', (tester) async {
    final pairing = begin();
    await wait(tester, second);
    now = now.add(codeValidFor);
    mac.enter('482913');
    await tester.pump(second);
    expect(pairing.status, PairingStatus.expired);
    expect(kept, isEmpty);
    await leave(tester);
  });

  testWidgets('never trusts a Mac that does not know the code', (tester) async {
    mac.falseConfirmation = List.filled(32, 0);
    final pairing = begin();
    await wait(tester, second);
    // Whatever it answers to the confirmation.
    mac.enter('482913');
    await wait(tester, second);
    expect(pairing.status, isNot(PairingStatus.paired));
    expect(pairing.triesLeft, 2);
    expect(kept, isEmpty);
    await leave(tester);
  });

  testWidgets('a Mac with another iPhone says so until it is free', (
    tester,
  ) async {
    mac.token = [1];
    final pairing = begin();
    await wait(tester, second);
    expect(pairing.status, PairingStatus.taken);
    mac.token = null;
    await wait(tester, second);
    expect(pairing.status, PairingStatus.waiting);
    // Gone, and back with another iPhone.
    mac.isReachable = false;
    await wait(tester, second);
    expect(pairing.status, PairingStatus.searching);
    mac
      ..isReachable = true
      ..token = [1];
    await wait(tester, second);
    expect(pairing.status, PairingStatus.taken);
    mac.isReachable = false;
    await wait(tester, second);
    expect(pairing.status, PairingStatus.searching);
    await leave(tester);
  });

  testWidgets('asks every Mac and pairs with the right one', (tester) async {
    final other = FakeMac(now: () => now, seed: 9);
    final pairing = begin((
      finder: mac..found = [other.address, mac.address],
      keychain: mac,
      connect: (address, {fingerprint, token}) =>
          (address.id == mac.id ? mac : other).connect(
            address,
            fingerprint: fingerprint,
            token: token,
          ),
    ));
    await wait(tester, second);
    expect(other.asking, isNotNull);
    mac.enter('482913');
    await wait(tester, second);
    expect(pairing.status, PairingStatus.paired);
    expect(kept.single.id, mac.id);
    expect(other.token, isNull);
    await leave(tester);
    expect(other.openLinks, 0);
  });

  testWidgets('finds out whether it worked if the answer is lost', (
    tester,
  ) async {
    mac.losesConfirmation = true;
    final pairing = begin();
    await wait(tester, second);
    mac.enter('482913');
    await wait(tester, second);
    expect(pairing.status, PairingStatus.paired);
    expect(kept.single.token, mac.token);
    await leave(tester);
  });

  testWidgets('says if the iPhone cannot keep the Mac', (tester) async {
    keepError = Exception('full');
    final pairing = begin();
    await wait(tester, second);
    mac.enter('482913');
    await wait(tester, second);
    expect(pairing.status, PairingStatus.notStored);
    await leave(tester);
  });

  testWidgets('a Mac started again is asked at its new address', (
    tester,
  ) async {
    mac.isReachable = false;
    final pairing = begin();
    await wait(tester, const Duration(seconds: 10));
    expect(pairing.status, PairingStatus.notFound);
    mac.isReachable = true;
    mac.announce((id: mac.id, hosts: const ['192.0.2.1'], port: 2));
    await wait(tester, second);
    expect(pairing.status, PairingStatus.waiting);
    // No longer at the old one, and once is enough.
    expect(mac.openLinks, 1);
    var begun = 0;
    mac.onRequest = (request) {
      if (request == 'begin') begun++;
    };
    mac.announce((id: mac.id, hosts: const ['192.0.2.1'], port: 2));
    await wait(tester, second);
    expect(mac.openLinks, 1);
    await wait(tester, const Duration(seconds: 3));
    expect(begun, 0);
    await leave(tester);
  });

  testWidgets('keeps the Mac also if the screen is left at that moment', (
    tester,
  ) async {
    final pairing = begin();
    await wait(tester, second);
    mac
      ..losesConfirmation = true
      ..onRequest = ((request) {
        if (request.startsWith('GET since')) pairing.dispose();
      })
      ..enter('482913');
    await wait(tester, second);
    await tester.pump(second);
    // The Mac counts it as paired, so the iPhone has to.
    expect(mac.token, isNotNull);
    expect(kept, hasLength(1));
    expect((mac.openLinks, mac.searching), (0, 0));
  });
}
