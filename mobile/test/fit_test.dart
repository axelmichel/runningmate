import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/providers/fit.dart';
import 'package:runningmate_companion/providers/provider_service.dart';

import 'fit_files.dart';

/// Reading FIT, with the same cases as `importer/fit.rs` of the desktop app.
void main() {
  final start = DateTime.utc(2030, 5, 20, 6).toLocal();
  Matcher refuses(String reason) => throwsA(
    isA<ProviderRefusal>()
        .having((e) => e.reason, 'reason', reason)
        .having((e) => e.isFinal, 'final', false),
  );
  const damaged = 'damaged or incomplete FIT file';

  test('reads the same as from the TCX file of the run', () {
    // The files the tests of the desktop app use.
    const fixtures = '../app/src-tauri/tests/fixtures/synthetic_run';
    final fit = readRecording(File('$fixtures.fit').readAsBytesSync())!;
    final tcx = readRecording(File('$fixtures.tcx').readAsBytesSync())!;
    expect((fit.start, fit.end), (tcx.start, tcx.end));
    expect(fit.route, hasLength(tcx.route.length));
    for (final (index, point) in fit.route.indexed) {
      final other = tcx.route[index];
      expect(point.time, other.time);
      expect(point.latitude, closeTo(other.latitude, 1e-6));
      expect(point.longitude, closeTo(other.longitude, 1e-6));
      expect(point.altitude, closeTo(other.altitude!, 0.11));
    }
    expect(
      [for (final beat in fit.heartRate) (beat.time, beat.bpm)],
      [for (final beat in tcx.heartRate) (beat.time, beat.bpm)],
    );
  });

  test('reads all values of a record, and none that is not set', () {
    final track = readFit(
      fitFile([
        ...fitKind(4),
        define(1, 20, [time, lat, long, altitude, bpm]),
        record(1, [
          u32(fitStart),
          s32(1 << 29),
          s32(-(1 << 28)),
          u16(2860),
          [120],
        ]),
        record(1, [
          u32(fitStart + 1),
          s32(0x7fffffff),
          s32(0x7fffffff),
          u16(0xffff),
          [0xff],
        ]),
        record(1, [
          u32(fitStart + 2),
          s32(0),
          s32(1 << 30),
          u16(0xffff),
          [121],
        ]),
      ]),
    );
    expect((track.start, track.end), (start, start.add(_seconds(2))));
    expect(
      [for (final p in track.route) (p.latitude, p.longitude, p.altitude)],
      [(45.0, -22.5, 72.0), (0.0, 90.0, null)],
    );
    expect(track.heartRate.map((beat) => beat.bpm), [120, 121]);
  });

  test('skips developer fields and reads big endian', () {
    final big = ByteData(8)
      ..setUint32(0, fitStart)
      ..setUint32(4, 2860);
    final track = readFit(
      fitFile([
        [0x40 | 0x20 | 1, 0, 1, 0, 20, 2, ...time.bytes, 78, 4, 0x86],
        [2, 0, 3, 0, 1, 1, 0],
        [1, ...big.buffer.asUint8List(), 9, 9, 9, 9],
      ]),
    );
    expect(track.start, start);
  });

  test('reads compressed times', () {
    List<int> short(int offset, int value) => [
      0x80 | 1 << 5 | (fitStart + offset) & 0x1f,
      value,
    ];
    final track = readFit(
      fitFile([
        define(0, 20, [time, bpm]),
        define(1, 20, [bpm]),
        record(0, [
          u32(fitStart),
          [100],
        ]),
        short(5, 101),
        // The five bits begin again.
        short(30, 102),
        short(40, 103),
      ]),
    );
    expect(
      [for (final beat in track.heartRate) beat.time.difference(start)],
      [
        for (final seconds in [0, 5, 30, 40]) _seconds(seconds),
      ],
    );
  });

  test('puts records of the same second together', () {
    final track = readFit(
      fitFile([
        define(0, 20, [time, bpm]),
        define(1, 20, [time, lat, long]),
        record(0, [
          u32(fitStart),
          [100],
        ]),
        record(1, [u32(fitStart), s32(1 << 29), s32(0)]),
      ]),
    );
    expect(track.route.single.latitude, 45);
    expect(track.heartRate.single.bpm, 100);
  });

  test('leaves out records without a date', () {
    List<List<int>> records(List<int> times) => [
      define(0, 20, [time]),
      for (final seconds in times) record(0, [u32(seconds)]),
    ];
    expect(readFit(fitFile(records([0xffffffff, 300, fitStart]))).start, start);
    // As one that was entered by hand.
    expect(readRecording(fitFile(records([300]))), isNull);
  });

  test('closes a clock jump, as in a TCX file', () {
    final track = readFit(indoorFit([(0, 100), (86400, 101)]));
    expect(track.end.difference(track.start), _seconds(1));
  });

  test('reads files one after the other', () {
    final track = readFit(
      Uint8List.fromList([
        ...indoorFit([(0, 100)]),
        ...indoorFit([(9, 101)]),
      ]),
    );
    expect(track.heartRate, hasLength(2));
  });

  test('refuses what is no recording', () {
    expect(
      () => readRecording(fitFile(fitKind(6))),
      refuses('FIT file without a recorded activity'),
    );
    for (final other in ['', '<html></html>', '<gpx/>']) {
      expect(
        () => readRecording(utf8.encode(other)),
        refuses('no TCX or FIT file'),
      );
    }
    expect(readRecording(utf8.encode('<TrainingCenterDatabase/>')), isNull);
  });

  test('refuses damaged files', () {
    final good = indoorFit([(0, 100), (1, 101)]);
    final changed = Uint8List.fromList(good)..[40] ^= 1;
    for (final bad in [
      good.sublist(0, 13),
      good.sublist(0, good.length ~/ 2),
      good.sublist(0, good.length - 1),
      changed,
      [...good, ...utf8.encode('rest')],
      // A message nobody described.
      fitFile([
        [3, 1, 2],
      ]),
    ]) {
      expect(() => readRecording(Uint8List.fromList(bad)), refuses(damaged));
    }
  });
}

Duration _seconds(int seconds) => Duration(seconds: seconds);
