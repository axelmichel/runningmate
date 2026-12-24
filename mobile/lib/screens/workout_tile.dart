import 'package:flutter/material.dart';

import '../health/health_source.dart';
import '../health/model.dart';
import '../texts.dart';
import '../widgets/sport_icon.dart';
import 'activity_screen.dart';

/// A workout in the list; a tap opens its details.
class WorkoutTile extends StatelessWidget {
  const WorkoutTile(
    this.workout, {
    super.key,
    required this.source,
    required this.now,
  });

  final Workout workout;

  /// Where its details are read from.
  final HealthSource source;
  final DateTime Function() now;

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
        ],
      ),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ActivityScreen(workout, source: source, now: now),
        ),
      ),
    );
  }
}
