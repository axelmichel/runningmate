import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../goals/goals.dart';
import '../health/health_store.dart';
import '../health/model.dart';
import '../profile/matching.dart';
import '../segments/segment.dart';
import 'entry_store.dart';
import 'mac_link.dart';
import 'pairing_keys.dart';

/// [MacLink] over HTTPS. The certificate of the Mac is its own, so no authority vouches for it: the
/// pairing does, and from then on only this one is accepted.
class HttpsMacLink implements MacLink {
  HttpsMacLink(this._address, {this._fingerprint, this._token}) {
    _client = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = _connecting
      ..findProxy = ((_) => 'DIRECT')
      ..badCertificateCallback = (certificate, _, _) => _isTheMac(certificate);
  }

  static const _connecting = Duration(seconds: 5);

  /// A long activity takes the Mac a while.
  static const _answering = Duration(minutes: 1);

  final MacAddress _address;
  final List<int>? _token;
  List<int>? _fingerprint;
  late final HttpClient _client;
  bool _isClosed = false;

  /// The addresses to try; only the one that answered once it did.
  late List<String> _hosts = _address.hosts;

  bool _isTheMac(X509Certificate certificate) {
    final seen = sha256.convert(certificate.der).bytes;
    return sameBytes(_fingerprint ??= seen, seen);
  }

  Future<(int, String)> _request(
    String method,
    List<String> path, {
    Map<String, String>? query,
    Object? json,
    String? text,
  }) async {
    // The client would throw an error that is none of the network.
    if (_isClosed) throw const MacUnreachable('closed');
    try {
      return await () async {
        final request = await _open(method, path, query);
        if (_token case final token?) {
          request.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer ${base64.encode(token)}',
          );
        }
        if (json != null) request.headers.contentType = ContentType.json;
        if (text != null || json != null) {
          final body = utf8.encode(text ?? jsonEncode(json));
          request
            ..contentLength = body.length
            ..add(body);
        }
        final response = await request.close();
        return (response.statusCode, await utf8.decodeStream(response));
      }().timeout(_answering);
      // No connection, another certificate, a broken connection or no answer in time.
    } on IOException catch (error) {
      throw MacUnreachable(error);
    } on TimeoutException catch (error) {
      throw MacUnreachable(error);
    }
  }

  /// Tries all addresses at once and puts the one that answers first to the front. A Mac announces
  /// those of a VPN or of virtual machines, too, and each of them alone would take until [_connecting]
  /// to fail.
  Future<void> _pickHost() async {
    if (_hosts.length < 2) return;
    final answered = Completer<String?>();
    var left = _hosts.length;
    Future<void> knock(String host) async {
      try {
        final socket = await Socket.connect(
          host,
          _address.port,
          timeout: _connecting,
        );
        socket.destroy();
        if (!answered.isCompleted) answered.complete(host);
      } on IOException {
        // Another one can be within reach.
      }
      if (--left == 0 && !answered.isCompleted) answered.complete(null);
    }

    for (final host in _hosts) {
      unawaited(knock(host));
    }
    final first = await answered.future;
    if (first == null) throw const SocketException('no address answers');
    _hosts = [
      first,
      for (final host in _hosts)
        if (host != first) host,
    ];
  }

  Future<HttpClientRequest> _open(
    String method,
    List<String> path,
    Map<String, String>? query,
  ) async {
    await _pickHost();
    // The client would throw an error that is none of the network.
    if (_isClosed) throw const MacUnreachable('closed');
    for (final host in _hosts) {
      try {
        final request = await _client.openUrl(
          method,
          Uri(
            scheme: 'https',
            host: host,
            port: _address.port,
            pathSegments: ['v1', ...path],
            queryParameters: query,
          ),
        );
        _hosts = [host];
        return request;
      } on IOException {
        if (host == _hosts.last) rethrow;
      }
    }
    throw const MacUnreachable('no address');
  }

  /// The body of a successful answer.
  Future<String> _successful(Future<(int, String)> request) async {
    final (status, body) = await request;
    if (status >= 200 && status < 300) return body;
    throw MacRefusal(status);
  }

  /// Reads an answer; one that is not as agreed counts as an error of the Mac.
  static T _parsed<T>(String body, T Function(Map<String, dynamic> json) read) {
    try {
      return read(jsonDecode(body) as Map<String, dynamic>);
    } on FormatException {
      throw const MacRefusal(HttpStatus.badGateway);
      // ignore: avoid_catching_errors, a missing or different field
    } on TypeError {
      throw const MacRefusal(HttpStatus.badGateway);
    }
  }

  @override
  Future<List<int>> fingerprint() async {
    if (_fingerprint case final known?) return known;
    // Any request shows the certificate.
    await _request('GET', ['pairing', 'none']);
    return _fingerprint ?? (throw const MacUnreachable('no certificate'));
  }

  @override
  Future<String> beginPairing(String device, List<List<int>> messages) async =>
      _parsed(
        await _successful(
          _request(
            'POST',
            ['pairing'],
            json: {
              'device': device,
              'messages': [
                for (final message in messages) base64.encode(message),
              ],
            },
          ),
        ),
        (json) => json['id'] as String,
      );

  @override
  Future<MacProof?> proof(String request) async => _parsed(
    await _successful(_request('GET', ['pairing', request])),
    (json) => json['state'] == 'answered'
        ? (
            message: base64.decode(json['message'] as String),
            confirmation: base64.decode(json['confirmation'] as String),
          )
        : null,
  );

  @override
  Future<bool> confirm(String request, List<int> confirmation) async {
    final (status, _) = await _request(
      'POST',
      ['pairing', request, 'confirmation'],
      json: {'confirmation': base64.encode(confirmation)},
    );
    return switch (status) {
      HttpStatus.noContent => true,
      HttpStatus.forbidden => false,
      _ => throw MacRefusal(status),
    };
  }

  static DateTime _time(Object? seconds) =>
      DateTime.fromMillisecondsSinceEpoch((seconds! as int) * 1000);

  static Origin _origin(Map<String, dynamic> json) =>
      Origin(json['source'] as String, json['id'] as String);

  @override
  Future<MacChanges> changes(int since) async => _parsed(
    await _successful(
      _request('GET', ['activities'], query: {'since': '$since'}),
    ),
    (json) => (
      until: json['until'] as int,
      activities: [
        for (final item
            in (json['activities'] as List).cast<Map<String, dynamic>>())
          (
            origin: _origin(item),
            start: _time(item['start']),
            sport: item['sport'] as String,
            distanceMeters: switch ((item['distance'] as num) * 1000) {
              final meters when meters > 0 => meters.round(),
              _ => null,
            },
            duration: Duration(seconds: item['duration'] as int),
            changed: item['changed'] as int,
          ),
      ],
      deleted: [
        for (final item
            in (json['deleted'] as List).cast<Map<String, dynamic>>())
          (origin: _origin(item), start: _time(item['start'])),
      ],
    ),
  );

  static List<String> _path(Origin origin) => [
    'activities',
    origin.source,
    origin.id,
  ];

  @override
  Future<String> fetch(Origin origin) =>
      _successful(_request('GET', _path(origin)));

  @override
  Future<MacReply> send(
    Origin origin, {
    required int changed,
    required String tcx,
  }) async => _parsed(
    await _successful(
      _request('PUT', _path(origin), query: {'changed': '$changed'}, text: tcx),
    ),
    (json) => (
      answer:
          MacAnswer.values.asNameMap()[json['status']] ??
          (throw const FormatException('unknown status')),
      kept: json['status'] == MacAnswer.similar.name ? _origin(json) : null,
    ),
  );

  @override
  Future<void> delete(Origin origin, DateTime start) => _successful(
    _request(
      'DELETE',
      _path(origin),
      query: {'start': '${start.millisecondsSinceEpoch ~/ 1000}'},
    ),
  );

  /// What an app on the Mac from before ADR-0019 calls them. A newer one takes the new name.
  static const _oldNames = {Matched.minimumHeartRate: 'restingHeartRate'};

  @override
  Future<Map<Matched, Said>> details() async => _parsed(
    await _successful(_request('GET', ['details'])),
    (json) => {
      for (final matched in Matched.values)
        matched: switch ((json[matched.name] ?? json[_oldNames[matched]])
            as Map<String, dynamic>) {
          final said => (
            value: matched.fromJson(said['value']),
            changed: said['changed'] as int?,
          ),
        },
    },
  );

  @override
  Future<void> changeDetails(Map<Matched, DetailChange> changes) => _successful(
    _request(
      'PUT',
      ['details'],
      json: {
        for (final MapEntry(key: matched, value: (:value, :seen))
            in changes.entries)
          for (final name in [matched.name, ?_oldNames[matched]])
            name: {'value': matched.toJson(value), 'seen': seen},
      },
    ),
  );

  @override
  Future<MacGoals> goals() async =>
      _parsed(await _successful(_request('GET', ['goals'])), MacGoals.fromJson);

  @override
  Future<MacEntries> entries(EntryKind kind) async => _parsed(
    await _successful(_request('GET', ['entries', kind.name])),
    (json) => (
      entries: [
        for (final item
            in (json['entries'] as List).cast<Map<String, dynamic>>())
          (
            id: item['id'] as String,
            changed: item['changed'] as int,
            value: item['value'] as Map<String, dynamic>,
          ),
      ],
      deleted: [for (final id in json['deleted'] as List) id as String],
    ),
  );

  @override
  Future<void> sendEntry(EntryKind kind, Entry entry) => _successful(
    _request(
      'PUT',
      ['entries', kind.name, entry.id],
      json: {'changed': entry.changed, 'value': entry.value},
    ),
  );

  @override
  Future<void> deleteEntry(EntryKind kind, String id) =>
      _successful(_request('DELETE', ['entries', kind.name, id]));

  @override
  Future<List<MacGearChoice>> gearChoices() async => _parsed(
    await _successful(_request('GET', ['gear'])),
    (json) => [
      for (final item in (json['choices'] as List).cast<Map<String, dynamic>>())
        (
          origin: _origin(item),
          gear: item['gear'] as String?,
          changed: item['changed'] as int,
        ),
    ],
  );

  @override
  Future<void> sendGearChoice(MacGearChoice choice) => _successful(
    _request(
      'PUT',
      ['gear', choice.origin.source, choice.origin.id],
      json: {'gear': choice.gear, 'changed': choice.changed},
    ),
  );

  @override
  Future<List<MacCaption>> captions() async => _parsed(
    await _successful(_request('GET', ['captions'])),
    (json) => [
      for (final item
          in (json['captions'] as List).cast<Map<String, dynamic>>())
        (
          origin: _origin(item),
          texts: {
            for (final part in CaptionPart.values)
              if (item[part.name] case final Map<String, dynamic> said)
                part: (
                  text: part == CaptionPart.effectScore
                      ? (said['value'] as int?)?.toString()
                      : said['value'] as String?,
                  changed: said['changed'] as int,
                ),
          },
        ),
    ],
  );

  @override
  Future<void> sendCaption(MacCaption caption) => _successful(
    _request(
      'PUT',
      ['captions', caption.origin.source, caption.origin.id],
      json: {
        for (final MapEntry(key: part, value: (:text, :changed))
            in caption.texts.entries)
          part.name: {
            'value': part == CaptionPart.effectScore && text != null
                ? int.parse(text)
                : text,
            'changed': changed,
          },
      },
    ),
  );

  @override
  Future<List<Segment>> segments() async => _parsed(
    await _successful(_request('GET', ['segments'])),
    (json) => [
      for (final item
          in (json['segments'] as List).cast<Map<String, dynamic>>())
        Segment(item['id'] as int, {...item}..remove('efforts'), [
          for (final effort
              in (item['efforts'] as List).cast<Map<String, dynamic>>())
            Effort(
              // Without a file on the Mac it has none.
              activity: effort['id'] == null ? null : _origin(effort).key,
              start: _time(effort['date']),
              seconds: (effort['elapsed'] as num).toDouble(),
              bpm: (effort['avgHeartRate'] as num?)?.toDouble(),
              startKm: (effort['startKm'] as num).toDouble(),
              endKm: (effort['endKm'] as num).toDouble(),
              rank: effort['rank'] as int,
            ),
        ]),
    ],
  );

  @override
  Future<void> sendDailyValues(DateTime readAt, List<WholeDay> days) =>
      _successful(
        _request(
          'PUT',
          ['daily-values'],
          json: {
            'readAt': HealthStore.seconds(readAt),
            'days': [
              for (final (:values, :hours, :training, :asleep) in days)
                {
                  'day': HealthStore.dayKey(values.day),
                  'steps': values.steps,
                  'hours': _perHour(hours),
                  'training': training == null ? null : _perHour(training),
                  'sleep': switch (values.sleep) {
                    final sleep? => {
                      'milliseconds': sleep.inMilliseconds,
                      'periods': [
                        for (final (:from, :to) in asleep)
                          [HealthStore.seconds(from), HealthStore.seconds(to)],
                      ],
                    },
                    null => null,
                  },
                  'restingHeartRate': values.restingHeartRate,
                  'hrv': values.hrvMs,
                  'weight': values.weightKg,
                  'vo2max': values.vo2max,
                },
            ],
          },
        ),
      );

  static List<List<int>> _perHour(Map<DateTime, int> steps) => [
    for (final MapEntry(key: start, value: steps) in steps.entries)
      [HealthStore.seconds(start), steps],
  ];

  @override
  Future<void> deleteDailyValues() =>
      _successful(_request('DELETE', ['daily-values']));

  @override
  Future<bool> wantsSync() async => _parsed(
    await _successful(_request('GET', ['sync'])),
    (json) => json['wanted'] as bool,
  );

  @override
  Future<void> tellProgress(
    String id,
    DateTime startedAt,
    SyncProgress progress,
  ) => _successful(
    _request(
      'PUT',
      ['sync'],
      json: {
        'id': id,
        'phase': progress.phase.name,
        'done': progress.done,
        'total': progress.total,
        'startedAt': HealthStore.seconds(startedAt),
      },
    ),
  );

  @override
  Future<void> tellResult(String id, SyncResult result) {
    final (:sent, :received, :deleted, :failed) = result.counts;
    return _successful(
      _request(
        'PUT',
        ['sync'],
        json: {
          'id': id,
          'finishedAt': HealthStore.seconds(result.finishedAt),
          'outcome': result.outcome.name,
          'counts': {
            'sent': sent,
            'received': received,
            'deleted': deleted,
            'failed': failed,
          },
          'dailyValues': result.dailyValues.name,
          'days': result.days,
        },
      ),
    );
  }

  @override
  void close() {
    _isClosed = true;
    _client.close(force: true);
  }
}
