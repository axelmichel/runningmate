import 'package:flutter/material.dart';

import '../health/course.dart';
import '../health/model.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import 'course_card.dart';

/// The curves of an activity, and a hint if it has no heart rate.
class AnalysisScreen extends StatelessWidget {
  const AnalysisScreen(this.activity, this.course, {super.key});

  final Workout activity;
  final Course course;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        // Also with something scrolled under it.
        backgroundColor: colors.background,
        titleSpacing: AppSpacing.page,
        title: Row(
          spacing: 12,
          children: [
            const AppBackButton(),
            Flexible(
              // As large as fits the header.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      texts.analysis,
                      style: theme.textTheme.titleLarge!.copyWith(
                        fontSize: 20,
                        height: 1.25,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      [
                        texts.sport(activity.sport),
                        texts.shortDay(activity.start),
                        texts.timeOfDay(activity.start),
                      ].join(' · '),
                      style: theme.textTheme.bodySmall!.copyWith(height: 1.38),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          8,
          AppSpacing.page,
          32,
        ),
        children: [
          CourseCard(course),
          if (!course.curves.containsKey(CourseCurve.heartRate)) ...[
            const SizedBox(height: AppSpacing.betweenCards),
            _NoHeartRate(activity),
          ],
        ],
      ),
    );
  }
}

class _NoHeartRate extends StatelessWidget {
  const _NoHeartRate(this.activity);

  final Workout activity;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(11),
            ),
            child: LineIcon(LineIcons.heart, size: 19, color: colors.text),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(texts.noHeartRate, style: theme.textTheme.titleSmall),
                Text(
                  activity.inHealth
                      ? texts.noHeartRateFound
                      : texts.noHeartRateRecorded,
                  style: theme.textTheme.bodySmall!.copyWith(
                    fontSize: 14,
                    height: 20 / 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
