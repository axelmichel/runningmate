import 'dart:convert';
import 'dart:math';

import '../provider_service.dart';
import '../sign_in_page.dart';
import '../web_requests.dart';
import 'oauth1.dart';

/// Garmin Connect, the way the desktop app reaches it (`garmin/client.rs`), but with the login on
/// Garmin's own page (ADR-0012). Garmin does not support this officially, so any step can stop
/// working: then this throws [ProviderUnavailable] with the step.
///
/// The login ends with a ticket. It is traded for an OAuth1 token, which is valid for about a year
/// and is all that is kept, and that for a token of some hours for the requests.
class GarminConnect implements ProviderService {
  GarminConnect({
    this._page = showSignInPage,
    WebRequest? request,
    this._now = DateTime.now,
  }) : _request = request ?? HttpRequests().call;

  static final _embed = Uri.parse('https://sso.garmin.com/sso/embed');
  static const _oauth = 'https://connectapi.garmin.com/oauth-service/oauth';
  static const _api = 'https://connectapi.garmin.com';

  /// The key of Garmin's own app, published by the library garth.
  static final _consumerUrl = Uri.parse(
    'https://thegarth.s3.amazonaws.com/oauth_consumer.json',
  );
  static const _oauthAgent = 'com.garmin.android.apps.connectmobile';
  static const _apiAgent = 'GCM-iOS-5.7.2.1';

  /// How many activities are listed at once.
  static const pageSize = 100;

  final SignInPage _page;
  final WebRequest _request;
  final DateTime Function() _now;
  Secret? _consumer;

  /// The token for the requests, and the credentials it was made from.
  (String credentials, String bearer)? _session;

  static Uri get signInUrl => Uri.https('sso.garmin.com', '/sso/signin', {
    'id': 'gauth-widget',
    'embedWidget': 'true',
    for (final name in const [
      'gauthHost',
      'service',
      'source',
      'redirectAfterAccountLoginUrl',
      'redirectAfterAccountCreationUrl',
    ])
      name: '$_embed',
  });

  @override
  Future<String?> logIn() async {
    final ticket = await _page(
      url: signInUrl,
      returnTo: _embed,
      endsAt: const {'connect.garmin.com'},
      successTitle: 'Success',
    );
    if (ticket == null) return null;
    final url = Uri.parse('$_oauth/preauthorized').replace(
      queryParameters: {
        'ticket': ticket,
        'login-url': '$_embed',
        'accepts-mfa-tokens': 'true',
      },
    );
    final answer = await _signed('GET', url);
    const step = 'trading the ticket';
    if (answer.status != 200) throw _unexpected(step, answer);
    final fields = _read(
      step,
      answer,
      (fields) => fields as Map<String, String>,
      decode: Uri.splitQueryString,
    );
    if (fields case {
      'oauth_token': final String token,
      'oauth_token_secret': final String secret,
    }) {
      return jsonEncode({
        'token': token,
        'secret': secret,
        'mfa': ?fields['mfa_token'],
      });
    }
    throw const ProviderUnavailable('$step: no token');
  }

  static ProviderFailure _unexpected(String step, WebAnswer answer) =>
      // Too slow, too many requests, or trouble at Garmin that passes.
      const [408, 429].contains(answer.status) || answer.status >= 500
      ? ProviderUnreachable('$step: HTTP ${answer.status}')
      : ProviderUnavailable('$step: HTTP ${answer.status}');

  /// The fields of an answer; one that is not as expected means that Garmin changed something.
  static T _read<T>(
    String step,
    WebAnswer answer,
    T Function(dynamic) read, {
    Object? Function(String body) decode = jsonDecode,
  }) {
    try {
      return read(decode(answer.body));
    } on FormatException {
      throw ProviderUnavailable('$step: unknown answer');
      // ignore: avoid_catching_errors, a missing or different field, or a page instead of fields
    } on Error {
      throw ProviderUnavailable('$step: unknown answer');
    }
  }

  Future<Secret> _findConsumer() async {
    if (_consumer case final known?) return known;
    const step = 'key of the app';
    final answer = await _request('GET', _consumerUrl);
    if (answer.status != 200) throw _unexpected(step, answer);
    final Secret consumer = _read(
      step,
      answer,
      (json) => (
        key: json['consumer_key'] as String,
        secret: json['consumer_secret'] as String,
      ),
    );
    return _consumer = consumer;
  }

  Future<WebAnswer> _signed(
    String method,
    Uri url, {
    Secret? token,
    Map<String, String>? form,
  }) async => _request(
    method,
    url,
    headers: {
      'Authorization': oauth1Header(
        method,
        url,
        body: form ?? const {},
        consumer: await _findConsumer(),
        token: token,
        nonce: _nonce(),
        seconds: _now().millisecondsSinceEpoch ~/ 1000,
      ),
      'User-Agent': _oauthAgent,
      if (form != null) 'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: form == null
        ? null
        : ascii.encode(
            [
              for (final MapEntry(:key, :value) in form.entries)
                '${percentEncode(key)}=${percentEncode(value)}',
            ].join('&'),
          ),
  );

  static String _nonce() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  Future<String> _bearer(String credentials) async {
    if (_session case (final known, final bearer) when known == credentials) {
      return bearer;
    }
    final (Secret token, String? mfa) = switch (_stored(credentials)) {
      {'token': final String key, 'secret': final String secret} && final all =>
        ((key: key, secret: secret), all['mfa'] as String?),
      _ => throw const SignInExpired(),
    };
    final answer = await _signed(
      'POST',
      Uri.parse('$_oauth/exchange/user/2.0'),
      token: token,
      form: {'mfa_token': ?mfa},
    );
    const step = 'renewing the session';
    if (answer.status == 401) throw const SignInExpired();
    if (answer.status != 200) throw _unexpected(step, answer);
    final bearer = _read(
      step,
      answer,
      (json) => json['access_token'] as String,
    );
    _session = (credentials, bearer);
    return bearer;
  }

  static Object? _stored(String credentials) {
    try {
      return jsonDecode(credentials);
    } on FormatException {
      return null;
    }
  }

  /// A request with the token, which is renewed once if it ran out.
  Future<WebAnswer> _authorized(
    String credentials,
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    for (var isAgain = false; ; isAgain = true) {
      final bearer = await _bearer(credentials);
      final answer = await _request(
        method,
        url,
        headers: {
          'Authorization': 'Bearer $bearer',
          'User-Agent': _apiAgent,
          ...headers,
        },
        body: body,
      );
      if (answer.status != 401) return answer;
      _session = null;
      if (isAgain) throw const SignInExpired();
    }
  }

  @override
  Future<List<RemoteActivity>> activitiesSince(
    String credentials,
    DateTime from,
  ) async {
    const step = 'list of activities';
    String day(DateTime time) => time.toIso8601String().substring(0, 10);
    // Garmin goes by the day at the place of the activity, which can be another one here.
    final first = DateTime(from.year, from.month, from.day - 1);
    final now = _now();
    final last = DateTime(now.year, now.month, now.day + 1);
    final all = <RemoteActivity>[];
    for (var start = 0; ; start += pageSize) {
      final answer = await _authorized(
        credentials,
        'GET',
        Uri.parse('$_api/activitylist-service/activities/search/activities')
            .replace(
              queryParameters: {
                'startDate': day(first),
                'endDate': day(last),
                'start': '$start',
                'limit': '$pageSize',
              },
            ),
      );
      if (answer.status != 200) throw _unexpected(step, answer);
      final page = _read(
        step,
        answer,
        (json) => [for (final item in json as List) _activity(item)],
      );
      all.addAll(page);
      if (page.length < pageSize) break;
    }
    return [
      for (final activity in all)
        if (!activity.start.isBefore(from)) activity,
    ];
  }

  static RemoteActivity _activity(dynamic json) => RemoteActivity(
    id: '${json['activityId'] as int}',
    sport: garminSport((json['activityType']?['typeKey'] ?? '') as String),
    start: switch (json['startTimeGMT']) {
      final String utc => DateTime.parse('${utc}Z').toLocal(),
      _ => DateTime.parse(json['startTimeLocal'] as String),
    },
    duration: Duration(
      milliseconds: (((json['duration'] ?? 0) as num) * 1000).round(),
    ),
    distanceMeters: _positive(json['distance']),
    energyKcal: _positive(json['calories']),
  );

  static int? _positive(dynamic value) => switch (value) {
    final num number when number.round() > 0 => number.round(),
    _ => null,
  };

  @override
  Future<String> load(String credentials, String id) async {
    final answer = await _authorized(
      credentials,
      'GET',
      Uri.parse('$_api/download-service/export/tcx/activity/$id'),
    );
    if (answer.status == 429) throw _unexpected('download', answer);
    if (answer.status != 200) {
      throw ProviderRefusal('HTTP ${answer.status}', isFinal: false);
    }
    return answer.body;
  }

  @override
  Future<Uploaded> upload(String credentials, String name, String tcx) async {
    final boundary = 'runningmate-${_nonce()}';
    final answer = await _authorized(
      credentials,
      'POST',
      Uri.parse('$_api/upload-service/upload'),
      headers: {'Content-Type': 'multipart/form-data; boundary=$boundary'},
      body: utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="file"; filename="$name.tcx"\r\n'
        'Content-Type: application/octet-stream\r\n\r\n'
        '$tcx\r\n--$boundary--\r\n',
      ),
    );
    return uploadResult(answer);
  }

  /// Nothing of Garmin's has to be told: the token is just forgotten, as the desktop app does.
  @override
  Future<void> logOut(String credentials) async => _session = null;
}

/// What Garmin's answer to an upload means: 201 or 202 on success, 409 for one it has already. Only
/// an answer that is about the file counts for good. Another page in its place, whatever its status,
/// says nothing about the file.
Uploaded uploadResult(WebAnswer answer) {
  final known = switch (_jsonOf(answer.body)) {
    {'detailedImportResult': final Map<String, dynamic> details} => details,
    _ => null,
  };
  final details = known ?? const <String, dynamic>{};
  List<Map<String, dynamic>> items(String name) => [
    if (details[name] case final List<dynamic> all)
      for (final item in all)
        if (item is Map<String, dynamic>) item,
  ];
  String? idOf(Map<String, dynamic>? item) => switch (item?['internalId']) {
    final int id => '$id',
    _ => null,
  };
  final created = items('successes').firstOrNull;
  if (created != null) return (id: idOf(created), isNew: true);
  final failures = items('failures');
  final messages = [
    for (final failure in failures)
      if (failure['messages'] case final List<dynamic> all)
        for (final message in all)
          if (message case {'content': final String content})
            (failure, content),
  ];
  final duplicate = messages
      .where((message) => message.$2.toLowerCase().contains('duplicate'))
      .firstOrNull;
  if (answer.status == 409 || duplicate != null) {
    return (id: idOf(duplicate?.$1), isNew: false);
  }
  final status = answer.status;
  if (known != null && failures.isEmpty && status >= 200 && status < 300) {
    return (id: null, isNew: true);
  }
  // Too large, of another kind, or not readable: also said without a reason.
  final isAboutFile = known != null || const [413, 415, 422].contains(status);
  if (isAboutFile || status == 400 || status >= 500) {
    throw ProviderRefusal(
      messages.firstOrNull?.$2 ?? 'HTTP $status',
      isFinal: isAboutFile && status < 500,
    );
  }
  throw status >= 200 && status < 300
      ? const ProviderUnavailable('upload: unknown answer')
      : GarminConnect._unexpected('upload', answer);
}

Object? _jsonOf(String body) {
  try {
    return jsonDecode(body);
  } on FormatException {
    return null;
  }
}

/// The sport of the app for a type of Garmin.
String garminSport(String type) => switch (type) {
  'treadmill_running' ||
  'indoor_running' ||
  'virtual_run' => 'running_treadmill',
  'indoor_cycling' || 'virtual_ride' => 'biking_stationary',
  'indoor_walking' => 'walking_treadmill',
  'hiking' => 'hiking',
  'lap_swimming' => 'swimming_pool',
  'open_water_swimming' => 'swimming_open_water',
  'yoga' || 'pilates' || 'strength_training' => type,
  _ when type.contains('running') => 'running',
  _
      when type.contains('cycling') ||
          type.contains('biking') ||
          type.endsWith('_bike') =>
    'biking',
  _ when type.contains('walking') => 'walking',
  _ => 'other',
};
