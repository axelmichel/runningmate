import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/goals/goals.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/period.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/mac/https_mac_link.dart';
import 'package:runningmate_companion/mac/mac_link.dart';
import 'package:runningmate_companion/profile/matching.dart';
import 'package:runningmate_companion/profile/zones.dart';

import 'fake_mac.dart';
import 'self_signed.dart';

/// The requests over real TLS, on this machine only.
void main() {
  late HttpServer server;
  late MacAddress address;
  final links = <HttpsMacLink>[];

  /// What was asked, and what is answered.
  late List<(String, String?, String)> asked;
  late (int, Object?) answer;

  final certificate = SelfSigned();
  final fingerprint = certificate.fingerprint;

  setUp(() async {
    asked = [];
    answer = (200, null);
    server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      SecurityContext()
        ..useCertificateChainBytes(certificate.certificatePem)
        ..usePrivateKeyBytes(certificate.keyPem),
    );
    server.listen((request) async {
      asked.add((
        '${request.method} ${request.uri}',
        request.headers.value('authorization'),
        await utf8.decodeStream(request),
      ));
      final (status, body) = answer;
      request.response.statusCode = status;
      if (body != null) {
        request.response.write(body is String ? body : jsonEncode(body));
      }
      await request.response.close();
    });
    address = (id: 'abc', hosts: const ['127.0.0.1'], port: server.port);
  });
  tearDown(() async {
    for (final link in links) {
      link.close();
    }
    links.clear();
    await server.close(force: true);
  });

  HttpsMacLink connect({List<int>? pinned, List<int>? token}) {
    final link = HttpsMacLink(address, fingerprint: pinned, token: token);
    links.add(link);
    return link;
  }

  HttpsMacLink paired() => connect(pinned: fingerprint, token: [1, 2, 3]);

  test('learns the certificate of an unknown Mac', () async {
    answer = (404, null);
    expect(await connect().fingerprint(), fingerprint);
  });

  test('sends nothing to a Mac with another certificate', () async {
    final link = connect(pinned: List.filled(32, 0), token: [1, 2, 3]);
    await expectLater(link.changes(0), throwsA(isA<MacUnreachable>()));
    expect(asked, isEmpty);
  });

  test('asks to be paired', () async {
    final link = connect();
    answer = (201, {'id': 'r1', 'expiresIn': 300});
    expect(
      await link.beginPairing('iPhone', [
        [1],
        [2],
      ]),
      'r1',
    );
    expect(asked.last.$1, 'POST /v1/pairing');
    expect(jsonDecode(asked.last.$3), {
      'device': 'iPhone',
      'messages': ['AQ==', 'Ag=='],
    });
    answer = (200, {'state': 'waiting'});
    expect(await link.proof('r1'), isNull);
    expect(asked.last.$1, 'GET /v1/pairing/r1');
    answer = (
      200,
      {'state': 'answered', 'message': 'AQ==', 'confirmation': 'Ag=='},
    );
    final proof = (await link.proof('r1'))!;
    expect((proof.message.single, proof.confirmation.single), (1, 2));
    answer = (403, null);
    expect(await link.confirm('r1', [3]), isFalse);
    expect(asked.last.$1, 'POST /v1/pairing/r1/confirmation');
    expect(jsonDecode(asked.last.$3), {'confirmation': 'Aw=='});
    answer = (204, null);
    expect(await link.confirm('r1', [3]), isTrue);
    // There is no secret yet.
    expect(asked.map((request) => request.$2), everyElement(isNull));
  });

  test('lists what changed', () async {
    final start = DateTime(2030, 5, 20, 8);
    final seconds = start.millisecondsSinceEpoch ~/ 1000;
    answer = (
      200,
      {
        'until': 99,
        'activities': [
          for (final distance in [5.25, 0])
            {
              'source': 'garmin',
              'id': '7',
              'start': seconds,
              'sport': 'Running',
              'distance': distance,
              'duration': 1800,
              'changed': 42,
            },
        ],
        'deleted': [
          {'source': 'file', 'id': 'a.tcx', 'start': seconds},
        ],
      },
    );
    final changes = await paired().changes(17);
    expect(asked.single.$1, 'GET /v1/activities?since=17');
    expect(asked.single.$2, 'Bearer AQID');
    expect(changes.until, 99);
    final activity = changes.activities.first;
    expect(
      (activity.origin.key, activity.start, activity.distanceMeters),
      ('garmin/7', start, 5250),
    );
    expect(
      (activity.sport, activity.duration, activity.changed),
      ('Running', const Duration(minutes: 30), 42),
    );
    // Not known there.
    expect(changes.activities.last.distanceMeters, isNull);
    final deleted = changes.deleted.single;
    expect((deleted.origin.key, deleted.start), ('file/a.tcx', start));
  });

  test('sends, fetches and deletes an activity', () async {
    final link = paired();
    const origin = Origin('file', 'my run/ä.tcx');
    const path = '/v1/activities/file/my%20run%2F%C3%A4.tcx';
    for (final status in MacAnswer.values) {
      answer = (
        200,
        {
          'status': status.name,
          if (status == MacAnswer.similar) ...{'source': 'garmin', 'id': '7'},
        },
      );
      final reply = await link.send(origin, changed: 42, tcx: '<é/>');
      expect(reply.answer, status);
      expect(reply.kept?.key, status == MacAnswer.similar ? 'garmin/7' : null);
    }
    expect(asked.last.$1, 'PUT $path?changed=42');
    expect(asked.last.$3, '<é/>');
    answer = (200, '<TCX/>');
    expect(await link.fetch(origin), '<TCX/>');
    expect(asked.last.$1, 'GET $path');
    answer = (204, null);
    await link.delete(origin, DateTime.fromMillisecondsSinceEpoch(5000));
    expect(asked.last.$1, 'DELETE $path?start=5');
  });

  test('asks for the details and changes them', () async {
    final link = paired();
    const nothing = {'value': null, 'changed': null};
    final details = {
      'birthday': {'value': '1980-06-02', 'changed': 42},
      'sex': {'value': null, 'changed': 43},
      'weight': {'value': 70, 'changed': null},
      'maximumHeartRate': nothing,
      'minimumHeartRate': {'value': 50, 'changed': 45},
      // Only for older apps on the iPhone.
      'restingHeartRate': {'value': 49, 'changed': 44},
      'zones': {
        'value': {
          'method': 'karvonen',
          'bounds': [1, 2, 3, 4, 5],
        },
        'changed': 44,
      },
    };
    answer = (200, details);
    expect(await link.details(), {
      Matched.birthday: (value: DateTime(1980, 6, 2), changed: 42),
      Matched.sex: (value: null, changed: 43),
      Matched.weight: (value: 70.0, changed: null),
      Matched.maximumHeartRate: saysNothing,
      Matched.minimumHeartRate: (value: 50, changed: 45),
      Matched.zones: (
        value: const ZoneChoice(ZoneMethod.karvonen, [1, 2, 3, 4, 5]),
        changed: 44,
      ),
    });
    expect(asked.single.$1, 'GET /v1/details');
    expect(asked.single.$2, 'Bearer AQID');

    // An older app on the Mac knows it only as the resting one.
    answer = (200, {...details}..remove('minimumHeartRate'));
    expect((await link.details())[Matched.minimumHeartRate], (
      value: 49,
      changed: 44,
    ));

    answer = (204, null);
    // So it is told under both names.
    await link.changeDetails({Matched.minimumHeartRate: (value: 52, seen: 45)});
    expect(jsonDecode(asked.last.$3), {
      'minimumHeartRate': {'value': 52, 'seen': 45},
      'restingHeartRate': {'value': 52, 'seen': 45},
    });

    await link.changeDetails({
      Matched.birthday: (value: DateTime(1981, 1, 3), seen: 42),
      Matched.weight: (value: null, seen: null),
      Matched.zones: (value: const ZoneChoice(ZoneMethod.custom, [9]), seen: 1),
    });
    expect(asked.last.$1, 'PUT /v1/details');
    expect(jsonDecode(asked.last.$3), {
      'birthday': {'value': '1981-01-03', 'seen': 42},
      'weight': {'value': null, 'seen': null},
      'zones': {
        'value': {
          'method': 'custom',
          'bounds': [9],
        },
        'seen': 1,
      },
    });

    // Not as agreed: that is not an empty Mac.
    for (final body in [
      <String, Object?>{},
      {...details, 'weight': nothing['value']},
      {
        ...details,
        'zones': {
          'value': {'method': 'new', 'bounds': null},
          'changed': 1,
        },
      },
    ]) {
      answer = (200, body);
      await expectLater(link.details(), throwsA(isA<MacRefusal>()));
    }
  });

  test('asks for the goals', () async {
    final link = paired();
    final start = DateTime(2030, 5, 20, 8);
    // As the test of the desktop app expects it (`goals_come_with_the_activities_they_count`).
    final goal = goalOnMac(
      name: 'Fast ten',
      metric: 'distance',
      target: 10.0,
      perActivity: true,
      maxDuration: 3000,
      period: 'days',
      days: 10,
      start: '2030-05-20',
      end: '2030-06-20',
    );
    final body = {
      'goals': [goal],
      'activities': [countedOnMac(start, kilometers: 5.25)],
    };
    answer = (200, body);
    final goals = await link.goals();
    expect(asked.single.$1, 'GET /v1/goals');
    expect(asked.single.$2, 'Bearer AQID');
    expect(goals.json, body);
    final read = Goal.tryParse(goals.goals.single)!;
    expect((read.name, read.sport), ('Fast ten', GoalSport.running));
    expect((read.metric, read.target), (GoalMetric.distance, 10));
    expect((read.perActivity, read.maxDuration), (true, 3000));
    expect((read.period, read.days, read.repeats), (GoalPeriod.days, 10, true));
    expect((read.start, read.end), (dayOf(start), DateTime(2030, 6, 20)));
    // Within an hour is too slow.
    expect(
      GoalProgress(
        read,
        GoalNumbers(activities: goals.activities),
        start,
      ).current.value,
      0,
    );

    // Not as agreed: that is not a Mac without goals.
    for (final body in [
      <String, Object?>{},
      {
        'goals': [goal],
        'activities': [
          {...countedOnMac(start), 'date': 'soon'},
        ],
      },
    ]) {
      answer = (200, body);
      await expectLater(link.goals(), throwsA(isA<MacRefusal>()));
    }
  });

  test('exchanges what is kept on both', () async {
    final link = paired();
    // As the tests of the desktop app expect it (`iphone/tests.rs`). It does not matter whether
    // the app knows the kind of goal.
    final value = goalOnMac(metric: 'steps', target: 10.5);
    final body = {
      'entries': [
        {'id': 'a1', 'changed': 100, 'value': value},
      ],
      'deleted': ['b2'],
    };
    answer = (200, body);
    final (:entries, :deleted) = await link.entries(EntryKind.goals);
    expect(asked.single.$1, 'GET /v1/entries/goals');
    expect(asked.single.$2, 'Bearer AQID');
    expect((entries.single.id, entries.single.changed), ('a1', 100));
    expect(entries.single.value, value);
    expect(deleted, ['b2']);

    answer = (204, null);
    asked.clear();
    await link.sendEntry(EntryKind.goals, entries.single);
    await link.deleteEntry(EntryKind.goals, 'b2');
    expect(
      [for (final request in asked) request.$1],
      ['PUT /v1/entries/goals/a1', 'DELETE /v1/entries/goals/b2'],
    );
    expect(jsonDecode(asked.first.$3), {'changed': 100, 'value': value});

    for (final body in [
      <String, Object?>{},
      {'entries': <Object>[]},
      {
        'entries': [
          {'id': 'a1', 'value': value},
        ],
        'deleted': <Object>[],
      },
    ]) {
      answer = (200, body);
      await expectLater(
        link.entries(EntryKind.goals),
        throwsA(isA<MacRefusal>()),
      );
    }
  });

  test('gets the segments', () async {
    final link = paired();
    // As the tests of the desktop app expect it (`iphone/tests.rs`).
    Map<String, Object?> segment() => {
      'id': 3,
      'title': 'Hill',
      'view': 'Cycling',
      'created': 100,
      'distance': 1050,
      'elevationGain': 41.5,
      'elevationLoss': 0,
      'avgGrade': 3.9,
      'maxGrade': 8,
      'minElevation': 13,
      'maxElevation': 54.5,
      'points': [
        [0, 0.001, 13, 0],
        [0, 0.01, 54.5, 1050],
      ],
      'efforts': [
        {
          'source': 'file',
          'id': 'a run',
          'date': 1905512640,
          'elapsed': 372.4,
          'avgHeartRate': 151,
          'startKm': 2,
          'endKm': 3.05,
          'rank': 1,
        },
        {
          'source': 'file',
          'id': null,
          'date': 1905512640,
          'elapsed': 380,
          'avgHeartRate': null,
          'startKm': 4,
          'endKm': 5.05,
          'rank': 2,
        },
      ],
    };
    answer = (
      200,
      {
        'segments': [segment()],
      },
    );
    final found = (await link.segments()).single;
    expect(asked.single.$1, 'GET /v1/segments');
    expect(asked.single.$2, 'Bearer AQID');
    expect((found.id, found.title, found.sport), (3, 'Hill', 'biking'));
    expect((found.meters, found.climbed), (1050, 41.5));
    expect((found.grade, found.steepest), (3.9, 8));
    expect((found.lowest, found.highest), (13, 54.5));
    expect(
      (found.points.last.longitude, found.points.last.altitude),
      (0.01, 54.5),
    );
    expect(found.metersAt, [0, 1050]);
    final [first, second] = found.efforts;
    expect((first.activity, second.activity), ('file/a run', null));
    expect(first.start, DateTime.fromMillisecondsSinceEpoch(1905512640 * 1000));
    expect((first.seconds, first.bpm, first.rank), (372.4, 151, 1));
    expect((first.startKm, first.endKm), (2, 3.05));
    expect((second.bpm, second.rank), (null, 2));

    for (final missing in ['title', 'points', 'distance', 'efforts']) {
      answer = (
        200,
        {
          'segments': [segment()..remove(missing)],
        },
      );
      await expectLater(link.segments(), throwsA(isA<MacRefusal>()));
    }
  });

  test('exchanges what the activities were done with', () async {
    final link = paired();
    // As the tests of the desktop app expect it (`iphone/tests.rs`).
    answer = (
      200,
      {
        'choices': [
          {'source': 'healthkit', 'id': 'A1', 'gear': 's1', 'changed': 100},
          {'source': 'file', 'id': 'a run', 'gear': null, 'changed': 0},
        ],
      },
    );
    final choices = await link.gearChoices();
    expect(asked.single.$1, 'GET /v1/gear');
    expect(asked.single.$2, 'Bearer AQID');
    expect(
      [
        for (final (:origin, :gear, :changed) in choices)
          (origin.key, gear, changed),
      ],
      [('A1', 's1', 100), ('file/a run', null, 0)],
    );

    answer = (204, null);
    asked.clear();
    for (final choice in choices) {
      await link.sendGearChoice(choice);
    }
    expect(
      [for (final request in asked) request.$1],
      ['PUT /v1/gear/healthkit/A1', 'PUT /v1/gear/file/a%20run'],
    );
    expect(
      [for (final request in asked) jsonDecode(request.$3)],
      [
        {'gear': 's1', 'changed': 100},
        {'gear': null, 'changed': 0},
      ],
    );

    for (final body in [
      <String, Object?>{},
      {
        'choices': [
          {'source': 'healthkit', 'id': 'A1', 'gear': 's1'},
        ],
      },
    ]) {
      answer = (200, body);
      await expectLater(link.gearChoices(), throwsA(isA<MacRefusal>()));
    }
  });

  test('exchanges titles, comments and effect scores', () async {
    final link = paired();
    answer = (
      200,
      {
        'captions': [
          {
            'source': 'healthkit',
            'id': 'A1',
            'title': {'value': 'Hill', 'changed': 100},
            'comment': {'value': null, 'changed': 101},
          },
          {
            'source': 'file',
            'id': 'a run',
            'title': null,
            'comment': {'value': 'Wet', 'changed': 0},
            'effectScore': {'value': 9, 'changed': 102},
          },
          {
            'source': 'file',
            'id': 'b',
            'effectScore': {'value': null, 'changed': 103},
          },
        ],
      },
    );
    final captions = await link.captions();
    expect(asked.single.$1, 'GET /v1/captions');
    expect(
      [for (final (:origin, :texts) in captions) (origin.key, texts)]
          .toString(),
      [
        (
          'A1',
          {
            CaptionPart.title: (changed: 100, text: 'Hill'),
            CaptionPart.comment: (changed: 101, text: null),
          },
        ),
        (
          'file/a run',
          {
            CaptionPart.comment: (changed: 0, text: 'Wet'),
            CaptionPart.effectScore: (changed: 102, text: '9'),
          },
        ),
        ('file/b', {CaptionPart.effectScore: (changed: 103, text: null)}),
      ].toString(),
    );

    answer = (204, null);
    asked.clear();
    for (final caption in captions) {
      await link.sendCaption(caption);
    }
    expect(
      [for (final request in asked) (request.$1, jsonDecode(request.$3))]
          .toString(),
      [
        (
          'PUT /v1/captions/healthkit/A1',
          {
            'title': {'value': 'Hill', 'changed': 100},
            'comment': {'value': null, 'changed': 101},
          },
        ),
        (
          'PUT /v1/captions/file/a%20run',
          {
            'comment': {'value': 'Wet', 'changed': 0},
            'effectScore': {'value': 9, 'changed': 102},
          },
        ),
        (
          'PUT /v1/captions/file/b',
          {
            'effectScore': {'value': null, 'changed': 103},
          },
        ),
      ].toString(),
    );
    // A number, which the texts above don't tell from a text.
    final sent = jsonDecode(asked[1].$3) as Map<String, dynamic>;
    expect(sent['effectScore'], {'value': 9, 'changed': 102});
  });

  test('sends daily values, and deletes them', () async {
    final link = paired();
    answer = (204, null);
    final day = DateTime(2030, 5, 20);
    final nine = day.add(const Duration(hours: 9));
    final night = DateTime(2030, 5, 19, 23);
    int seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;
    await link.sendDailyValues(nine, [
      (
        values: DailyValues(
          day: day,
          steps: 1200,
          sleep: const Duration(hours: 7, milliseconds: 500),
          restingHeartRate: 48,
          hrvMs: 61.5,
          weightKg: 70.4,
          vo2max: 51.3,
        ),
        hours: {nine: 1200},
        training: {nine: 700},
        asleep: [(from: night, to: day.add(const Duration(hours: 6)))],
      ),
      (
        values: DailyValues(day: DateTime(2030, 5, 19)),
        hours: const {},
        training: null,
        asleep: const [],
      ),
    ]);
    await link.deleteDailyValues();
    expect(
      [for (final (request, token, _) in asked) (request, token)],
      [
        ('PUT /v1/daily-values', 'Bearer AQID'),
        ('DELETE /v1/daily-values', 'Bearer AQID'),
      ],
    );
    expect(jsonDecode(asked.first.$3), {
      'readAt': seconds(nine),
      'days': [
        {
          'day': '2030-05-20',
          'steps': 1200,
          'hours': [
            [seconds(nine), 1200],
          ],
          'training': [
            [seconds(nine), 700],
          ],
          'sleep': {
            'milliseconds': 25200500,
            'periods': [
              [seconds(night), seconds(day.add(const Duration(hours: 6)))],
            ],
          },
          'restingHeartRate': 48,
          'hrv': 61.5,
          'weight': 70.4,
          'vo2max': 51.3,
        },
        {
          'day': '2030-05-19',
          'steps': null,
          'hours': <Object>[],
          'training': null,
          'sleep': null,
          'restingHeartRate': null,
          'hrv': null,
          'weight': null,
          'vo2max': null,
        },
      ],
    });
  });

  test('tells how far an exchange is, and how it ended', () async {
    answer = (204, null);
    final link = paired();
    final at = DateTime(2030, 5, 20, 9);
    final seconds = at.millisecondsSinceEpoch ~/ 1000;
    await link.tellProgress('a', at, (
      phase: SyncPhase.dailyValues,
      done: 62,
      total: 366,
    ));
    await link.tellResult('a', (
      finishedAt: at,
      outcome: SyncEnd.incomplete,
      counts: (sent: 12, received: 3, deleted: 1, failed: 2),
      dailyValues: DailyValuesState.tooOld,
      days: 0,
    ));
    expect([
      for (final (request, token, _) in asked) (request, token),
    ], List.filled(2, ('PUT /v1/sync', 'Bearer AQID')));
    expect(jsonDecode(asked.first.$3), {
      'id': 'a',
      'phase': 'dailyValues',
      'done': 62,
      'total': 366,
      'startedAt': seconds,
    });
    expect(jsonDecode(asked.last.$3), {
      'id': 'a',
      'finishedAt': seconds,
      'outcome': 'incomplete',
      'counts': {'sent': 12, 'received': 3, 'deleted': 1, 'failed': 2},
      'dailyValues': 'tooOld',
      'days': 0,
    });
  });

  test('tells the errors of the Mac apart', () async {
    final link = paired();
    for (final status in [401, 409, 410, 422, 503]) {
      answer = (status, null);
      await expectLater(
        link.changes(0),
        throwsA(
          isA<MacRefusal>().having((error) => error.status, 'status', status),
        ),
      );
    }
    // Not as agreed.
    for (final body in ['nothing', '[]', '{}', '{"until": "x"}']) {
      answer = (200, body);
      await expectLater(
        link.changes(0),
        throwsA(isA<MacRefusal>().having((e) => e.isTemporary, '', isTrue)),
        reason: body,
      );
    }
    answer = (200, {'status': 'something new'});
    await expectLater(
      link.send(const Origin('a', 'b'), changed: 1, tcx: ''),
      throwsA(isA<MacRefusal>()),
    );
  });

  test('a Mac that is gone is not reached', () async {
    await server.close(force: true);
    await expectLater(paired().changes(0), throwsA(isA<MacUnreachable>()));
  });

  test('asks whether a sync is wanted', () async {
    final link = paired();
    for (final wanted in [true, false]) {
      answer = (200, {'wanted': wanted});
      expect(await link.wantsSync(), wanted);
    }
    expect(asked.last.$1, 'GET /v1/sync');
    expect(asked.last.$2, 'Bearer AQID');
    answer = (405, null);
    await expectLater(link.wantsSync(), throwsA(isA<MacRefusal>()));
  });

  test('tries every address', () async {
    // Nothing listens on the first one.
    address = (
      id: 'abc',
      hosts: const ['127.0.0.2', '127.0.0.1'],
      port: server.port,
    );
    answer = (200, {'until': 1, 'activities': [], 'deleted': []});
    expect((await paired().changes(0)).until, 1);
  });

  test('stays with the address that answered', () async {
    address = (
      id: 'abc',
      hosts: const ['127.0.0.2', '127.0.0.1'],
      port: server.port,
    );
    answer = (200, {'until': 1, 'activities': [], 'deleted': []});
    final link = paired();
    await link.changes(0);
    var tries = 0;
    final other = await ServerSocket.bind('127.0.0.2', server.port);
    addTearDown(other.close);
    other.listen((socket) {
      tries++;
      socket.destroy();
    });
    await link.changes(0);
    expect(tries, 0);
    // Other systems have only the one address.
  }, skip: !Platform.isLinux);

  test('stops when it is closed', () async {
    final link = paired();
    await link.fetch(const Origin('a', 'b'));
    link.close();
    await expectLater(link.changes(0), throwsA(isA<MacUnreachable>()));
  });
}
