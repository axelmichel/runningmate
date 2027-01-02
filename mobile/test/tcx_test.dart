import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/tcx.dart';

import 'fake_health.dart';

void main() {
  final start = DateTime(2030, 5, 20, 8);
  DateTime at(int seconds) => start.add(Duration(seconds: seconds));
  RoutePoint point(int seconds, {double? altitude = 12.5}) => RoutePoint(
    time: at(seconds),
    latitude: 0.5,
    longitude: seconds / 1000,
    altitude: altitude,
  );
  final run = workout(
    'a',
    start,
    distanceMeters: 1000,
    energyKcal: 80,
    length: const Duration(minutes: 10),
    duration: const Duration(minutes: 9),
  );

  test('writes what an activity has, and reads it again', () {
    final activity = run.withDetails(
      [point(0), point(60), point(120, altitude: null)],
      [HeartRatePoint(at(2), 100), HeartRatePoint(at(65), 130)],
    );
    final tcx = writeTcx(activity);
    for (final part in [
      '<Activity Sport="Running">',
      '<TotalTimeSeconds>540.0</TotalTimeSeconds>',
      '<DistanceMeters>1000</DistanceMeters>',
      '<Calories>80</Calories>',
      '<Time>${start.toUtc().toIso8601String()}</Time>',
    ]) {
      expect(tcx, contains(part));
    }
    final track = readTcx(tcx);
    expect((track.start, track.end), (start, at(120)));
    expect(
      [for (final point in track.route) (point.time, point.altitude)],
      [(start, 12.5), (at(60), 12.5), (at(120), null)],
    );
    // At the points of the route, where the Mac looks for it.
    expect(
      [for (final beat in track.heartRate) (beat.time, beat.bpm)],
      [(start, 100), (at(60), 130)],
    );
    expect(sameTrack(track, readTcx(writeTcx(activity))), isTrue);
    expect(
      sameTrack(track, readTcx(writeTcx(run.withDetails([point(0)], [])))),
      isFalse,
    );
  });

  test('keeps heart rate away from the route, as in a tunnel', () {
    final track = readTcx(
      writeTcx(
        run.withDetails(
          [point(0), point(300)],
          [HeartRatePoint(at(1), 100), HeartRatePoint(at(150), 140)],
        ),
      ),
    );
    expect(
      [for (final beat in track.heartRate) (beat.time, beat.bpm)],
      [(start, 100), (at(150), 140)],
    );
    expect(track.route, hasLength(2));
  });

  test('cuts a route that began before the activity', () {
    final track = readTcx(
      writeTcx(run.withDetails([point(-60), point(10), point(700)], [])),
    );
    expect([for (final point in track.route) point.time], [at(10)]);
  });

  test('without a route it has start, end and distance', () {
    final tcx = writeTcx(run);
    final track = readTcx(tcx);
    expect((track.start, track.end), (run.start, run.end));
    expect(track.route, isEmpty);
    expect(tcx, contains('<DistanceMeters>1000</DistanceMeters></Trackpoint>'));
  });

  test('reads what another program wrote', () {
    // The made-up recording of the desktop app's own tests.
    final track = readTcx(
      File('../app/src-tauri/tests/fixtures/synthetic_run.tcx')
          .readAsStringSync(),
    );
    expect(track.route, isNotEmpty);
    expect(track.heartRate, isNotEmpty);
    expect(track.end.isAfter(track.start), isTrue);
  });

  test('a clock that was wrong at first does not make it last for years', () {
    String trackpoint(String time) =>
        '<Trackpoint><Time>$time</Time></Trackpoint>';
    final track = readTcx(
      '<Track>${trackpoint('2000-01-01T00:00:00Z')}'
      '${trackpoint('2030-05-20T08:00:00Z')}'
      '${trackpoint('2030-05-20T08:00:10Z')}</Track>',
    );
    expect(track.end.difference(track.start), const Duration(seconds: 11));
  });

  test('leaves out numbers that are none', () {
    final tcx = writeTcx(
      run.withDetails(
        [point(0), point(60), point(120)],
        [HeartRatePoint(start, 100), HeartRatePoint(at(60), 130)],
      ),
    );
    Track without(String tag, String value) => readTcx(
      tcx.replaceFirst(RegExp('<$tag>[^<]+</$tag>'), '<$tag>$value</$tag>'),
    );
    for (final value in ['NaN', 'Infinity', '-1e999']) {
      expect(
        [
          for (final point in without('AltitudeMeters', value).route)
            point.altitude,
        ],
        [null, 12.5, 12.5],
      );
      for (final tag in ['LatitudeDegrees', 'LongitudeDegrees']) {
        expect(
          [for (final point in without(tag, value).route) point.time],
          [at(60), at(120)],
        );
      }
      expect(
        [for (final beat in without('Value', value).heartRate) beat.bpm],
        [130],
      );
    }
  });

  test('refuses what is no recording', () {
    for (final text in [
      '',
      'no XML',
      '<Track></Track>',
      '<Track><Trackpoint>',
    ]) {
      expect(() => readTcx(text), throwsFormatException, reason: text);
    }
  });

  test('sends activities with a route, and runs, rides and walks without', () {
    final routed = workout(
      'a',
      start,
      sport: 'skating',
    ).withDetails([point(0)], []);
    expect(goesToMac(routed), isTrue);
    for (final (sport, goes) in [
      ('running', true),
      ('biking', true),
      ('walking', true),
      ('hiking', true),
      ('yoga', false),
    ]) {
      expect(goesToMac(workout('a', start, sport: sport)), goes, reason: sport);
    }
  });

  test('names sports as the desktop app does, and back', () {
    for (final (here, there) in [
      ('running', 'Running'),
      ('biking', 'Biking'),
      ('walking', 'Walking'),
      ('hiking', 'Hike'),
      ('yoga', 'Other'),
    ]) {
      expect(tcxSport(here), there);
      expect(sportFromMac(there), here == 'yoga' ? 'other' : here);
    }
    expect(sportFromMac('Trailrun'), 'running');
    expect(sportFromMac('Mountainbike'), 'biking');
    expect(sportFromMac('Something new'), 'other');
    // The Mac knows it only as another sport; a changed one counts.
    expect(sportFromMac('Other', current: 'yoga'), 'yoga');
    expect(sportFromMac('Running', current: 'yoga'), 'running');
  });
}
