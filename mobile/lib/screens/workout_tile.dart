import 'package:flutter/material.dart';

import '../health/model.dart';
import '../texts.dart';
import '../widgets/sport_icon.dart';
import 'workout_screen.dart';

/// A workout in the list; a tap opens its details.
class WorkoutTile extends StatelessWidget {
  const WorkoutTile(this.workout, {super.key});

  final Workout workout;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final distance = workout.distanceMeters;
    return ListTile(
      leading: SportIcon(workout.sport),
      title: Text(texts.sport(workout.sport)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(texts.dateTime(workout.start)),
          Text(
            [
              if (distance != null) texts.kilometers(distance),
              texts.clock(workout.duration),
            ].join(' · '),
          ),
          Text(workout.sourceName),
          Wrap(
            spacing: 12,
            children: [
              _Flag(workout.hasRoute, Icons.route, texts.route, texts.noRoute),
              _Flag(
                workout.hasHeartRate,
                Icons.favorite,
                texts.heartRate,
                texts.noHeartRate,
              ),
            ],
          ),
        ],
      ),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => WorkoutScreen(workout))),
    );
  }
}

/// Whether the workout has something, with an icon and in words.
class _Flag extends StatelessWidget {
  const _Flag(this.present, this.icon, this.yes, this.no);

  final bool present;
  final IconData icon;
  final String yes;
  final String no;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = present ? colors.primary : colors.outline;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        // With large text the words are wider than the line.
        Flexible(
          child: Text(present ? yes : no, style: TextStyle(color: color)),
        ),
      ],
    );
  }
}
