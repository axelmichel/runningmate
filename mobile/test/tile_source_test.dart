import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/map/tile_source.dart';

/// The requests over HTTP, on this machine only.
void main() {
  late HttpServer server;
  late String address;
  late HttpTileSource source;

  /// The paths that were asked for, and what is answered for each.
  late List<String> asked;
  late Map<String, (int, List<int>)> answers;

  /// Called with every request; it is answered afterwards.
  late FutureOr<void> Function(HttpRequest request) onRequest;

  const tile = (zoom: 14, x: 8802, y: 5373);
  const path = '/week1/14/8802/5373.pbf';

  void tilesAt(String week) => answers['/planet'] = (
    200,
    gzip.encode(
      utf8.encode(
        jsonEncode({
          'tiles': ['$address/$week/{z}/{x}/{y}.pbf'],
        }),
      ),
    ),
  );

  setUp(() async {
    asked = [];
    onRequest = (_) {};
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    address = 'http://127.0.0.1:${server.port}';
    answers = {
      path: (200, [1, 2, 3]),
    };
    tilesAt('week1');
    server.listen((request) async {
      asked.add(request.uri.path);
      await onRequest(request);
      final (status, body) = answers[request.uri.path] ?? (404, const <int>[]);
      request.response
        ..statusCode = status
        ..add(body);
      await request.response.close();
    });
    source = HttpTileSource('$address/planet');
  });
  tearDown(() => server.close(force: true));

  bool yes() => true;
  final isUnavailable = throwsA(isA<TileUnavailable>());

  test('the map comes from OpenFreeMap, encrypted', () {
    expect(mapTilesAddress, startsWith('https://tiles.openfreemap.org/'));
  });

  test('asks once where the tiles are', () async {
    final loaded = await Future.wait([
      source.load(tile, mayLoad: yes),
      source.load(tile, mayLoad: yes),
    ]);
    expect(loaded, [
      [1, 2, 3],
      [1, 2, 3],
    ]);
    expect(asked, ['/planet', path, path]);
  });

  test('gives a packed tile as it came, and an empty one', () async {
    final packed = gzip.encode([1, 2, 3]);
    answers[path] = (200, packed);
    expect(await source.load(tile, mayLoad: yes), packed);
    for (final status in [200, 204]) {
      answers[path] = (status, const []);
      expect(await source.load(tile, mayLoad: yes), isEmpty);
    }
  });

  test('finds the tiles again after they have moved', () async {
    await source.load(tile, mayLoad: yes);
    answers.remove(path);
    tilesAt('week2');
    answers['/week2/14/8802/5373.pbf'] = (200, [4]);
    await expectLater(source.load(tile, mayLoad: yes), isUnavailable);
    expect(await source.load(tile, mayLoad: yes), [4]);
  });

  test('asks nobody once it is switched off', () async {
    await expectLater(source.load(tile, mayLoad: () => false), isUnavailable);
    expect(asked, isEmpty);
    // While it asks where the tiles are.
    var isOn = true;
    onRequest = (_) => isOn = false;
    await expectLater(source.load(tile, mayLoad: () => isOn), isUnavailable);
    expect(asked, ['/planet']);
  });

  test('does not send what still waits when it is switched off', () async {
    var isOn = true;
    final answered = Completer<void>();
    final areBusy = Completer<void>();
    onRequest = (request) {
      if (request.uri.path == '/planet') return null;
      if (asked.length == 7) areBusy.complete();
      return answered.future;
    };
    final results = [
      for (var i = 0; i < 20; i++)
        source
            .load(tile, mayLoad: () => isOn)
            .then<Object>((_) => 'loaded', onError: (Object error) => error),
    ];
    await areBusy.future;
    isOn = false;
    answered.complete();
    final ended = await Future.wait(results);
    expect(ended.where((end) => end == 'loaded'), hasLength(6));
    expect(ended.whereType<TileUnavailable>(), hasLength(14));
    expect(asked, ['/planet', for (var i = 0; i < 6; i++) path]);
    // Nothing is left behind that would be in the way of the next ones.
    isOn = true;
    expect(await source.load(tile, mayLoad: () => isOn), [1, 2, 3]);
  });

  test('nor the question where the tiles are now', () async {
    var isOn = true;
    final answered = Completer<void>();
    final areBusy = Completer<void>();
    answers['/week2/14/8802/5373.pbf'] = (200, [4]);
    onRequest = (request) {
      // The first tile is gone, so that they have to be found again.
      if (request.uri.path == '/planet' || asked.length == 2) return null;
      if (asked.length == 8) areBusy.complete();
      return answered.future;
    };
    Future<Object> load() => source
        .load(tile, mayLoad: () => isOn)
        .then<Object>((_) => 'loaded', onError: (Object error) => error);
    final found = answers.remove(path)!;
    final results = [for (var i = 0; i < 7; i++) load()];
    await results.first;
    answers[path] = found;
    await areBusy.future;
    final last = load();
    isOn = false;
    answered.complete();
    expect(await last, isA<TileUnavailable>());
    await Future.wait(results);
    expect(asked.where((path) => path == '/planet'), hasLength(1));
  });

  test('still loads after many refusals with a page', () async {
    final found = answers[path]!;
    for (final status in [404, 429, 503]) {
      answers[path] = (status, utf8.encode('<html>Not now</html>'));
      for (var i = 0; i < 7; i++) {
        await expectLater(source.load(tile, mayLoad: yes), isUnavailable);
      }
    }
    answers[path] = found;
    expect(await source.load(tile, mayLoad: yes), [1, 2, 3]);
  });

  test('still loads after many answers that never came or ended', () async {
    source = HttpTileSource(
      '$address/planet',
      const Duration(milliseconds: 300),
    );
    final never = Completer<void>().future;
    for (final begins in [false, true]) {
      onRequest = (request) async {
        if (request.uri.path == '/planet') return;
        if (begins) {
          request.response
            ..contentLength = 3
            ..add([1]);
          await request.response.flush();
        }
        await never;
      };
      await Future.wait([
        for (var i = 0; i < 7; i++)
          expectLater(source.load(tile, mayLoad: yes), isUnavailable),
      ]);
      onRequest = (_) {};
      expect(await source.load(tile, mayLoad: yes), [1, 2, 3]);
    }
  });

  test('whatever goes wrong, there is just no tile', () async {
    for (final (status, body) in [
      (500, ''),
      (200, 'no json'),
      (200, '{}'),
      (200, '{"tiles": []}'),
      (200, '{"tiles": ["ftp://example.com/{z}/{x}/{y}"]}'),
    ]) {
      answers['/planet'] = (status, utf8.encode(body));
      await expectLater(
        source.load(tile, mayLoad: yes),
        isUnavailable,
        reason: body,
      );
    }
    await server.close(force: true);
    await expectLater(source.load(tile, mayLoad: yes), isUnavailable);
  });
}
