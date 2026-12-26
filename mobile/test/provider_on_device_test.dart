import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/providers/provider_on_device.dart';
import 'package:runningmate_companion/providers/provider_service.dart';
import 'package:runningmate_companion/providers/sign_in_page.dart';
import 'package:runningmate_companion/providers/web_requests.dart';

/// What the connection to a provider uses on the iPhone, as far as it can be tested without one.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the keychain keeps the credentials of each provider', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const keychain = IosProviderKeychain();
    expect(await keychain.read('one'), isNull);
    await keychain.write('one', 'a');
    await keychain.write('two', 'b');
    expect(
      (await keychain.read('one'), await keychain.read('two')),
      ('a', 'b'),
    );
    await keychain.delete('one');
    expect(
      (await keychain.read('one'), await keychain.read('two')),
      (null, 'b'),
    );
  });

  test('the credentials do not leave this iPhone', () async {
    final storage = _Storage();
    final keychain = IosProviderKeychain(storage);
    await keychain.write('one', 'a');
    await keychain.read('one');
    await keychain.delete('one');
    expect(
      storage.options.map((options) => options?.toMap()['accessibility']),
      List.filled(3, 'first_unlock_this_device'),
    );
  });

  group('the sign-in page', () {
    const channel = MethodChannel('runningmate/sign_in_page');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<String?> show() => showSignInPage(
      url: Uri.parse('https://example.com/login?a=b'),
      returnTo: Uri.parse('https://example.com/done'),
      endsAt: const {'home.example.com'},
      successTitle: 'Done',
      title: 'Sign in there',
      note: 'Only there.',
      script: 'style()',
    );

    test('hands over the ticket, or nothing if it was left', () async {
      for (final ticket in ['ST-1', null]) {
        late MethodCall called;
        messenger.setMockMethodCallHandler(channel, (call) async {
          called = call;
          return ticket == null ? null : {'ticket': ticket};
        });
        expect(await show(), ticket);
        expect(called.method, 'show');
        expect(called.arguments, {
          'url': 'https://example.com/login?a=b',
          'returnTo': 'https://example.com/done',
          'endsAt': ['home.example.com'],
          'successTitle': 'Done',
          'title': 'Sign in there',
          'note': 'Only there.',
          'script': 'style()',
        });
      }
    });

    test('finds the ticket on the page after the login', () async {
      for (final (page, ticket) in [
        // As in the test of the desktop app.
        (
          r'<title>Done</title><script>var response_url = "https:\/\/example.com\/done?ticket=ST-2-x";</script>',
          'ST-2-x',
        ),
        ('<a href="https://example.com/done?ticket=ST%2D3&amp;a=b">', 'ST-3'),
        ("location = 'https://example.com/done?ticket=ST-4'", 'ST-4'),
        ('<title>Done</title>', null),
        ('https://example.com/other?ticket=ST-5', null),
        ('', null),
      ]) {
        messenger.setMockMethodCallHandler(
          channel,
          (_) async => {'page': page},
        );
        if (ticket != null) {
          expect(await show(), ticket);
        } else {
          await expectLater(
            show(),
            throwsA(
              isA<ProviderUnavailable>().having(
                (e) => e.reason,
                'step',
                'sign-in page: signed in without a ticket',
              ),
            ),
          );
        }
      }
    });

    test('says what does not work', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) => throw PlatformException(code: 'unreachable', message: 'error 1'),
      );
      await expectLater(show(), throwsA(isA<ProviderUnreachable>()));
      messenger.setMockMethodCallHandler(
        channel,
        (_) => throw PlatformException(code: 'unexpected', message: 'HTTP 404'),
      );
      Matcher unavailable(String reason) => throwsA(
        isA<ProviderUnavailable>().having((e) => e.reason, 'step', reason),
      );
      await expectLater(show(), unavailable('sign-in page: HTTP 404'));
      messenger.setMockMethodCallHandler(channel, null);
      await expectLater(
        show(),
        unavailable('sign-in page: missing in this app'),
      );
    });
  });

  group('the sign-in browser', () {
    const channel = MethodChannel('runningmate/sign_in_page');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<Uri?> show() => showSignInBrowser(
      url: Uri.parse('https://example.com/login?a=b'),
      scheme: 'example',
    );

    test('hands over the address it ends with, or nothing', () async {
      for (final end in ['example://localhost?code=a%2Bb', null]) {
        late MethodCall called;
        messenger.setMockMethodCallHandler(channel, (call) async {
          called = call;
          return end;
        });
        expect(
          (await show())?.queryParameters,
          end == null ? null : {'code': 'a+b'},
        );
        expect(called.method, 'browse');
        expect(called.arguments, {
          'url': 'https://example.com/login?a=b',
          'scheme': 'example',
        });
      }
    });

    test('says what does not work', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) => throw PlatformException(code: 'unexpected', message: 'error 2'),
      );
      Matcher unavailable(String reason) => throwsA(
        isA<ProviderUnavailable>().having((e) => e.reason, 'step', reason),
      );
      await expectLater(show(), unavailable('sign-in page: error 2'));
      messenger.setMockMethodCallHandler(channel, null);
      await expectLater(
        show(),
        unavailable('sign-in page: missing in this app'),
      );
    });
  });

  group('a request', () {
    late HttpServer server;
    late Uri address;
    setUp(() async {
      // Otherwise the tests of widgets answer every request with 400.
      HttpOverrides.global = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      address = Uri.parse('http://127.0.0.1:${server.port}/a');
    });
    tearDown(() => server.close(force: true));

    test('sends headers and content, and returns any answer', () async {
      server.listen((request) async {
        final body = await utf8.decodeStream(request);
        request.response
          ..statusCode = 409
          ..write('${request.method} ${request.headers.value('X-Test')} $body')
          ..close().ignore();
      });
      expect(
        await HttpRequests().call(
          'POST',
          address,
          headers: {'X-Test': 'yes'},
          body: utf8.encode('tcx'),
        ),
        (status: 409, body: 'POST yes tcx'),
      );
    });

    test('takes the headers to no other address', () async {
      var asked = 0;
      server.listen((request) {
        asked++;
        request.response
          ..statusCode = 302
          ..headers.set('Location', '/b')
          ..close().ignore();
      });
      final answer = await HttpRequests().call('GET', address);
      expect((answer.status, asked), (302, 1));
    });

    test('is unreachable without a server, or without an answer', () async {
      server.listen((_) {});
      await expectLater(
        HttpRequests(answering: const Duration(milliseconds: 50))
            .call('GET', address),
        throwsA(isA<ProviderUnreachable>()),
      );
      await server.close(force: true);
      await expectLater(
        HttpRequests().call('GET', address),
        throwsA(isA<ProviderUnreachable>()),
      );
    });
  });
}

/// Notes with which options it is asked.
class _Storage extends Fake implements FlutterSecureStorage {
  final options = <IOSOptions?>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    options.add(invocation.namedArguments[#iOptions] as IOSOptions?);
    return Future<String?>.value();
  }
}
