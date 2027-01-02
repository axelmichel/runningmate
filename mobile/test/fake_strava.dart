import 'dart:convert';

import 'package:runningmate_companion/providers.dart';
import 'package:runningmate_companion/providers/provider_service.dart';
import 'package:runningmate_companion/providers/strava/strava.dart';
import 'package:runningmate_companion/providers/web_requests.dart';

import 'fake_provider.dart';

typedef Sent = ({
  String method,
  Uri url,
  Map<String, String> headers,
  String body,
});

/// Strava as its documentation describes it, without the network. What a test puts into [answers]
/// comes instead, one after the other.
class FakeStrava {
  FakeStrava(this.now);

  final DateTime Function() now;

  static const ProviderKey key = (id: '123', secret: 'geheim');
  static const credentials =
      '{"id":"123","secret":"geheim","refresh":"refresh 0"}';

  final sent = <Sent>[];

  /// Answers by a part of the address.
  final answers = <String, List<WebAnswer>>{};

  /// What the user allows on the page; null to leave it.
  Map<String, String>? allows = const {
    'code': 'c0de',
    'scope': 'read,activity:write,activity:read',
  };
  Uri? page;
  String? scheme;

  /// How often a token was handed out, and the token for the next one.
  int trades = 0;
  String refresh = 'refresh 0';
  final waits = <Duration>[];

  /// The pages of the list.
  List<List<Map<String, Object?>>> pages = [];

  late final strava = Strava(
    browser: ({required url, required scheme}) async {
      page = url;
      this.scheme = scheme;
      final allows = this.allows;
      return allows == null
          ? null
          : Uri.parse('runningmate://localhost').replace(
              queryParameters: {
                'state': url.queryParameters['state'],
                ...allows,
              },
            );
    },
    request: _answer,
    now: now,
    wait: (pause) async => waits.add(pause),
  );

  /// The provider of the app, but with this one behind it.
  late final provider = switch (providerOf('strava')!) {
    final real => ActivityProvider(
      id: real.id,
      name: real.name,
      icon: real.icon,
      canImport: real.canImport,
      canExport: real.canExport,
      importIsToCome: real.importIsToCome,
      healthApps: real.healthApps,
      ownApp: real.ownApp,
      service: () => strava,
    ),
  };

  /// The providers of the app, without network.
  List<ActivityProvider> providers([FakeProvider? garmin]) => [
    for (final provider in withFakeGarmin(garmin))
      provider.id == 'strava' ? this.provider : provider,
  ];

  Iterable<Sent> to(String part) =>
      sent.where((request) => '${request.url}'.contains(part));

  static WebAnswer json(Object body, {int status = 200}) =>
      (status: status, body: jsonEncode(body));

  /// How Strava says what is wrong with a request.
  static WebAnswer wrong(int status, String resource, [String field = '']) =>
      json(status: status, {
        'message': 'Bad Request',
        'errors': [
          {'resource': resource, 'field': field, 'code': 'invalid'},
        ],
      });

  static WebAnswer upload({String? error, int? activity}) => json(status: 201, {
    'id': 5,
    'error': error,
    'status': 'Your activity is …',
    'activity_id': activity,
  });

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
      '/api/v3/oauth/token' => json({
        'access_token': 'bearer ${++trades}',
        'refresh_token': refresh,
        'expires_at':
            now().add(const Duration(hours: 6)).millisecondsSinceEpoch ~/ 1000,
      }),
      '/api/v3/athlete/activities' => json(
        pages.elementAtOrNull(int.parse(url.queryParameters['page']!) - 1) ??
            const <Object>[],
      ),
      '/api/v3/uploads' => upload(),
      '/api/v3/uploads/5' => json(
        jsonDecode(upload(activity: 77).body) as Object,
      ),
      '/oauth/deauthorize' => json(<String, Object>{}),
      _ => (status: 404, body: ''),
    };
  }
}
