import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../health/health_controller.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_tab_bar.dart';
import '../widgets/line_icon.dart';
import '../widgets/segmented_switch.dart';
import 'activities_header.dart';
import 'day_card.dart';
import 'inventory_screen.dart';
import 'messages.dart';
import 'month_calendar.dart';
import 'workout_tile.dart';

/// Start screen: the activities of a month and, on a second tab, the daily values.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.health,
    this.newActivities = const {},
  });

  final HealthController health;

  /// The ids of the activities to mark as new.
  final Set<String> newActivities;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  /// The day the list is filtered by.
  DateTime? _day;

  Widget _inventoryButton(Texts texts, Widget icon) => IconButton(
    icon: icon,
    tooltip: texts.inventoryTitle,
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InventoryScreen(source: widget.health.source),
      ),
    ),
  );

  /// Forgets the picked day once the month on the screen has no activities on it: they were
  /// deleted, or another month is shown. It does not come back with them.
  void _dropEmptyDay() {
    final found = widget.health.activities;
    if (found == null ||
        !found.activities.any((activity) => dayOf(activity.start) == _day)) {
      _day = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final activitiesTab = _tab == 0;
    return Scaffold(
      appBar: activitiesTab
          ? null
          : AppBar(
              title: const Text('RunningMate'),
              actions: [
                _inventoryButton(texts, const Icon(Icons.fact_check_outlined)),
              ],
            ),
      // Without an app bar nothing else says how the status bar has to look.
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.of(context).brightness == Brightness.light
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: widget.health,
            builder: (context, _) {
              // Here, and not with the list: this also runs while the other tab is shown.
              _dropEmptyDay();
              final snapshot = widget.health.snapshot;
              final error = widget.health.error;
              if (!activitiesTab && snapshot == null && error == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return RefreshIndicator(
                onRefresh: widget.health.refresh,
                child: ListView(
                  key: PageStorageKey(_tab),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: activitiesTab
                      ? _activities(texts)
                      : [
                          if (error != null) ReadError(error),
                          if (snapshot != null) ..._days(texts, snapshot),
                        ],
                ),
              );
            },
          ),
        ),
      ),
      bottomNavigationBar: AppTabBar(
        selected: _tab,
        onSelected: (tab) => setState(() => _tab = tab),
        tabs: [
          (LineIcons.activity, texts.workouts),
          (LineIcons.heartPulse, texts.dailyValues),
          (LineIcons.link, texts.connections),
        ],
        // There is no screen of the connections yet.
        unavailable: const {2},
      ),
    );
  }

  List<Widget> _activities(Texts texts) {
    final health = widget.health;
    final error = health.error;
    final month = health.month;
    final found = health.activities;
    final day = _day;
    final newCount =
        found?.activities
            .where((activity) => widget.newActivities.contains(activity.id))
            .length ??
        0;
    Widget page(Widget child, {double top = AppSpacing.betweenCards}) =>
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.page,
            top,
            AppSpacing.page,
            0,
          ),
          child: child,
        );
    return [
      page(
        ActivitiesHeader(
          readAt: health.snapshot?.readAt,
          now: health.now,
          // The sync button of the design; for now it leads to what is in Apple Health.
          action: _inventoryButton(
            texts,
            LineIcon(
              LineIcons.refresh,
              size: 20,
              color: Theme.of(context).extension<AppColors>()!.primary,
            ),
          ),
        ),
        top: AppSpacing.betweenRows,
      ),
      if (error != null) ReadError(error),
      page(
        SegmentedSwitch(
          segments: [
            ('day', texts.dayPeriod),
            ('week', texts.weekPeriod),
            ('month', texts.monthPeriod),
          ],
          selected: 'month',
          // There are no views of a day and a week yet.
          unavailable: const {'day', 'week'},
          onChanged: (_) {},
        ),
      ),
      page(
        MonthCalendar(
          month: month,
          activities: found,
          today: health.now(),
          selected: day,
          newActivities: widget.newActivities,
          onDayTapped: (tapped) =>
              setState(() => _day = tapped == day ? null : tapped),
          onPrevious: () => health.turnMonth(-1),
          onNext: health.isCurrentMonth ? null : () => health.turnMonth(1),
        ),
      ),
      if (found == null) ...[
        if (error == null)
          page(const Center(child: CircularProgressIndicator())),
      ] else if (found.activities.isEmpty)
        NothingFound(texts.noWorkouts)
      else ...[
        page(
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                day == null
                    ? texts.activityCount(found.activities.length)
                    : texts.shortDay(day),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (day != null)
                TextButton(
                  onPressed: () => setState(() => _day = null),
                  child: Text(texts.showAll),
                ),
              if (day == null && newCount > 0)
                Text(
                  texts.newCount(newCount),
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).extension<AppColors>()!.newLabel,
                  ),
                ),
            ],
          ),
        ),
        for (final activity
            in (day == null
                    ? found
                    : PeriodActivities(Period.day(day), found.activities))
                .activities)
          page(
            WorkoutTile(
              activity,
              source: health.source,
              now: health.now,
              isNew: widget.newActivities.contains(activity.id),
            ),
            top: AppSpacing.betweenRows,
          ),
        const SizedBox(height: 20),
      ],
    ];
  }

  List<Widget> _days(Texts texts, HealthSnapshot snapshot) =>
      snapshot.days.every((day) => day.isEmpty)
      ? [NothingFound(texts.noDailyValues)]
      : [for (final day in snapshot.days) DayCard(day)];
}
