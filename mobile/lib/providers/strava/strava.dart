import 'dart:convert';
import 'dart:typed_data';

import '../provider_service.dart';
import '../sign_in_page.dart';
import '../web_requests.dart';

/// What Strava hands out for a login: the [bearer] for the requests until it [expires], and the
/// [refresh] token for the next ones, which Strava can replace every time.
typedef _Tokens = ({String bearer, String refresh, DateTime expires});

/// Strava, through its official interface and with an app the user made there (ADR-0014). Only to
/// upload: it also lists what is there already, but no recording comes from it.
///
/// The credentials are the client ID and secret of that app with the refresh token.
class Strava implements RenewsCredentials {
  Strava({
    this._browser = showSignInBrowser,
    WebRequest? request,
    this._now = DateTime.now,
    this._wait = Future<void>.delayed,
  }) : _request = request ?? HttpRequests().call;

  static const _site = 'https://www.strava.com';
  static const _api = '$_site/api/v3';
  static const _scheme = 'runningmate';

  /// What the user enters at Strava for the way back.
  static const callbackDomain = 'localhost';

  /// How many activities are listed at once.
  static const pageSize = 200;

  /// How long to wait before each question whether an upload is done.
  static const pauses = [
    Duration(seconds: 2),
    Duration(seconds: 3),
    Duration(seconds: 5),
    Duration(seconds: 8),
  ];

  final SignInBrowser _browser;
  final WebRequest _request;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _wait;
  Future<void> Function(String credentials, String renewed)? _store;

  /// The credentials the tokens belong to; they stay the same while the app runs.
  String? _credentials;
  _Tokens? _tokens;

  /// The credentials that are still to be stored in their place.
  String? _unstored;

  @override
  set onRenewed(
    Future<void> Function(String credentials, String renewed) store,
  ) => _store = store;

  void _begin(String? credentials, _Tokens? tokens) {
    _credentials = credentials;
    _tokens = tokens;
    _unstored = null;
  }

  @override
  Future<String?> logIn([ProviderKey? key]) async {
    if (key == null) throw const KeyRefused();
    final state = randomHex();
    final end = await _browser(
      url: Uri.parse('$_site/oauth/mobile/authorize').replace(
        queryParameters: {
          'client_id': key.id,
          'redirect_uri': '$_scheme://$callbackDomain',
          'response_type': 'code',
          'approval_prompt': 'auto',
          'scope': 'activity:read,activity:write',
          'state': state,
        },
      ),
      scheme: _scheme,
    );
    if (end == null) return null;
    final answer = end.queryParameters;
    if (answer['state'] != state) {
      throw const ProviderUnavailable('sign-in page: unknown answer');
    }
    // The user refused on the page.
    if (answer['error'] == 'access_denied') return null;
    final code = answer['code'];
    if (code == null) {
      throw const ProviderUnavailable('sign-in page: signed in without a code');
    }
    final allowed = (answer['scope'] ?? '').split(',');
    if (!allowed.contains('activity:write') ||
        !allowed.any(const {'activity:read', 'activity:read_all'}.contains)) {
      throw const PermissionMissing();
    }
    final tokens = await _trade('trading the code', key, {
      'grant_type': 'authorization_code',
      'code': code,
    });
    final credentials = _write(key, tokens.refresh);
    _begin(credentials, tokens);
    return credentials;
  }

  static String _write(ProviderKey key, String refresh) =>
      jsonEncode({'id': key.id, 'secret': key.secret, 'refresh': refresh});

  static ({ProviderKey key, String refresh}) _read(String credentials) =>
      switch (jsonOf(credentials)) {
        {
          'id': final String id,
          'secret': final String secret,
          'refresh': final String refresh,
        } =>
          (key: (id: id, secret: secret), refresh: refresh),
        _ => throw const SignInExpired(),
      };

  /// Gets tokens for what [grant] says.
  Future<_Tokens> _trade(
    String step,
    ProviderKey key,
    Map<String, String> grant,
  ) async {
    final form = {'client_id': key.id, 'client_secret': key.secret, ...grant};
    final answer = await _request(
      'POST',
      Uri.parse('$_api/oauth/token'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: ascii.encode(Uri(queryParameters: form).query),
    );
    if (answer.status == 400 || answer.status == 401) {
      final wrong = _wrongIn(answer);
      if (wrong.contains('Application')) throw const KeyRefused();
      if (wrong.contains('RefreshToken') || answer.status == 401) {
        throw const SignInExpired();
      }
    }
    if (answer.status != 200) throw unexpectedAnswer(step, answer);
    return readAnswer(
      step,
      answer,
      (json) => (
        bearer: json['access_token'] as String,
        refresh: json['refresh_token'] as String,
        expires: DateTime.fromMillisecondsSinceEpoch(
          (json['expires_at'] as int) * 1000,
        ),
      ),
    );
  }

  /// What Strava says is wrong, such as `Application`.
  static Set<String> _wrongIn(WebAnswer answer) =>
      switch (jsonOf(answer.body)) {
        {'errors': final List<dynamic> errors} => {
          for (final error in errors)
            if (error case {'resource': final String resource}) resource,
        },
        _ => const {},
      };

  /// The token for the requests, renewed shortly before it runs out, or if it [isRefused].
  Future<String> _bearer(String credentials, {bool isRefused = false}) async {
    final (:key, refresh: first) = _read(credentials);
    if (_credentials != credentials) _begin(credentials, null);
    var tokens = _tokens;
    final soon = _now().add(const Duration(minutes: 5));
    if (tokens == null || isRefused || !soon.isBefore(tokens.expires)) {
      final before = tokens?.refresh ?? first;
      tokens = await _trade('renewing the session', key, {
        'grant_type': 'refresh_token',
        'refresh_token': before,
      });
      _tokens = tokens;
      if (tokens.refresh != before) _unstored = _write(key, tokens.refresh);
    }
    // The one before no longer counts. If this fails, the next request makes up for it.
    if (_unstored case final renewed?) {
      await _store?.call(credentials, renewed);
      _unstored = null;
    }
    return tokens.bearer;
  }

  /// A request with the token, which is renewed once if it no longer counts.
  Future<WebAnswer> _authorized(
    String credentials,
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    for (var isAgain = false; ; isAgain = true) {
      final bearer = await _bearer(credentials, isRefused: isAgain);
      final answer = await _request(
        method,
        url,
        headers: {'Authorization': 'Bearer $bearer', ...headers},
        body: body,
      );
      if (answer.status != 401) return answer;
      if (isAgain) throw const SignInExpired();
    }
  }

  @override
  Future<List<RemoteActivity>> activitiesSince(
    String credentials,
    DateTime from,
  ) async {
    const step = 'list of activities';
    final all = <RemoteActivity>[];
    // A page can have fewer than asked for; only an empty one is the last.
    for (var page = 1; ; page++) {
      final answer = await _authorized(
        credentials,
        'GET',
        Uri.parse('$_api/athlete/activities').replace(
          queryParameters: {
            // Strava lists what starts later than this second.
            'after': '${from.millisecondsSinceEpoch ~/ 1000 - 1}',
            'page': '$page',
            'per_page': '$pageSize',
          },
        ),
      );
      if (answer.status != 200) throw unexpectedAnswer(step, answer);
      final some = readAnswer(
        step,
        answer,
        (json) => [for (final item in json as List) _activity(item)],
      );
      if (some.isEmpty) return all;
      all.addAll(some);
    }
  }

  static RemoteActivity _activity(dynamic json) => RemoteActivity(
    id: '${json['id'] as int}',
    sport: stravaSport((json['sport_type'] ?? json['type'] ?? '') as String),
    start: DateTime.parse(json['start_date'] as String).toLocal(),
    duration: Duration(seconds: ((json['moving_time'] ?? 0) as num).round()),
    distanceMeters: switch (json['distance']) {
      final num meters when meters.round() > 0 => meters.round(),
      _ => null,
    },
  );

  /// Nothing is imported from Strava.
  @override
  Future<Uint8List> load(String credentials, String id) async =>
      throw const ProviderRefusal('no import', isFinal: false);

  @override
  Future<Uploaded> upload(String credentials, String name, String tcx) async {
    const step = 'upload';
    final form = formWithFile(
      // Strava calls a hike differently from the desktop app.
      (
        name: '$name.tcx',
        content: tcx.replaceFirst('Sport="Hike"', 'Sport="Hiking"'),
      ),
      fields: {'data_type': 'tcx', 'external_id': name},
    );
    var answer = await _authorized(
      credentials,
      'POST',
      Uri.parse('$_api/uploads'),
      headers: {'Content-Type': form.type},
      body: form.body,
    );
    // Too large, of another kind, or not readable.
    final isAboutFile = const [413, 415, 422].contains(answer.status);
    if (isAboutFile || answer.status == 400 || answer.status >= 500) {
      throw ProviderRefusal('HTTP ${answer.status}', isFinal: isAboutFile);
    }
    if (answer.status != 201 && answer.status != 200) {
      throw unexpectedAnswer(step, answer);
    }
    final id = readAnswer(step, answer, (json) => json['id'] as int);
    for (final pause in pauses) {
      if (_outcome(step, answer) case final outcome?) return outcome;
      await _wait(pause);
      answer = await _authorized(
        credentials,
        'GET',
        Uri.parse('$_api/uploads/$id'),
      );
      if (answer.status != 200) throw unexpectedAnswer(step, answer);
    }
    // Nobody knows yet what becomes of it. The next exchange finds it there, or uploads it again.
    return _outcome(step, answer) ??
        (throw const ProviderRefusal('still processed', isFinal: false));
  }

  static final _otherActivity = RegExp(r'activit(?:y|ies)[ /](\d+)');

  /// What became of an upload; null while Strava still reads it.
  static Uploaded? _outcome(String step, WebAnswer answer) {
    final (error, id) = readAnswer(
      step,
      answer,
      (json) => (json['error'] as String?, json['activity_id'] as int?),
    );
    if (id != null) return (id: '$id', isNew: true);
    if (error == null || error.isEmpty) return null;
    if (error.contains('duplicate')) {
      return (id: _otherActivity.firstMatch(error)?.group(1), isNew: false);
    }
    throw ProviderRefusal(error, isFinal: true);
  }

  /// Takes back what the user allowed there.
  @override
  Future<void> logOut(String credentials) async {
    try {
      await _authorized(
        credentials,
        'POST',
        Uri.parse('$_site/oauth/deauthorize'),
      );
    } finally {
      _begin(null, null);
    }
  }
}

/// The sport of the app for a type of Strava.
String stravaSport(String type) => switch (type) {
  'Run' || 'TrailRun' => 'running',
  'VirtualRun' => 'running_treadmill',
  'Ride' ||
  'MountainBikeRide' ||
  'GravelRide' ||
  'EBikeRide' ||
  'EMountainBikeRide' ||
  'Velomobile' ||
  'Handcycle' => 'biking',
  'VirtualRide' => 'biking_stationary',
  'Walk' => 'walking',
  'Hike' => 'hiking',
  _ => 'other',
};
