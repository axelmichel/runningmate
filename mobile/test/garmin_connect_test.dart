import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/theme/colors.dart';
import 'package:runningmate_companion/theme/theme.dart';
import 'package:runningmate_companion/health/values.dart';
import 'package:runningmate_companion/providers/garmin/garmin_connect.dart';
import 'package:runningmate_companion/providers/garmin/oauth1.dart';
import 'package:runningmate_companion/providers/provider_service.dart';
import 'package:runningmate_companion/providers/web_requests.dart';

typedef Sent = ({
  String method,
  Uri url,
  Map<String, String> headers,
  String body,
});

/// Garmin as the desktop app knows it, without the network. What a test puts into [answers] comes
/// instead, one after the other.
class FakeGarmin {
  final sent = <Sent>[];

  /// Answers by a part of the address.
  final answers = <String, List<WebAnswer>>{};
  int sessions = 0;
  String? ticket = 'ST-1';
  ({Uri url, Uri returnTo, Set<String> endsAt, String successTitle})? page;

  /// What the page is shown with.
  ({String title, String note, String script})? look;

  late final garmin = GarminConnect(
    page:
        ({
          required url,
          required returnTo,
          required endsAt,
          required successTitle,
          required title,
          required note,
          required script,
        }) async {
          look = (title: title, note: note, script: script);
          page = (
            url: url,
            returnTo: returnTo,
            endsAt: endsAt,
            successTitle: successTitle,
          );
          return ticket;
        },
    request: _answer,
    now: () => DateTime(2030, 5, 20, 15),
  );

  Iterable<Sent> to(String part) =>
      sent.where((request) => '${request.url}'.contains(part));

  Future<WebAnswer> _answer(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    sent.add((
      method: method,
      url: url,
      headers: headers,
      body: utf8.decode(body ?? const []),
    ));
    for (final MapEntry(:key, :value) in answers.entries) {
      if ('$url'.contains(key) && value.isNotEmpty) return value.removeAt(0);
    }
    return switch (url.path) {
      '/oauth_consumer.json' => json({
        'consumer_key': 'app',
        'consumer_secret': 'app secret',
      }),
      '/oauth-service/oauth/preauthorized' => (
        status: 200,
        body: 'oauth_token=to%2Fken&oauth_token_secret=se%26cret&mfa_token=m',
      ),
      '/oauth-service/oauth/exchange/user/2.0' => json({
        'access_token': 'bearer ${++sessions}',
      }),
      '/activitylist-service/activities/search/activities' => json(<Object>[]),
      _ => (status: 404, body: ''),
    };
  }

  static WebAnswer json(Object body, {int status = 200}) =>
      (status: status, body: jsonEncode(body));
}

void main() {
  final phone =
      TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
  late FakeGarmin fake;
  late GarminConnect garmin;
  const credentials = '{"token":"to/ken","secret":"se&cret","mfa":"m"}';
  setUp(() {
    fake = FakeGarmin();
    garmin = fake.garmin;
  });
  Matcher fails<T>([String? reason]) => throwsA(
    reason == null
        ? isA<T>()
        : isA<ProviderUnavailable>().having((e) => e.reason, 'step', reason),
  );
  Map<String, Object?> item(
    int id, {
    String type = 'running',
    Map<String, Object?> more = const {},
  }) => {
    'activityId': id,
    'activityType': {'typeKey': type},
    'startTimeGMT': '2030-05-20 06:00:00',
    'startTimeLocal': '2030-05-20 08:00:00',
    'duration': 1800.4,
    'distance': 5012.7,
    'calories': 300.2,
    ...more,
  };

  test('signs a request as in the example of the desktop app', () {
    // The well-known example of OAuth 1.0a, with a form.
    expect(
      oauth1Header(
        'POST',
        Uri.parse(
          'https://api.twitter.com/1.1/statuses/update.json?include_entities=true',
        ),
        body: const {
          'status': 'Hello Ladies + Gentlemen, a signed OAuth request!',
        },
        consumer: (
          key: 'xvz1evFS4wEEPTGEFPHBog',
          secret: 'kAcSOqF21Fu85e7zjz7ZN2U4ZRhfV3WpwPAoE3Z7kBw',
        ),
        token: (
          key: '370773112-GmHxMAgYyLbNEtIKZeRNFsMKPR9EyMZeS9weJAEb',
          secret: 'LswwdoUaIvS8ltyTt5jkRh4J50vUPVVHtR2YPi5kE',
        ),
        nonce: 'kYjzVBB8Y0ZFabxSWbWovY3uYSQ2pTgmZeNu2VS4cg',
        seconds: 1318622958,
      ),
      contains('oauth_signature="hCtSmYh%2BiHYCEqBWrE7C7hYmtUk%3D"'),
    );
    expect(percentEncode('aZ9-._~ /ä'), 'aZ9-._~%20%2F%C3%A4');
  });

  group('the login', () {
    test("shows Garmin's page and trades its ticket", () async {
      expect(await garmin.logIn(), credentials);
      final page = fake.page!;
      expect(page.url.host, 'sso.garmin.com');
      expect(page.url.path, '/sso/signin');
      expect(page.url.queryParameters['service'], '${page.returnTo}');
      expect('${page.returnTo}', 'https://sso.garmin.com/sso/embed');
      expect(page.endsAt, {'connect.garmin.com'});
      expect(page.successTitle, 'Success');
      final trade = fake.to('preauthorized').single;
      expect(trade.url.queryParameters, {
        'ticket': 'ST-1',
        'login-url': '${page.returnTo}',
        'accepts-mfa-tokens': 'true',
      });
      expect(
        trade.headers['Authorization'],
        contains('oauth_consumer_key="app"'),
      );
    });

    for (final (name, locales, title, note) in [
      (
        'English',
        [const Locale('en', 'US')],
        'Sign in to Garmin Connect',
        'Your sign-in details go only to Garmin.',
      ),
      (
        'French',
        [const Locale('fr', 'CA')],
        'Se connecter à Garmin Connect',
        'Tes identifiants ne sont envoyés qu’à Garmin.',
      ),
      (
        'German',
        [const Locale('de', 'DE')],
        'Bei Garmin Connect anmelden',
        'Deine Anmeldedaten gehen nur an Garmin.',
      ),
      (
        'German as the second language',
        [const Locale('es'), const Locale('de')],
        'Bei Garmin Connect anmelden',
        'Deine Anmeldedaten gehen nur an Garmin.',
      ),
      (
        'another language',
        [const Locale('es')],
        'Sign in to Garmin Connect',
        'Your sign-in details go only to Garmin.',
      ),
    ]) {
      test('says above the page whose it is, in $name', () async {
        phone.localesTestValue = locales;
        addTearDown(phone.clearLocalesTestValue);
        await garmin.logIn();
        expect((fake.look!.title, fake.look!.note), (title, note));
      });
    }

    test("styles only Garmin's page, in the colours of the app", () async {
      await garmin.logIn();
      final script = fake.look!.script;
      expect(
        script,
        contains("if (location.hostname !== 'sso.garmin.com') return;"),
      );
      String declaration(String name, Color color) =>
          '--$name: #${color.toARGB32().toRadixString(16).substring(2)};';
      final dark = script.indexOf('@media (prefers-color-scheme: dark)');
      for (final (colors, part) in [
        (AppColors.light, script.substring(0, dark)),
        (AppColors.dark, script.substring(dark)),
      ]) {
        for (final (name, color) in [
          ('background', colors.background),
          ('card', colors.card),
          ('border', colors.border),
          ('text', colors.text),
          ('primary', colors.primary),
          ('on-primary', colors.onPrimary),
        ]) {
          expect(part, contains(declaration(name, color)), reason: name);
        }
      }
      expect(script, contains('border-radius: ${AppRadius.row}px;'));
      expect(script, contains('border-radius: ${AppRadius.button}px;'));
      expect(script, contains('min-height: ${AppSpacing.tapTarget}px;'));
      expect(script, contains('-apple-system'));
      // A page that names no viewport would be shown as wide as on a desktop.
      expect(
        script,
        contains("""if (!document.querySelector('meta[name="viewport"]'))"""),
      );
      expect(
        script,
        contains("meta.content = 'width=device-width, initial-scale=1';"),
      );
      expect(script, contains("add('style', function (style) {"));
      // Only styles: nothing is hidden or shown, and nothing of the form is touched.
      expect(script, isNot(matches(RegExp(r'\b(display|visibility)\s*:'))));
      expect(
        script,
        isNot(
          matches(RegExp(r'\.(remove|setAttribute|action|value|submit)\b')),
        ),
      );
    });

    test('ends without a request if the user leaves the page', () async {
      fake.ticket = null;
      expect(await garmin.logIn(), isNull);
      expect(fake.sent, isEmpty);
    });

    for (final (name, at, answer, matcher) in [
      (
        'the ticket is not taken',
        'preauthorized',
        (status: 401, body: ''),
        fails<Object>('trading the ticket: HTTP 401'),
      ),
      (
        'there is no token',
        'preauthorized',
        (status: 200, body: '<html>'),
        fails<Object>('trading the ticket: no token'),
      ),
      (
        'there is a page instead of the token',
        'preauthorized',
        (status: 200, body: '<p style="width:100%;">'),
        fails<Object>('trading the ticket: unknown answer'),
      ),
      (
        'the key of the app is gone',
        'oauth_consumer',
        (status: 403, body: ''),
        fails<Object>('key of the app: HTTP 403'),
      ),
      (
        'the key of the app looks different',
        'oauth_consumer',
        (status: 200, body: '{}'),
        fails<Object>('key of the app: unknown answer'),
      ),
      (
        'the key of the app is empty',
        'oauth_consumer',
        (status: 200, body: 'null'),
        fails<Object>('key of the app: unknown answer'),
      ),
      (
        'Garmin has trouble',
        'preauthorized',
        (status: 503, body: ''),
        fails<ProviderUnreachable>(),
      ),
    ]) {
      test('says what does not work: $name', () async {
        fake.answers[at] = [answer];
        await expectLater(garmin.logIn(), matcher);
      });
    }
  });

  group('the session', () {
    final from = DateTime(2030, 5);

    test('is made from the token, and kept', () async {
      await garmin.activitiesSince(credentials, from);
      await garmin.activitiesSince(credentials, from);
      final exchange = fake.to('exchange').single;
      expect((exchange.method, exchange.body), ('POST', 'mfa_token=m'));
      expect(
        exchange.headers['Authorization'],
        contains('oauth_token="to%2Fken"'),
      );
      expect(fake.to('activitylist').map((r) => r.headers['Authorization']), [
        'Bearer bearer 1',
        'Bearer bearer 1',
      ]);
      // Others have their own.
      await garmin.activitiesSince('{"token":"b","secret":"c"}', from);
      expect(fake.sessions, 2);
      expect(fake.to('exchange').last.body, '');
      await garmin.logOut('{"token":"b","secret":"c"}');
      await garmin.activitiesSince('{"token":"b","secret":"c"}', from);
      expect(fake.sessions, 3);
    });

    test('is renewed once it ran out', () async {
      fake.answers['activitylist'] = [(status: 401, body: '')];
      expect(await garmin.activitiesSince(credentials, from), isEmpty);
      expect(
        fake.to('activitylist').last.headers['Authorization'],
        'Bearer bearer 2',
      );
    });

    test('ends if that does not help, or the token expired', () async {
      fake.answers['activitylist'] = [
        (status: 401, body: ''),
        (status: 401, body: ''),
      ];
      await expectLater(
        garmin.activitiesSince(credentials, from),
        fails<SignInExpired>(),
      );
      fake.answers['exchange'] = [(status: 401, body: '')];
      await expectLater(
        garmin.activitiesSince(credentials, from),
        fails<SignInExpired>(),
      );
      for (final broken in ['', '{}']) {
        await expectLater(
          garmin.activitiesSince(broken, from),
          fails<SignInExpired>(),
        );
      }
    });

    for (final (answer, matcher) in [
      (
        (status: 404, body: ''),
        fails<Object>('renewing the session: HTTP 404'),
      ),
      (
        (status: 200, body: '[]'),
        fails<Object>('renewing the session: unknown answer'),
      ),
      ((status: 429, body: ''), fails<ProviderUnreachable>()),
    ]) {
      test('says what does not work: ${answer.status}', () async {
        fake.answers['exchange'] = [answer];
        await expectLater(garmin.activitiesSince(credentials, from), matcher);
      });
    }
  });

  group('the list', () {
    test('has all pages, and what an activity needs', () async {
      fake.answers['activitylist'] = [
        FakeGarmin.json([
          for (var i = 0; i < GarminConnect.pageSize; i++) item(i),
        ]),
        FakeGarmin.json([
          item(
            1000,
            type: 'yoga',
            more: {'distance': 0.0, 'calories': null, 'startTimeGMT': null},
          ),
        ]),
      ];
      final all = await garmin.activitiesSince(
        credentials,
        DateTime(2030, 5, 1),
      );
      expect(all, hasLength(GarminConnect.pageSize + 1));
      final first = all.first;
      expect(first.id, '0');
      expect(first.sport, 'running');
      expect(first.start.isUtc, isFalse);
      expect(first.start.toUtc(), DateTime.utc(2030, 5, 20, 6));
      expect(first.duration, const Duration(milliseconds: 1800400));
      expect((first.distanceMeters, first.energyKcal), (5013, 300));
      final last = all.last;
      expect(last.start, DateTime(2030, 5, 20, 8));
      expect((last.distanceMeters, last.energyKcal), (null, null));
      expect(
        [for (final r in fake.to('activitylist')) r.url.queryParameters],
        [
          for (final start in ['0', '100'])
            {
              // A day more on both sides, for other time zones.
              'startDate': '2030-04-30',
              'endDate': '2030-05-21',
              'start': start,
              'limit': '100',
            },
        ],
      );
    });

    test('has nothing from before', () async {
      fake.answers['activitylist'] = [
        FakeGarmin.json([item(1)]),
      ];
      expect(
        await garmin.activitiesSince(credentials, DateTime(2030, 5, 21)),
        isEmpty,
      );
    });

    for (final (answer, matcher) in [
      ((status: 403, body: ''), fails<Object>('list of activities: HTTP 403')),
      (
        (status: 200, body: '<html>'),
        fails<Object>('list of activities: unknown answer'),
      ),
      (
        (status: 200, body: '[{"activityId":"new"}]'),
        fails<Object>('list of activities: unknown answer'),
      ),
      (
        (status: 200, body: '[null]'),
        fails<Object>('list of activities: unknown answer'),
      ),
      ((status: 502, body: ''), fails<ProviderUnreachable>()),
    ]) {
      test(
        'says what does not work: ${answer.status} ${answer.body}',
        () async {
          fake.answers['activitylist'] = [answer];
          await expectLater(
            garmin.activitiesSince(credentials, DateTime(2030)),
            matcher,
          );
        },
      );
    }
  });

  test('loads a recording; one that is refused leaves the others', () async {
    fake.answers['activity/7'] = [
      (status: 200, body: '<tcx/>'),
      (status: 404, body: ''),
      (status: 500, body: ''),
      (status: 429, body: ''),
    ];
    expect(utf8.decode(await garmin.load(credentials, '7')), '<tcx/>');
    expect(
      fake.to('download').single.url.path,
      '/download-service/export/tcx/activity/7',
    );
    for (var i = 0; i < 2; i++) {
      await expectLater(
        garmin.load(credentials, '7'),
        throwsA(
          isA<ProviderRefusal>().having((e) => e.isFinal, 'final', false),
        ),
      );
    }
    await expectLater(
      garmin.load(credentials, '7'),
      fails<ProviderUnreachable>(),
    );
  });

  group('an upload', () {
    WebAnswer result(
      int status, {
      List<Object> successes = const [],
      List<Object> failures = const [],
    }) => FakeGarmin.json(status: status, {
      'detailedImportResult': {'successes': successes, 'failures': failures},
    });
    Map<String, Object> failure(String text, [int? id]) => {
      'internalId': ?id,
      'messages': [
        {'code': 202, 'content': text},
      ],
    };

    test('sends the file', () async {
      fake.answers['upload-service'] = [
        result(
          201,
          successes: [
            {'internalId': 9},
          ],
        ),
      ];
      expect(await garmin.upload(credentials, 'run', '<tcx>ä</tcx>'), (
        id: '9',
        isNew: true,
      ));
      final sent = fake.to('upload-service').single;
      expect((sent.method, sent.url.path), ('POST', '/upload-service/upload'));
      final boundary = sent.headers['Content-Type']!.split('boundary=').last;
      expect(sent.body, startsWith('--$boundary\r\n'));
      expect(sent.body, contains('name="file"; filename="run.tcx"\r\n'));
      expect(sent.body, endsWith('\r\n\r\n<tcx>ä</tcx>\r\n--$boundary--\r\n'));
    });

    test('is understood in all its answers', () {
      expect(uploadResult(result(202)), (id: null, isNew: true));
      expect(
        uploadResult(
          result(409, failures: [failure('Duplicate Activity.', 5)]),
        ),
        (id: '5', isNew: false),
      );
      expect(
        uploadResult(result(200, failures: [failure('duplicate activity')])),
        (id: null, isNew: false),
      );
      expect(uploadResult((status: 409, body: 'x')), (id: null, isNew: false));
      for (final (answer, reason, isFinal) in [
        (result(200, failures: [failure('Bad file')]), 'Bad file', true),
        (
          result(
            400,
            failures: [
              {'messages': 'none'},
            ],
          ),
          'HTTP 400',
          true,
        ),
        (
          result(
            200,
            failures: [
              {'messages': <Object>[]},
            ],
          ),
          'HTTP 200',
          true,
        ),
        ((status: 413, body: ''), 'HTTP 413', true),
        // Only what is said about the file counts for good.
        ((status: 400, body: '<html>'), 'HTTP 400', false),
        ((status: 500, body: ''), 'HTTP 500', false),
      ]) {
        expect(
          () => uploadResult(answer),
          throwsA(
            isA<ProviderRefusal>()
                .having((e) => e.reason, 'reason', reason)
                .having((e) => e.isFinal, 'final', isFinal),
          ),
        );
      }
    });

    for (final (answer, matcher) in [
      ((status: 429, body: ''), fails<ProviderUnreachable>()),
      ((status: 408, body: ''), fails<ProviderUnreachable>()),
      ((status: 302, body: ''), fails<Object>('upload: HTTP 302')),
      ((status: 403, body: '<html>'), fails<Object>('upload: HTTP 403')),
      ((status: 404, body: '{}'), fails<Object>('upload: HTTP 404')),
      ((status: 200, body: '<html>'), fails<Object>('upload: unknown answer')),
      ((status: 202, body: ''), fails<Object>('upload: unknown answer')),
      ((status: 200, body: '{}'), fails<Object>('upload: unknown answer')),
    ]) {
      test(
        'says nothing about the file: ${answer.status} ${answer.body}',
        () async {
          fake.answers['upload-service'] = [answer];
          await expectLater(garmin.upload(credentials, 'run', ''), matcher);
        },
      );
    }
  });

  test('knows the sports', () {
    for (final (type, family) in [
      ('running', SportFamily.running),
      ('trail_running', SportFamily.running),
      ('treadmill_running', SportFamily.running),
      ('virtual_run', SportFamily.running),
      ('cycling', SportFamily.cycling),
      ('mountain_biking', SportFamily.cycling),
      ('hiking', SportFamily.walking),
      ('gravel_cycling', SportFamily.cycling),
      ('indoor_cycling', SportFamily.cycling),
      ('walking', SportFamily.walking),
      ('casual_walking', SportFamily.walking),
      ('yoga', SportFamily.other),
      ('lap_swimming', SportFamily.other),
      ('', SportFamily.other),
    ]) {
      final found = sportFamily(garminSport(type));
      expect(found, family, reason: type);
    }
  });
}
