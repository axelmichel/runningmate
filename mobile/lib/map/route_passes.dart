/// Where the passes over segments are on the route of an activity, and their numbers beside it.
library;

import 'dart:math';

import 'package:flutter/painting.dart';

import '../segments/segment.dart';
import '../theme/colors.dart';
import 'route_colors.dart';

/// A pass on the map.
class PlacedPass {
  const PlacedPass(this.number, this.lines, this._beside);

  final int number;

  /// Its part of the route; at least one line.
  final List<List<Offset>> lines;

  /// From its start to its number, which stays as far from it however large the map is; null if the
  /// same number is there already.
  final Offset? _beside;

  static const _radius = 11.0;
  static const _ring = 2.5;

  /// From the start of the pass to the middle of its number.
  static const _distance = 20.0;

  /// The middle of the number, on a map that is [zoom] times as large and moved by [offset].
  Offset? markAt({double zoom = 1, Offset offset = Offset.zero}) =>
      switch (_beside) {
        final beside? => lines.first.first * zoom + offset + beside,
        null => null,
      };

  void paintNumber(
    Canvas canvas,
    AppColors colors,
    TextStyle style, {
    double zoom = 1,
    Offset offset = Offset.zero,
  }) {
    final at = markAt(zoom: zoom, offset: offset);
    if (at == null) return;
    canvas
      ..drawCircle(at, _radius + _ring / 2, Paint()..color = colors.card)
      ..drawCircle(at, _radius - _ring / 2, Paint()..color = colors.segment);
    final text = TextPainter(
      text: TextSpan(
        text: '$number',
        style: style.copyWith(
          color: colors.onSegment,
          fontSize: number < 10 ? 13 : 10,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text
      ..paint(canvas, at - text.size.center(Offset.zero))
      ..dispose();
  }
}

/// The [passes] on the [route]; those that it does not reach are left out. The numbers are where the
/// most room is [within] the map: beside the route, its start and each other.
List<PlacedPass> placePasses(
  PlacedRoute route,
  List<Passed> passes, {
  required Rect within,
}) {
  final result = <PlacedPass>[];
  final marks = [route.lines.first.first];
  final room = within.deflate(PlacedPass._radius + PlacedPass._ring);
  for (final (:number, segment: _, :effort) in passes) {
    final lines = route.between(effort.startKm * 1000, effort.endKm * 1000);
    if (lines.isEmpty) continue;
    final start = lines.first.first;
    final isThere = result.any(
      (other) =>
          other.number == number &&
          (other.lines.first.first - start).distance < PlacedPass._distance,
    );
    final beside = isThere ? null : _besideWithRoom(route, start, marks, room);
    if (beside != null) marks.add(start + beside);
    result.add(PlacedPass(number, lines, beside));
  }
  return result;
}

Offset _besideWithRoom(
  PlacedRoute route,
  Offset start,
  List<Offset> marks,
  Rect room,
) {
  const directions = 16;
  // How far two marks have to be from each other, compared to how far one is from the route.
  const apart = 2 * PlacedPass._radius / PlacedPass._distance + 0.1;
  var best = Offset.zero;
  var most = double.negativeInfinity;
  for (var direction = 0; direction < directions; direction++) {
    // Above it first.
    final beside = Offset.fromDirection(
      2 * pi * direction / directions - pi / 2,
      PlacedPass._distance,
    );
    final at = start + beside;
    var free = PlacedPass._distance;
    for (final mark in marks) {
      free = min(free, (mark - at).distance / apart);
    }
    for (final line in route.lines) {
      for (var i = 1; i < line.length; i++) {
        free = min(free, _distanceToLine(at, line[i - 1], line[i]));
      }
    }
    if (!room.contains(at)) free -= 1000;
    // Not for what is only a rounding error.
    if (free > most + 0.01) (best, most) = (beside, free);
  }
  return best;
}

double _distanceToLine(Offset point, Offset from, Offset to) {
  final along = to - from;
  final length = along.distanceSquared;
  final way = point - from;
  if (length == 0) return way.distance;
  final share = (way.dx * along.dx + way.dy * along.dy) / length;
  return (way - along * share.clamp(0.0, 1.0)).distance;
}
