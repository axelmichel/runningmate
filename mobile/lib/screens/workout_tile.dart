import 'package:flutter/material.dart';

import '../goals/goals.dart';
import '../health/health_controller.dart';
import '../health/model.dart';
import '../mac/mac_controller.dart';
import '../providers/provider_controller.dart';
import '../map/map_controller.dart';
import '../profile/profile_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../training/training.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import '../widgets/sport_icon.dart';
import '../widgets/training_mark.dart';
import 'activity_screen.dart';

/// An activity in the list; a tap opens its details.
class WorkoutTile extends StatelessWidget {
  const WorkoutTile(
    this.workout, {
    super.key,
    required this.health,
    required this.mac,
    required this.providers,
    required this.profile,
    required this.map,
    this.isNew = false,
    this.stars = const [],
    this.session,
    this.timeOnly = false,
    this.preview,
  });

  final Workout workout;

  /// Where its details are read from.
  final HealthController health;
  final MacController mac;
  final ProviderController providers;
  final ProfileController profile;
  final MapController map;

  /// Whether it carries the "New" label.
  final bool isNew;

  /// The goals it reached.
  final List<Goal> stars;

  /// The training session it did.
  final SessionStatus? session;

  /// Where the day is already said.
  final bool timeOnly;

  /// Below the values, as wide as the card; makes it one of the larger cards.
  final Widget? preview;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final distance = workout.distanceMeters;
    final preview = this.preview;
    final values = Padding(
      padding: const EdgeInsets.fromLTRB(11, 11, 14, 11),
      child: _values(texts, theme, colors, distance),
    );
    return AppCard(
      radius: preview == null ? AppRadius.row : AppRadius.card,
      padding: EdgeInsets.zero,
      onTap: () => ActivityScreen.open(
        context,
        workout,
        mac: mac,
        providers: providers,
        profile: profile,
        map: map,
      ),
      child: preview == null
          ? values
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [values, preview],
            ),
    );
  }

  Widget _values(
    Texts texts,
    TextTheme theme,
    AppColors colors,
    int? distance,
  ) {
    return Row(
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
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(texts.sport(workout.sport), style: theme.titleSmall),
                      if (isNew)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          decoration: BoxDecoration(
                            color: colors.newLabel,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            texts.newMark,
                            style: theme.bodySmall!.copyWith(
                              fontSize: 11,
                              height: 18 / 11,
                              fontWeight: FontWeight.w600,
                              color: colors.onNewLabel,
                            ),
                          ),
                        ),
                      if (stars.isNotEmpty)
                        Semantics(
                          label: texts.starFor(stars),
                          child: LineIcon(
                            LineIcons.star,
                            size: 16,
                            color: colors.primary,
                          ),
                        ),
                      if (session?.verdict case final verdict?)
                        TrainingMark(
                          verdict,
                          size: 18,
                          label: texts.trainingSign(verdict),
                        ),
                    ],
                  ),
                  Text(
                    timeOnly
                        ? texts.atTime(workout.start)
                        : '${texts.shortDay(workout.start)} · '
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
    );
  }
}
