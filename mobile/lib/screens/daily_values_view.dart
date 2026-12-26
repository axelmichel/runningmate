import 'package:flutter/material.dart';

import '../health/daily.dart';
import '../health/health_controller.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../mac/mac_controller.dart';
import '../texts.dart';
import '../theme/theme.dart';
import '../widgets/segmented_switch.dart';
import 'calendar_strip.dart';
import 'day_course.dart';
import 'day_values.dart';
import 'explanation_screen.dart';
import 'first_read_card.dart';
import 'goal_cards.dart';
import 'goals_screen.dart';
import 'kind_chips.dart';
import 'messages.dart';
import 'month_values.dart';
import 'trend_screen.dart';
import 'week_values.dart';
import 'when_read.dart';

/// The daily values of a day, a week or a month, below the title of their tab.
class DailyValuesView extends StatelessWidget {
  const DailyValuesView({
    super.key,
    required this.health,
    required this.mac,
    required this.kind,
    required this.onKind,
  });

  final HealthController health;

  /// Has the goals.
  final MacController mac;

  /// The one the month shows.
  final HealthKind kind;
  final ValueChanged<HealthKind> onKind;

  void _openTrend(BuildContext context, HealthKind kind) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TrendScreen(health: health, kind: kind),
        ),
      );

  void _openExplanation(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ExplanationScreen(kind: kind)),
  );

  static const _spinner = Center(child: CircularProgressIndicator());

  static Widget _inPage(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final shown = health.shownValues;
    final firstRead = health.firstReadOfValues;
    final isKnown = health.hasValuesOf(shown.period);
    final isLoading = !isKnown && health.error == null;
    // Without a single value, access can be what is missing.
    final nothing = isKnown && health.history.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.betweenCards,
      children: [
        if (firstRead != null)
          _inPage(
            FirstReadCard(
              texts.firstReadOfValues(firstRead.from),
              firstRead.share,
            ),
          ),
        if (health.error case final error?) ReadError(error),
        _inPage(
          SegmentedSwitch(
            segments: [
              (PeriodKind.day, texts.dayPeriod),
              (PeriodKind.week, texts.weekPeriod),
              (PeriodKind.month, texts.monthPeriod),
            ],
            selected: shown.kind,
            onChanged: (view) => health.showValues(view: view),
          ),
        ),
        ...switch (shown.kind) {
          PeriodKind.day => _day(
            context,
            isKnown: isKnown,
            isLoading: isLoading,
            nothing: nothing,
          ),
          PeriodKind.week => _week(context, isKnown: isKnown),
          PeriodKind.month => _month(context, isKnown: isKnown),
        },
        // The day has it in place of its card.
        if (isLoading && shown.kind != PeriodKind.day) _spinner,
        if (nothing) NothingFound(texts.noDailyValues),
        const SizedBox(height: 6),
      ],
    );
  }

  DateTime get _today => dayOf(health.now());

  List<Widget> _day(
    BuildContext context, {
    required bool isKnown,
    required bool isLoading,
    required bool nothing,
  }) {
    final day = health.shownValues.date;
    return [
      CalendarStrip(
        selected: day,
        shownWeek: day,
        today: _today,
        // No dots: every day has values.
        activitiesOn: (_) => null,
        onSelected: (other) => health.showValues(day: other),
        // Paging picks the same weekday, so that what is below belongs to the week shown.
        onWeekShown: (monday) => health.showValues(
          day: daysAfter(
            monday,
            health.shownValues.date.weekday - DateTime.monday,
          ),
        ),
      ),
      if (isLoading) _spinner,
      if (isKnown && !nothing)
        _inPage(
          WhenRead(
            key: ValueKey(day),
            read: () => health.course(day),
            changes: health.changes,
            builder: (context, course, error) => DayCourseCard(
              day: day,
              history: health.history,
              activities: health.allActivities,
              today: _today,
              course: course,
              error: error,
            ),
          ),
        ),
      ..._goals(),
      // Also of a day that is still to be read: the last values stored, with their date.
      if (isKnown && !nothing ||
          health.valuesEndBefore(health.shownValues.period))
        _inPage(
          DayMeasures(
            day: day,
            history: health.history,
            today: _today,
            onKind: (kind) => _openTrend(context, kind),
          ),
        ),
    ];
  }

  VoidCallback? get _next =>
      health.shownValues.period.contains(_today) ? null : () => _turn(1);
  void _turn(int steps) =>
      health.showValues(day: health.shownValues.turned(steps));

  /// The goals for each day, week or month, as that on the screen is. Those of which not everything
  /// was read that counts are left out.
  List<Widget> _goals() {
    final goals = [
      for (final progress in mac.goals.progress(health.now()))
        if (mac.goals.isKnown(progress.goal, health.shownValues.period))
          progress,
    ];
    return [
      if (goals.isNotEmpty)
        _inPage(
          PeriodGoals(
            kind: health.shownValues.kind,
            period: health.shownValues.period,
            goals: goals,
            onShowAll: (context) => GoalsScreen.open(context, mac),
          ),
        ),
    ];
  }

  List<Widget> _week(BuildContext context, {required bool isKnown}) {
    final week = health.shownValues.period;
    return [
      _inPage(
        WhenRead(
          key: ValueKey(week.start),
          read: () => health.trainingSteps(week),
          changes: health.changes,
          builder: (context, training, error) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WeekSteps(
                week: week,
                history: isKnown ? health.history : null,
                training: training ?? const {},
                today: _today,
                onPrevious: () => _turn(-1),
                onNext: _next,
              ),
              if (error != null) ReadError(error),
            ],
          ),
        ),
      ),
      ..._goals(),
      if (isKnown)
        _inPage(
          WeekMeasures(
            week: week,
            history: health.history,
            onKind: (kind) => _openTrend(context, kind),
          ),
        ),
    ];
  }

  List<Widget> _month(BuildContext context, {required bool isKnown}) => [
    KindChips(kinds: monthKinds, selected: kind, onChanged: onKind),
    _inPage(
      MonthValues(
        month: health.shownValues.period,
        kind: kind,
        history: isKnown ? health.history : null,
        isBeforeKnown: health.hasValuesOf(
          MonthValues.before(health.shownValues.period),
        ),
        today: _today,
        onPrevious: () => _turn(-1),
        onNext: _next,
        onTrend: () => _openTrend(context, kind),
        onExplain: () => _openExplanation(context),
      ),
    ),
    ..._goals(),
  ];
}
