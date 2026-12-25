/// Activities as TCX, the way they travel between the iPhone and the Mac.
library;

import 'package:xml/xml_events.dart';

import '../health/model.dart';
import '../health/values.dart';
import '../sport_names.dart';

/// The recording in a TCX file.
typedef Track = ({
  DateTime start,
  DateTime end,
  List<RoutePoint> route,
  List<HeartRatePoint> heartRate,
});

/// The desktop app counts heart rate only at a point of the route, so each point gets the nearest
/// measurement up to this far from it.
const _heartRateReach = Duration(seconds: 15);

/// A longer gap is a wrong clock and no pause, as in the desktop app (`CLOCK_JUMP` in
/// `importer/tcx.rs`).
const _clockJump = Duration(hours: 12);

/// Whether [activity], with its details, is sent. Without a route it waits on the Mac for one to be
/// drawn, which only makes sense for a run, a ride or a walk.
bool goesToMac(Workout activity) =>
    activity.hasRoute || sportFamily(activity.sport) != SportFamily.other;

/// The name of a sport in a TCX file. The desktop app refuses those it does not know.
String tcxSport(String sport) => switch (sportFamily(sport)) {
  SportFamily.running => 'Running',
  SportFamily.cycling => 'Biking',
  SportFamily.walking => sport == 'hiking' ? 'Hike' : 'Walking',
  SportFamily.other => 'Other',
};

/// The `Workout.sport` for an activity type of the desktop app (`activity_type.rs`). [current]
/// stays if it is the same there: the iPhone knows more sports.
String sportFromMac(String type, {String? current}) {
  final sport = switch (type) {
    'Running' || 'Trailrun' || 'Run' || 'Trackrun' || 'Track' => 'running',
    'Walking' || 'Nordic Walking' => 'walking',
    'Hike' || 'Trekking' => 'hiking',
    'Cycling' ||
    'Bike' ||
    'MTB' ||
    'Bicycle' ||
    'Biking' ||
    'E-Bike' ||
    'Gravelbike' ||
    'Mountainbike' => 'biking',
    _ => switch (type.toLowerCase().replaceAll(' ', '_')) {
      final name when sportNames.containsKey(name) => name,
      _ => 'other',
    },
  };
  return current != null && tcxSport(current) == tcxSport(sport)
      ? current
      : sport;
}

/// [activity] with its details as a TCX file. A route that began before the activity or went on
/// after it is cut to it.
String writeTcx(Workout activity) {
  final route = [
    for (final point in activity.route)
      if (!point.time.isBefore(activity.start) &&
          !point.time.isAfter(activity.end))
        point,
  ];
  final beats = activity.heartRate;
  final beatsAlong = _nearest(
    [for (final point in route) point.time],
    [for (final beat in beats) beat.time],
  );
  final pointsNear = _nearest(
    [for (final beat in beats) beat.time],
    [for (final point in route) point.time],
  );
  final distance = activity.distanceMeters;
  final points = [
    for (final (index, point) in route.indexed)
      (
        point.time,
        '<Position><LatitudeDegrees>${point.latitude}</LatitudeDegrees>'
            '<LongitudeDegrees>${point.longitude}</LongitudeDegrees></Position>'
            '${_element('AltitudeMeters', point.altitude)}'
            '${_heartRate(beatsAlong[index], beats)}',
      ),
    // Those without a point of the route near them.
    for (final (index, beat) in beats.indexed)
      if (pointsNear[index] == null) (beat.time, _heartRate(index, beats)),
    // The Mac shows the distance that was measured while the route is missing.
    if (route.isEmpty) ...[
      (activity.start, _element('DistanceMeters', distance == null ? null : 0)),
      (activity.end, _element('DistanceMeters', distance)),
    ],
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final start = _time(points.first.$1);
  final track = [
    for (final (time, content) in points)
      '<Trackpoint><Time>${_time(time)}</Time>$content</Trackpoint>\n',
  ].join();
  return '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<TrainingCenterDatabase '
      'xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2">\n'
      '<Activities><Activity Sport="${tcxSport(activity.sport)}"><Id>$start</Id>\n'
      '<Lap StartTime="$start">'
      '<TotalTimeSeconds>${activity.duration.inMilliseconds / 1000}</TotalTimeSeconds>'
      '<DistanceMeters>${distance ?? 0}</DistanceMeters>'
      '<Calories>${activity.energyKcal ?? 0}</Calories>'
      '<Intensity>Active</Intensity><TriggerMethod>Manual</TriggerMethod><Track>\n'
      '$track'
      '</Track></Lap></Activity></Activities>\n</TrainingCenterDatabase>\n';
}

String _time(DateTime time) => time.toUtc().toIso8601String();

String _element(String name, num? value) =>
    value == null ? '' : '<$name>$value</$name>';

String _heartRate(int? index, List<HeartRatePoint> beats) => index == null
    ? ''
    : '<HeartRateBpm><Value>${beats[index].bpm}</Value></HeartRateBpm>';

/// For each of [times] the index of the nearest of [others], null if that is out of
/// [_heartRateReach]. Both are sorted.
List<int?> _nearest(List<DateTime> times, List<DateTime> others) {
  var next = 0;
  Duration away(DateTime time, int index) =>
      others[index].difference(time).abs();
  return [
    for (final time in times)
      if (others.isEmpty)
        null
      else
        () {
          while (next + 1 < others.length &&
              away(time, next + 1) <= away(time, next)) {
            next++;
          }
          return away(time, next) <= _heartRateReach ? next : null;
        }(),
  ];
}

/// Reads a TCX file; throws a [FormatException] if it is none or has no times.
Track readTcx(String xml) {
  final times = <DateTime>[];
  final points = <(double?, double?, double?, double?)>[];
  final path = <String>[];
  DateTime? time;
  double? latitude, longitude, altitude, bpm;
  for (final event in parseEvents(xml, validateNesting: true)) {
    switch (event) {
      case XmlStartElementEvent(:final localName, :final isSelfClosing):
        if (localName == 'Trackpoint') {
          time = null;
          latitude = longitude = altitude = bpm = null;
        }
        if (!isSelfClosing) path.add(localName);
      case XmlEndElementEvent(:final localName):
        path.removeLast();
        if (localName == 'Trackpoint' && time != null) {
          times.add(time);
          points.add((latitude, longitude, altitude, bpm));
        }
      case XmlTextEvent(value: final text) when path.contains('Trackpoint'):
        switch (path.last) {
          case 'Time':
            time = DateTime.tryParse(text.trim())?.toLocal() ?? time;
          case 'LatitudeDegrees':
            latitude = double.tryParse(text.trim());
          case 'LongitudeDegrees':
            longitude = double.tryParse(text.trim());
          case 'AltitudeMeters':
            altitude = double.tryParse(text.trim());
          case 'Value' when path[path.length - 2] == 'HeartRateBpm':
            bpm = double.tryParse(text.trim());
        }
      default:
    }
  }
  if (times.isEmpty) throw const FormatException('no times in this file');
  _closeClockJumps(times);
  return (
    start: times.first,
    end: times.last,
    route: [
      for (final (index, (latitude, longitude, altitude, _)) in points.indexed)
        if (latitude != null && longitude != null)
          RoutePoint(
            time: times[index],
            latitude: latitude,
            longitude: longitude,
            altitude: altitude,
          ),
    ],
    heartRate: [
      for (final (index, (_, _, _, bpm)) in points.indexed)
        if (bpm != null) HeartRatePoint(times[index], bpm),
    ],
  );
}

/// Every time after a gap longer than [_clockJump] follows the one before it by a second.
void _closeClockJumps(List<DateTime> times) {
  var shift = Duration.zero;
  for (var i = 1; i < times.length; i++) {
    final gap = times[i].subtract(shift).difference(times[i - 1]);
    if (gap > _clockJump) shift += gap - const Duration(seconds: 1);
    times[i] = times[i].subtract(shift);
  }
}

/// Whether both have the same route and heart rate.
bool sameTrack(Track a, Track b) {
  bool same<T>(List<T> a, List<T> b, Object Function(T) values) =>
      a.length == b.length &&
      a.indexed.every((point) => values(point.$2) == values(b[point.$1]));
  return same(
        a.route,
        b.route,
        (point) =>
            (_ms(point.time), point.latitude, point.longitude, point.altitude),
      ) &&
      same(a.heartRate, b.heartRate, (point) => (_ms(point.time), point.bpm));
}

int _ms(DateTime time) => time.millisecondsSinceEpoch;
