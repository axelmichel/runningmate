import 'package:flutter/material.dart';

import '../health/values.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import 'line_icon.dart';

/// The icon of a sport (`Workout.sport`) on its tile. Running, walking and cycling have their own
/// figure and colour, indoors too; every other sport shares a neutral one.
///
/// It only decorates: whoever shows it also names the sport.
class SportIcon extends StatelessWidget {
  const SportIcon(this.sport, {super.key, this.large = false});

  final String sport;

  /// Next to the title of an activity.
  final bool large;

  /// The colour of a sport, for its icon and areas that stand for it.
  static Color colorOf(String sport, AppColors colors) =>
      _look(sport, colors).$2;

  /// The figure of a sport.
  static LineIcons iconOf(String sport, AppColors colors) =>
      _look(sport, colors).$1;

  static (LineIcons, Color, Color) _look(String sport, AppColors colors) =>
      switch (sportFamily(sport)) {
        SportFamily.running => (
          LineIcons.running,
          colors.running,
          colors.runningTile,
        ),
        SportFamily.walking => (
          LineIcons.walking,
          colors.walking,
          colors.walkingTile,
        ),
        SportFamily.cycling => (
          LineIcons.bike,
          colors.cycling,
          colors.cyclingTile,
        ),
        SportFamily.other => (
          LineIcons.activity,
          colors.textMutedOnSurface,
          colors.surface,
        ),
      };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final (icon, color, tile) = _look(sport, colors);
    final size = large ? 48.0 : 42.0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tile,
        borderRadius: BorderRadius.circular(
          large ? AppRadius.largeSportTile : AppRadius.sportTile,
        ),
      ),
      child: LineIcon(icon, color: color, size: large ? 27 : 24),
    );
  }
}
