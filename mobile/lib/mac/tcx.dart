/// Activities as TCX, the way they travel between the iPhone and the Mac.
library;

import 'package:xml/xml_events.dart';

import '../health/model.dart';
import '../health/trackpoints.dart';
import '../health/values.dart';
import '../sport_names.dart';

/// The recording in a TCX file.
typedef Track = ({
  DateTime start,
  DateTime end,
  List<RoutePoint> route,
  List<HeartRatePoint> heartRate,
});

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

/// [activity] with its details as a TCX file.
String writeTcx(Workout activity) {
  final recorded = trackpointsOf(activity);
  final distance = activity.distanceMeters;
  final points = [
    for (final (:time, :position, :bpm) in recorded)
      (
        time,
        [
          if (position != null)
            '<Position><LatitudeDegrees>${position.latitude}</LatitudeDegrees>'
                '<LongitudeDegrees>${position.longitude}</LongitudeDegrees></Position>'
                '${_element('AltitudeMeters', position.altitude)}',
          if (bpm != null) '<HeartRateBpm><Value>$bpm</Value></HeartRateBpm>',
        ].join(),
      ),
    // The Mac shows the distance that was measured while the route is missing.
    if (recorded.every((point) => point.position == null)) ...[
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

/// Reads a TCX file; throws a [FormatException] if it is none or has no times.
Track readTcx(String xml) {
  final points = <TrackPoint>[];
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
          points.add((
            time: time,
            latitude: latitude,
            longitude: longitude,
            altitude: altitude,
            bpm: bpm,
          ));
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
  return trackFrom(points);
}

/// What a file has for a moment.
typedef TrackPoint = ({
  DateTime time,
  double? latitude,
  double? longitude,
  double? altitude,
  double? bpm,
});

/// [value] unless it is no number: files can say `NaN`, which cannot be stored.
double? _finite(double? value) =>
    value != null && value.isFinite ? value : null;

/// The recording made of [points]; throws a [FormatException] if there are none.
Track trackFrom(List<TrackPoint> points) {
  if (points.isEmpty) throw const FormatException('no times in this file');
  final times = [for (final point in points) point.time];
  _closeClockJumps(times);
  return (
    start: times.first,
    end: times.last,
    route: [
      for (final (index, (time: _, :latitude, :longitude, :altitude, bpm: _))
          in points.indexed)
        if ((_finite(latitude), _finite(longitude)) case (
          final latitude?,
          final longitude?,
        ))
          RoutePoint(
            time: times[index],
            latitude: latitude,
            longitude: longitude,
            altitude: _finite(altitude),
          ),
    ],
    heartRate: [
      for (final (index, point) in points.indexed)
        if (_finite(point.bpm) case final bpm?)
          HeartRatePoint(times[index], bpm),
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
