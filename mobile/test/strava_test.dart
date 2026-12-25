import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/values.dart';
import 'package:runningmate_companion/providers/provider_service.dart';
import 'package:runningmate_companion/providers/strava/strava.dart';
import 'package:runningmate_companion/providers/web_requests.dart';

import 'fake_strava.dart';

/// The module for Strava alone: its requests, and what its answers mean.
void main() {
  late DateTime now;
  late FakeStrava fake;
  late Strava strava;
  late List<(String, String)> renewals;
  const credentials = FakeStrava.credentials;
  final from = DateTime(2030, 5);
  setUp(() {
    now = DateTime(2030, 5, 20, 15);
    fake = FakeStrava(() => now);
    renewals = [];
    strava = fake.strava
      ..onRenewed = (before, renewed) async => renewals.add((before, renewed));
  });
  Matcher fails<T>([String? reason]) => throwsA(
    reason == null
        ? isA<T>()
        : isA<ProviderUnavailable>().having((e) => e.reason, 'step', reason),
  );

  group('the login', () {
    test("shows Strava's page and trades its code", () async {
      expect(await strava.logIn(FakeStrava.key), credentials);
      final page = fake.page!;
      expect(
        '${page.origin}${page.path}',
        'https://www.strava.com/oauth/mobile/authorize',
      );
      final query = {...page.queryParameters};
      expect(query.remove('state'), hasLength(32));
      expect(query, {
        'client_id': '123',
        'redirect_uri': 'runningmate://localhost',
        'response_type': 'code',
        'approval_prompt': 'auto',
        'scope': 'activity:read,activity:write',
      });
      expect(fake.scheme, 'runningmate');
      // The secret only goes to Strava, and not in an address.
      final trade = fake.sent.single;
      expect(
        (trade.method, '${trade.url}'),
        ('POST', 'https://www.strava.com/api/v3/oauth/token'),
      );
      expect(Uri.splitQueryString(trade.body), {
        'client_id': '123',
        'client_secret': 'geheim',
        'grant_type': 'authorization_code',
        'code': 'c0de',
      });
      // The token it came with is used.
      await strava.activitiesSince(credentials, from);
      expect(fake.trades, 1);
      expect(
        fake.to('athlete').single.headers['Authorization'],
        'Bearer bearer 1',
      );
    });

    test('ends without a request if the user leaves or refuses', () async {
      for (final allows in [
        null,
        {'error': 'access_denied'},
      ]) {
        fake.allows = allows;
        expect(await strava.logIn(FakeStrava.key), isNull);
      }
      expect(fake.sent, isEmpty);
    });

    test('needs the permission to upload and to see what is there', () async {
      for (final scope in ['read,activity:write', 'read,activity:read', '']) {
        fake.allows = {'code': 'c0de', 'scope': scope};
        await expectLater(
          strava.logIn(FakeStrava.key),
          fails<PermissionMissing>(),
        );
      }
      expect(fake.sent, isEmpty);
      fake.allows = {
        'code': 'c0de',
        'scope': 'activity:write,activity:read_all',
      };
      expect(await strava.logIn(FakeStrava.key), isNotNull);
    });

    for (final (name, allows, matcher) in [
      (
        'the answer to another login',
        {'code': 'c0de', 'state': 'other'},
        fails<Object>('sign-in page: unknown answer'),
      ),
      (
        'no code',
        {'scope': 'activity:write,activity:read'},
        fails<Object>('sign-in page: signed in without a code'),
      ),
    ]) {
      test('says what does not work: $name', () async {
        fake.allows = allows;
        await expectLater(strava.logIn(FakeStrava.key), matcher);
        expect(fake.sent, isEmpty);
      });
    }

    for (final (name, answer, matcher) in [
      (
        'the client ID is wrong',
        FakeStrava.wrong(400, 'Application', 'client_id'),
        fails<KeyRefused>(),
      ),
      (
        'the secret is wrong',
        FakeStrava.wrong(401, 'Application', 'client_secret'),
        fails<KeyRefused>(),
      ),
      (
        'the code is not taken',
        FakeStrava.wrong(400, 'AuthorizationCode', 'code'),
        fails<Object>('trading the code: HTTP 400'),
      ),
      (
        'there is no token',
        (status: 200, body: '{}'),
        fails<Object>('trading the code: unknown answer'),
      ),
      (
        'there is a page instead',
        (status: 200, body: '<html>'),
        fails<Object>('trading the code: unknown answer'),
      ),
      (
        'Strava has trouble',
        (status: 503, body: ''),
        fails<ProviderUnreachable>(),
      ),
      (
        'too many requests',
        (status: 429, body: ''),
        fails<ProviderUnreachable>(),
      ),
    ]) {
      test('says what does not work: $name', () async {
        fake.answers['oauth/token'] = [answer];
        await expectLater(strava.logIn(FakeStrava.key), matcher);
      });
    }

    test('needs a key', () async {
      await expectLater(strava.logIn(), fails<KeyRefused>());
      expect(fake.page, isNull);
    });
  });

  group('the session', () {
    test(
      'is made from the refresh token, and kept until it runs out',
      () async {
        await strava.activitiesSince(credentials, from);
        await strava.activitiesSince(credentials, from);
        expect(Uri.splitQueryString(fake.to('oauth').single.body), {
          'client_id': '123',
          'client_secret': 'geheim',
          'grant_type': 'refresh_token',
          'refresh_token': 'refresh 0',
        });
        now = now.add(const Duration(hours: 5, minutes: 56));
        await strava.activitiesSince(credentials, from);
        expect(fake.trades, 2);
        // The same token need not be stored again.
        expect(renewals, isEmpty);
      },
    );

    test('is another one for other credentials', () async {
      await strava.activitiesSince(credentials, from);
      await strava.activitiesSince(
        '{"id":"123","secret":"geheim","refresh":"other"}',
        from,
      );
      expect(fake.to('oauth').last.body, contains('refresh_token=other'));
    });

    test('goes on with the token that replaced the first one', () async {
      fake.refresh = 'refresh 1';
      await strava.activitiesSince(credentials, from);
      const renewed = '{"id":"123","secret":"geheim","refresh":"refresh 1"}';
      expect(renewals, [(credentials, renewed)]);
      now = now.add(const Duration(hours: 7));
      await strava.activitiesSince(credentials, from);
      expect(fake.to('oauth').last.body, contains('refresh_token=refresh+1'));
      expect(renewals, hasLength(1));
    });

    test('stores a new token with the next request if that failed', () async {
      fake.refresh = 'refresh 1';
      var isLocked = true;
      strava.onRenewed = (before, renewed) async {
        if (isLocked) throw Exception('locked');
        renewals.add((before, renewed));
      };
      await expectLater(
        strava.activitiesSince(credentials, from),
        fails<Exception>(),
      );
      isLocked = false;
      await strava.activitiesSince(credentials, from);
      expect(renewals, hasLength(1));
      expect(fake.trades, 1);
    });

    test('is renewed once if a request is refused', () async {
      fake.answers['athlete'] = [(status: 401, body: '')];
      expect(await strava.activitiesSince(credentials, from), isEmpty);
      expect(
        fake.to('athlete').map((request) => request.headers['Authorization']),
        ['Bearer bearer 1', 'Bearer bearer 2'],
      );
      fake.answers['athlete'] = [
        (status: 401, body: ''),
        (status: 401, body: ''),
      ];
      await expectLater(
        strava.activitiesSince(credentials, from),
        fails<SignInExpired>(),
      );
    });

    for (final (name, answer, matcher) in [
      (
        'the login was taken back',
        FakeStrava.wrong(400, 'RefreshToken', 'refresh_token'),
        fails<SignInExpired>(),
      ),
      ('nothing is said', (status: 401, body: ''), fails<SignInExpired>()),
      (
        'the secret was changed',
        FakeStrava.wrong(401, 'Application'),
        fails<KeyRefused>(),
      ),
      (
        'another answer',
        (status: 403, body: ''),
        fails<Object>('renewing the session: HTTP 403'),
      ),
    ]) {
      test('ends: $name', () async {
        fake.answers['oauth/token'] = [answer];
        await expectLater(strava.activitiesSince(credentials, from), matcher);
      });
    }

    test('ends with credentials that cannot be read', () async {
      for (final broken in ['', '{}', '[]']) {
        await expectLater(
          strava.activitiesSince(broken, from),
          fails<SignInExpired>(),
        );
      }
      expect(fake.sent, isEmpty);
    });

    test('is given back at the end', () async {
      await strava.logOut(credentials);
      final end = fake.to('deauthorize').single;
      expect(
        (end.method, end.headers['Authorization']),
        ('POST', 'Bearer bearer 1'),
      );
      // Nothing of it is kept.
      await strava.activitiesSince(credentials, from);
      expect(fake.trades, 2);
    });
  });

  group('the list', () {
    Map<String, Object?> item(int id, [Map<String, Object?> more = const {}]) =>
        {
          'id': id,
          'sport_type': 'Run',
          'start_date': '2030-05-20T06:00:00Z',
          'moving_time': 1800,
          'elapsed_time': 2000,
          'distance': 5012.7,
          ...more,
        };

    test('goes on until a page is empty', () async {
      // A page can be short without being the last.
      fake.pages = [
        [
          item(1),
          item(2, {'distance': 0.0, 'sport_type': null, 'type': 'Hike'}),
        ],
        [item(3)],
      ];
      final all = await strava.activitiesSince(credentials, from);
      expect(all.map((activity) => activity.id), ['1', '2', '3']);
      final first = all.first;
      expect(first.start.isUtc, isFalse);
      expect(first.start.toUtc(), DateTime.utc(2030, 5, 20, 6));
      expect(
        (first.sport, first.duration, first.distanceMeters),
        ('running', const Duration(minutes: 30), 5013),
      );
      expect((all[1].sport, all[1].distanceMeters), ('hiking', null));
      expect(
        [for (final r in fake.to('athlete')) r.url.queryParameters],
        [
          for (final page in ['1', '2', '3'])
            {
              // Strava leaves out the second itself.
              'after': '${from.millisecondsSinceEpoch ~/ 1000 - 1}',
              'page': page,
              'per_page': '200',
            },
        ],
      );
    });

    for (final (answer, matcher) in <(WebAnswer, Matcher)>[
      ((status: 403, body: ''), fails<Object>('list of activities: HTTP 403')),
      (
        (status: 200, body: '<html>'),
        fails<Object>('list of activities: unknown answer'),
      ),
      (
        (status: 200, body: '[{"id":"new"}]'),
        fails<Object>('list of activities: unknown answer'),
      ),
      ((status: 429, body: ''), fails<ProviderUnreachable>()),
    ]) {
      test(
        'says what does not work: ${answer.status} ${answer.body}',
        () async {
          fake.answers['athlete'] = [answer];
          await expectLater(strava.activitiesSince(credentials, from), matcher);
        },
      );
    }
  });

  test('hands over no recording', () async {
    await expectLater(strava.load(credentials, '7'), fails<ProviderRefusal>());
    expect(fake.sent, isEmpty);
  });

  group('an upload', () {
    Future<Uploaded> upload([String tcx = '<tcx>ä</tcx>']) =>
        strava.upload(credentials, 'run', tcx);
    Matcher refuses(String reason, {required bool isFinal}) => throwsA(
      isA<ProviderRefusal>()
          .having((e) => e.reason, 'reason', reason)
          .having((e) => e.isFinal, 'final', isFinal),
    );

    test('sends the file and asks until it is read', () async {
      fake.answers['uploads/5'] = [FakeStrava.upload().ok];
      expect(await upload(), (id: '77', isNew: true));
      final sent = fake.to('uploads').first;
      expect((sent.method, sent.url.path), ('POST', '/api/v3/uploads'));
      final boundary = sent.headers['Content-Type']!.split('boundary=').last;
      expect(sent.body, startsWith('--$boundary\r\n'));
      expect(sent.body, contains('name="data_type"\r\n\r\ntcx\r\n'));
      expect(sent.body, contains('name="external_id"\r\n\r\nrun\r\n'));
      expect(sent.body, contains('name="file"; filename="run.tcx"\r\n'));
      expect(sent.body, endsWith('\r\n\r\n<tcx>ä</tcx>\r\n--$boundary--\r\n'));
      expect(fake.to('uploads/5'), hasLength(2));
      expect(fake.waits, Strava.pauses.take(2));
    });

    test('calls a hike as Strava does', () async {
      await upload('<Activity Sport="Hike">');
      expect(
        fake.to('uploads').first.body,
        contains('<Activity Sport="Hiking">'),
      );
    });

    test('of what is there already is none', () async {
      for (final (error, id) in [
        ('run.tcx duplicate of activity 42', '42'),
        ("run.tcx duplicate of <a href='/activities/43'>Run</a>", '43'),
        ('duplicate', null),
      ]) {
        fake.answers['uploads/5'] = [FakeStrava.upload(error: error).ok];
        expect(await upload(), (id: id, isNew: false));
      }
    });

    test('can be refused for good, or for now', () async {
      const reason = 'Time information is missing from file.';
      fake.answers['uploads/5'] = [FakeStrava.upload(error: reason).ok];
      await expectLater(upload(), refuses(reason, isFinal: true));
      for (final (status, isFinal) in [
        (400, false),
        (413, true),
        (422, true),
        (500, false),
      ]) {
        fake.answers['uploads'] = [(status: status, body: '')];
        await expectLater(upload(), refuses('HTTP $status', isFinal: isFinal));
      }
    });

    test('that takes long is tried again another time', () async {
      fake.answers['uploads/5'] = [
        for (final _ in Strava.pauses) FakeStrava.upload().ok,
      ];
      await expectLater(upload(), refuses('still processed', isFinal: false));
      expect(fake.waits, Strava.pauses);
      // Done with the last question.
      fake.answers['uploads/5'] = [
        for (final _ in Strava.pauses.skip(1)) FakeStrava.upload().ok,
      ];
      expect(await upload(), (id: '77', isNew: true));
    });

    for (final (at, answer, matcher) in <(String, WebAnswer, Matcher)>[
      ('uploads', (status: 429, body: ''), fails<ProviderUnreachable>()),
      ('uploads', (status: 403, body: ''), fails<Object>('upload: HTTP 403')),
      (
        'uploads',
        (status: 201, body: '<html>'),
        fails<Object>('upload: unknown answer'),
      ),
      ('uploads/5', (status: 429, body: ''), fails<ProviderUnreachable>()),
      ('uploads/5', (status: 404, body: ''), fails<Object>('upload: HTTP 404')),
    ]) {
      test('says nothing about the file: $at ${answer.status}', () async {
        fake.answers[at] = [answer];
        await expectLater(upload(), matcher);
      });
    }
  });

  test('knows the sports', () {
    for (final (type, family) in [
      ('Run', SportFamily.running),
      ('TrailRun', SportFamily.running),
      ('VirtualRun', SportFamily.running),
      ('Ride', SportFamily.cycling),
      ('GravelRide', SportFamily.cycling),
      ('VirtualRide', SportFamily.cycling),
      ('Walk', SportFamily.walking),
      ('Hike', SportFamily.walking),
      ('Swim', SportFamily.other),
      ('', SportFamily.other),
    ]) {
      expect(sportFamily(stravaSport(type)), family, reason: type);
    }
  });
}

extension on WebAnswer {
  /// The same with the status of a question.
  WebAnswer get ok => (status: 200, body: body);
}
