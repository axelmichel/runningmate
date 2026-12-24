import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../theme/theme.dart';
import 'line_icon.dart';

/// The icon of a sport (`Workout.sport`) on its tile. Running, walking and cycling have their own
/// figure and colour, indoors too; every other sport shares a neutral one.
///
/// It only decorates: whoever shows it also names the sport.
class SportIcon extends StatelessWidget {
  const SportIcon(this.sport, {super.key});

  final String sport;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final (icon, color, tile) = switch (sport) {
      'running' || 'running_treadmill' => (
        LineIcons.running,
        colors.running,
        colors.runningTile,
      ),
      'walking' || 'walking_treadmill' => (
        LineIcons.walking,
        colors.walking,
        colors.walkingTile,
      ),
      'biking' || 'biking_stationary' => (
        LineIcons.bike,
        colors.cycling,
        colors.cyclingTile,
      ),
      _ => (LineIcons.activity, colors.textMutedOnSurface, colors.surface),
    };
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tile,
        borderRadius: BorderRadius.circular(AppRadius.sportTile),
      ),
      child: LineIcon(icon, color: color),
    );
  }
}
