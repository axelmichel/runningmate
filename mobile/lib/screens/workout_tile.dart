import 'package:flutter/material.dart';

import '../health/health_source.dart';
import '../health/model.dart';
import '../texts.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/sport_icon.dart';
import 'workout_screen.dart';

/// An activity in the list; a tap opens its details.
class WorkoutTile extends StatelessWidget {
  const WorkoutTile(this.workout, {super.key, required this.source});

  final Workout workout;

  /// Where its details are read from.
  final HealthSource source;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context).textTheme;
    final distance = workout.distanceMeters;
    return AppCard(
      radius: AppRadius.row,
      padding: const EdgeInsets.fromLTRB(11, 11, 14, 11),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => WorkoutScreen(workout, source: source),
        ),
      ),
      child: Row(
        children: [
          SportIcon(workout.sport),
          const SizedBox(width: 12),
          // With large text the values move below the name.
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(texts.sport(workout.sport), style: theme.titleSmall),
                    Text(
                      '${texts.shortDay(workout.start)} · '
                      '${texts.timeOfDay(workout.start)}',
                      style: theme.bodySmall,
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (distance != null)
                      Text(texts.kilometers(distance), style: theme.titleSmall),
                    Text(texts.clock(workout.duration), style: theme.bodySmall),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
