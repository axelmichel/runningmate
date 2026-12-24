import 'dart:math';

import 'package:flutter/material.dart';

import '../health/model.dart';
import '../health/values.dart';
import '../texts.dart';
import '../theme/theme.dart';
import '../widgets/value_tile.dart';

/// The values of an activity as tiles; one that is missing has no tile. Fewer stand side by side
/// when the text is large.
class ActivityValues extends StatelessWidget {
  const ActivityValues(this.activity, {super.key});

  final Workout activity;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final distance = activity.distanceMeters;
    final pace = averagePace(activity);
    final speed = averageSpeed(activity);
    final heartRate = heartRateRange(activity.heartRate);
    final climb = elevationGain(activity.route);
    final energy = activity.energyKcal;
    return Column(
      spacing: AppSpacing.betweenRows,
      children: [
        _TileGrid(
          columns: 2,
          minWidth: 140,
          tiles: [
            if (distance != null)
              ValueTile(
                label: texts.distance,
                value: texts.inKilometers(distance),
                unit: 'km',
                large: true,
                highlighted: true,
              ),
            ValueTile(
              label: texts.duration,
              value: texts.clock(activity.duration),
              large: true,
            ),
          ],
        ),
        _TileGrid(
          columns: 3,
          minWidth: 100,
          tiles: [
            if (pace != null)
              ValueTile(
                label: texts.pace,
                value: texts.clock(pace),
                unit: '/km',
              ),
            if (speed != null)
              ValueTile(
                label: texts.averageSpeed,
                value: texts.number(speed, decimals: 1),
                unit: 'km/h',
              ),
            if (heartRate != null)
              ValueTile(
                label: texts.heartRate,
                value: texts.number(heartRate.average),
                unit: texts.bpmUnit,
              ),
            if (climb != null)
              ValueTile(
                label: texts.elevationGain,
                value: texts.number(climb),
                unit: 'm',
              ),
            if (energy != null)
              ValueTile(
                label: texts.energy,
                value: texts.number(energy),
                unit: 'kcal',
              ),
          ],
        ),
      ],
    );
  }
}

/// Up to [columns] tiles side by side, each at least [minWidth] wide, more with larger text. The
/// tiles of a row share its width and height.
class _TileGrid extends StatelessWidget {
  const _TileGrid({
    required this.columns,
    required this.minWidth,
    required this.tiles,
  });

  final int columns;
  final double minWidth;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    const gap = AppSpacing.betweenRows;
    final needed = MediaQuery.textScalerOf(context).scale(minWidth);
    return LayoutBuilder(
      builder: (context, box) {
        final fitting = (box.maxWidth + gap) ~/ (needed + gap);
        final perRow = fitting.clamp(1, columns);
        return Column(
          spacing: gap,
          children: [
            for (var i = 0; i < tiles.length; i += perRow)
              IntrinsicHeight(
                child: Row(
                  spacing: gap,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final tile in tiles.sublist(
                      i,
                      min(i + perRow, tiles.length),
                    ))
                      Expanded(child: tile),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
