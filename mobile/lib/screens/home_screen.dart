import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../health/health_controller.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../mac/mac_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/app_tab_bar.dart';
import '../widgets/line_icon.dart';
import '../widgets/segmented_switch.dart';
import 'activities_header.dart';
import 'calendar_strip.dart';
import 'connections_cards.dart';
import 'day_card.dart';
import 'day_timeline.dart';
import 'messages.dart';
import 'month_calendar.dart';
import 'no_activity.dart';
import 'route_preview.dart';
import 'week_chart.dart';
import 'workout_tile.dart';

/// Start screen: the activities of a day, a week or a month and, on further tabs, the daily values
/// and the connections.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.health, required this.mac});

  final HealthController health;
  final MacController mac;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  /// The ids of the activities to mark as new.
  Set<String> get _newIds => widget.health.newIds;

  /// The day the list is filtered by.
  DateTime? _day;

  /// While the button beside the title reads Apple Health again.
  bool _readingAgain = false;

  /// Reads Apple Health again, exchanges activities with the paired Mac and says how it went.
  Future<void> _readAgain() async {
    setState(() => _readingAgain = true);
    final messenger = ScaffoldMessenger.of(context);
    final texts = Texts.of(context);
    final paired = widget.mac.isPaired;
    final outcome = await widget.mac.readAndSync();
    if (!mounted) return;
    setState(() => _readingAgain = false);
    final health = widget.health;
    final found = health.activities;
    // It goes on when the iPhone is unlocked.
    if (health.isWaiting ||
        (paired ? outcome == null : health.error == null && found == null)) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            outcome != null
                ? texts.syncOutcome(outcome)
                : health.error == null
                ? texts.updated(found!.activities.length)
                : texts.readFailed,
          ),
        ),
      );
  }

  Widget _readAgainButton(Texts texts) {
    final primary = Theme.of(context).extension<AppColors>()!.primary;
    return IconButton(
      tooltip: widget.mac.isPaired ? texts.syncNow : texts.readAgain,
      onPressed: _readingAgain ? null : _readAgain,
      icon: _readingAgain
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: primary),
            )
          : LineIcon(LineIcons.refresh, size: 20, color: primary),
    );
  }

  /// Forgets the picked day once the week or month on the screen has no activities on it: they
  /// were deleted, or another one is shown. It does not come back with them.
  void _dropEmptyDay() {
    final found = widget.health.activities;
    if (found == null ||
        !found.activities.any((activity) => dayOf(activity.start) == _day)) {
      _day = null;
    }
  }

  /// Switches to the day, week or month of the picked day, or else of what is shown.
  void _showView(PeriodKind view) {
    final day = _day;
    setState(() => _day = null);
    widget.health.show(view: view, day: day);
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final activitiesTab = _tab == 0;
    final daysTab = _tab == 1;
    return Scaffold(
      appBar: daysTab ? AppBar(title: const Text('RunningMate')) : null,
      // Without an app bar nothing else says how the status bar has to look.
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.of(context).brightness == Brightness.light
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([widget.health, widget.mac]),
            builder: (context, _) {
              // Here, and not with the list: this also runs while the other tab is shown.
              _dropEmptyDay();
              final days = widget.health.days;
              final error = widget.health.error;
              if (daysTab && days == null && error == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return RefreshIndicator(
                onRefresh: activitiesTab || daysTab
                    ? widget.health.refresh
                    : widget.mac.readAndSync,
                child: ListView(
                  key: PageStorageKey(_tab),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: activitiesTab
                      ? _activities(texts)
                      : !daysTab
                      ? [
                          _page(
                            ConnectionsCards(
                              health: widget.health,
                              mac: widget.mac,
                            ),
                            top: AppSpacing.betweenRows,
                          ),
                          const SizedBox(height: 20),
                        ]
                      : [
                          if (error != null) ReadError(error),
                          if (days != null) ..._days(texts, days),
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
      ),
    );
  }

  Widget _page(
    Widget child, {
    Key? key,
    double top = AppSpacing.betweenCards,
  }) => Padding(
    key: key,
    padding: EdgeInsets.fromLTRB(AppSpacing.page, top, AppSpacing.page, 0),
    child: child,
  );

  List<Widget> _activities(Texts texts) {
    final health = widget.health;
    final error = health.error;
    return [
      _page(
        ActivitiesHeader(
          readAt: health.readAt,
          now: health.now,
          action: _readAgainButton(texts),
        ),
        top: AppSpacing.betweenRows,
      ),
      // Also without a first read or an error, so that what follows keeps its place in the list, and
      // its state.
      switch (health.firstRead) {
        (:final from, :final share) => _page(_FirstRead(from, share)),
        null => const SizedBox.shrink(),
      },
      error == null ? const SizedBox.shrink() : ReadError(error),
      _page(
        SegmentedSwitch(
          segments: [
            (PeriodKind.day, texts.dayPeriod),
            (PeriodKind.week, texts.weekPeriod),
            (PeriodKind.month, texts.monthPeriod),
          ],
          selected: health.view,
          onChanged: _showView,
        ),
      ),
      ...health.view == PeriodKind.day ? _oneDay(texts) : _weekOrMonth(texts),
    ];
  }

  /// Instead of the activities until they are read; nothing if they cannot be.
  List<Widget> get _reading => [
    if (widget.health.error == null)
      _page(const Center(child: CircularProgressIndicator())),
  ];

  List<Widget> _weekOrMonth(Texts texts) {
    final health = widget.health;
    final found = health.activities;
    final day = _day;
    final newCount = found?.newCount(_newIds) ?? 0;
    void pick(DateTime tapped) =>
        setState(() => _day = tapped == day ? null : tapped);

    void previous() => health.turn(-1);
    final next = health.isCurrent ? null : () => health.turn(1);
    return [
      _page(
        health.view == PeriodKind.week
            ? WeekChart(
                week: health.period,
                activities: found,
                today: health.now(),
                selected: day,
                newActivities: _newIds,
                onDayTapped: pick,
                onPrevious: previous,
                onNext: next,
              )
            : MonthCalendar(
                month: health.period,
                activities: found,
                today: health.now(),
                selected: day,
                newActivities: _newIds,
                onDayTapped: pick,
                onPrevious: previous,
                onNext: next,
              ),
      ),
      if (found == null)
        ..._reading
      else if (found.activities.isEmpty)
        NothingFound(texts.noWorkouts)
      else ...[
        _page(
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
        for (final activity in (day == null ? found : found.on(day)).activities)
          _page(_tile(activity), top: AppSpacing.betweenRows),
        const SizedBox(height: 20),
      ],
    ];
  }

  /// The calendar strip, the timeline of the picked day and its activities.
  List<Widget> _oneDay(Texts texts) {
    final health = widget.health;
    final day = health.date;
    final ofDay = health.activities;
    final week = health.activitiesIn(Period.week(day));
    final today = dayOf(health.now());
    return [
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.betweenCards),
        child: CalendarStrip(
          selected: day,
          shownWeek: day,
          today: today,
          activitiesOn: (other) =>
              health.activitiesIn(Period.day(other))?.activities.length,
          onSelected: (other) => health.show(day: other),
          // Paging picks the same weekday, so that what is below belongs to the week shown.
          onWeekShown: (monday) => health.show(
            day: DateTime(
              monday.year,
              monday.month,
              monday.day + health.date.weekday - DateTime.monday,
            ),
          ),
        ),
      ),
      if (ofDay == null)
        ..._reading
      // Without anything in the whole week, access can be what is missing.
      else if (week != null && week.activities.isEmpty)
        NothingFound(texts.noWorkouts)
      else if (ofDay.activities.isEmpty)
        _page(const NoActivity())
      else ...[
        _page(DayTimeline(ofDay, today: today)),
        for (final activity in ofDay.activities)
          _page(
            _tile(
              activity,
              timeOnly: true,
              preview: RoutePreview(
                activity,
                health: health,
                reads: health.reads,
              ),
            ),
            // The card keeps its route when another one comes before it.
            key: ValueKey(activity.id),
          ),
        const SizedBox(height: 20),
      ],
    ];
  }

  Widget _tile(Workout activity, {bool timeOnly = false, Widget? preview}) =>
      WorkoutTile(
        activity,
        health: widget.health,
        mac: widget.mac,
        isNew: _newIds.contains(activity.id),
        timeOnly: timeOnly,
        preview: preview,
      );

  List<Widget> _days(Texts texts, List<DailyValues> days) =>
      days.every((day) => day.isEmpty)
      ? [NothingFound(texts.noDailyValues)]
      : [for (final day in days) DayCard(day)];
}

/// How far the first read of all activities is.
class _FirstRead extends StatelessWidget {
  const _FirstRead(this.from, this.share);

  /// From this day on, they are stored.
  final DateTime from;
  final double share;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(texts.firstRead(from), style: theme.textTheme.bodySmall),
          LinearProgressIndicator(
            value: share,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            color: colors.primary,
            backgroundColor: colors.surface,
          ),
        ],
      ),
    );
  }
}
