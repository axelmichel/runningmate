import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../goals/goals.dart';
import '../health/health_controller.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../mac/mac_controller.dart';
import '../map/map_controller.dart';
import '../profile/profile_controller.dart';
import '../providers/provider_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../training/training.dart';
import '../widgets/app_tab_bar.dart';
import '../widgets/line_icon.dart';
import '../widgets/segmented_switch.dart';
import 'calendar_strip.dart';
import 'connections_cards.dart';
import 'daily_values_view.dart';
import 'day_timeline.dart';
import 'first_read_card.dart';
import 'goal_cards.dart';
import 'goals_screen.dart';
import 'messages.dart';
import 'month_calendar.dart';
import 'more_view.dart';
import 'no_activity.dart';
import 'route_preview.dart';
import 'session_screen.dart';
import 'tab_header.dart';
import 'training_parts.dart';
import 'training_screen.dart';
import 'week_chart.dart';
import 'workout_tile.dart';

/// The tabs, in the order of the bar.
enum _Tab { activities, dailyValues, connections, more }

/// Start screen: the activities of a day, a week or a month and, on further tabs, the daily values,
/// the connections and more.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.health,
    required this.mac,
    required this.profile,
    required this.map,
    required this.providers,
  });

  final HealthController health;
  final MacController mac;
  final ProfileController profile;
  final MapController map;
  final ProviderController providers;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  _Tab _tab = _Tab.activities;

  /// The tabs shown so far. They stay, so that each keeps its position.
  final Set<_Tab> _opened = {_Tab.activities};

  /// Takes the scrolling of the hidden tabs, as a tap on the status bar is for the shown one only.
  final _hiddenScrolling = ScrollController();

  @override
  void dispose() {
    _hiddenScrolling.dispose();
    super.dispose();
  }

  /// The ids of the activities to mark as new.
  Set<String> get _newIds => widget.health.newIds;

  /// The goals each activity reached, by its id.
  Map<String, List<Goal>> _stars = const {};

  /// The training of [period].
  List<SessionStatus> _sessionsIn(Period period) =>
      widget.mac.training.sessionsIn(period, widget.health.now());

  /// The day the list is filtered by.
  DateTime? _day;

  /// The kind of daily value the month shows.
  HealthKind _kind = HealthKind.steps;

  /// While the button beside the title reads Apple Health again.
  bool _readingAgain = false;

  /// Reads Apple Health again, exchanges activities with the providers and the paired Mac and says how
  /// it went.
  Future<void> _readAgain() async {
    setState(() => _readingAgain = true);
    final messenger = ScaffoldMessenger.of(context);
    final texts = Texts.of(context);
    final paired = widget.mac.isPaired;
    final ofValues = _tab == _Tab.dailyValues;
    final outcome = await widget.mac.readAndSync();
    if (!mounted) return;
    setState(() => _readingAgain = false);
    final health = widget.health;
    final updated = ofValues
        ? texts.valuesUpdated
        : switch (health.activities) {
            final found? => texts.updated(found.activities.length),
            null => null,
          };
    // It goes on when the iPhone is unlocked.
    if (health.isWaiting) return;
    final message = texts.withProviders(
      outcome != null
          ? texts.syncOutcome(outcome)
          : paired
          ? null
          : health.error == null
          ? updated
          : texts.readFailed,
      [
        for (final provider in widget.providers.failing)
          (provider.name, widget.providers.stateOf(provider).problem!),
      ],
    );
    if (message == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _readAgainButton(Texts texts) {
    final primary = Theme.of(context).extension<AppColors>()!.primary;
    return IconButton(
      tooltip: widget.mac.isPaired || widget.providers.hasConnected
          ? texts.syncNow
          : texts.readAgain,
      onPressed: _readingAgain ? null : _readAgain,
      icon: _readingAgain
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: primary),
            )
          : LineIcon(LineIcons.refresh, size: 20, color: primary),
    );
  }

  /// Forgets the picked day once the week or month on the screen has no activities or training on
  /// it: they were deleted, or another one is shown. It does not come back with them.
  void _dropEmptyDay() {
    final day = _day;
    if (day == null) return;
    final health = widget.health;
    if (!health.period.contains(day) ||
        _sessionsIn(Period.day(day)).isEmpty &&
            health.activities?.on(day).activities.isNotEmpty != true) {
      _day = null;
    }
  }

  /// Switches to the day, week or month of the picked day, or else of what is shown.
  void _showView(PeriodKind view) {
    final day = _day;
    setState(() => _day = null);
    widget.health.show(view: view, day: day, isPlanned: true);
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final scrolling = PrimaryScrollController.of(context);
    return Scaffold(
      // Without an app bar nothing else says how the status bar has to look.
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.of(context).brightness == Brightness.light
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([
              widget.health,
              widget.mac,
              widget.providers,
            ]),
            builder: (context, _) {
              // Here, and not with the list: this also runs while another tab is shown.
              _dropEmptyDay();
              return Stack(
                fit: StackFit.expand,
                children: [
                  for (final tab in _Tab.values)
                    if (_opened.contains(tab))
                      Offstage(
                        key: ValueKey(tab),
                        offstage: tab != _tab,
                        child: TickerMode(
                          enabled: tab == _tab,
                          child: PrimaryScrollController(
                            controller: tab == _tab
                                ? scrolling
                                : _hiddenScrolling,
                            child: _content(texts, tab),
                          ),
                        ),
                      ),
                ],
              );
            },
          ),
        ),
      ),
      bottomNavigationBar: AppTabBar(
        selected: _tab.index,
        onSelected: (index) => setState(() {
          _tab = _Tab.values[index];
          _opened.add(_tab);
        }),
        // In the order of [_Tab].
        tabs: [
          (LineIcons.activity, texts.workouts),
          (LineIcons.heartPulse, texts.dailyValues),
          (LineIcons.link, texts.connections),
          (LineIcons.more, texts.more),
        ],
      ),
    );
  }

  Widget _content(Texts texts, _Tab tab) => RefreshIndicator(
    onRefresh: switch (tab) {
      _Tab.activities || _Tab.dailyValues => widget.health.refresh,
      _Tab.connections || _Tab.more => widget.mac.readAndSync,
    },
    child: ListView(
      key: PageStorageKey(tab.index),
      physics: const AlwaysScrollableScrollPhysics(),
      children: switch (tab) {
        _Tab.activities => _activities(texts),
        _Tab.dailyValues => [
          _header(
            texts,
            texts.dailyValues,
            widget.health.history.readAt,
            texts.valuesReadAgo,
          ),
          const SizedBox(height: AppSpacing.betweenCards),
          DailyValuesView(
            health: widget.health,
            mac: widget.mac,
            kind: _kind,
            onKind: (kind) => setState(() => _kind = kind),
          ),
        ],
        _Tab.connections => [
          _page(
            ConnectionsCards(
              health: widget.health,
              mac: widget.mac,
              providers: widget.providers,
            ),
            top: AppSpacing.betweenRows,
          ),
          const SizedBox(height: 20),
        ],
        _Tab.more => [
          _page(
            MoreView(
              mac: widget.mac,
              providers: widget.providers,
              profile: widget.profile,
              map: widget.map,
            ),
            top: AppSpacing.betweenRows,
          ),
          const SizedBox(height: 20),
        ],
      },
    ),
  );

  Widget _page(
    Widget child, {
    Key? key,
    double top = AppSpacing.betweenCards,
  }) => Padding(
    key: key,
    padding: EdgeInsets.fromLTRB(AppSpacing.page, top, AppSpacing.page, 0),
    child: child,
  );

  Widget _header(
    Texts texts,
    String title,
    DateTime? readAt,
    String Function(DateTime readAt, DateTime now) readAgo,
  ) => _page(
    TabHeader(
      title: title,
      readAt: readAt,
      readAgo: readAgo,
      now: widget.health.now,
      action: _readAgainButton(texts),
    ),
    top: AppSpacing.betweenRows,
  );

  List<Widget> _activities(Texts texts) {
    final health = widget.health;
    _stars = widget.mac.goals.stars(health.now());
    final error = health.error;
    return [
      _header(texts, texts.workouts, health.readAt, texts.readAgo),
      // Also without a first read or an error, so that what follows keeps its place in the list, and
      // its state.
      switch (health.firstRead) {
        (:final from, :final share) => _page(
          FirstReadCard(texts.firstRead(from), share),
        ),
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

  /// The goals reached in the day, week or month on the screen.
  Widget get _reachedGoals {
    final health = widget.health;
    final card = ReachedGoals.inPeriod(
      health.view,
      health.period,
      widget.mac.goals.progress(health.now()),
      onTap: (context) => GoalsScreen.open(context, widget.mac),
    );
    return card.rows.isEmpty ? const SizedBox.shrink() : _page(card);
  }

  /// The [sessions] with a link to their plan; nothing without any.
  Widget _training(List<SessionStatus> sessions) => sessions.isEmpty
      ? const SizedBox.shrink()
      : _page(
          TrainingSection(
            sessions,
            onShowPlan: (session) =>
                TrainingScreen.open(context, widget.mac, plan: session.plan.id),
            onOpen: (session) =>
                SessionScreen.open(context, widget.mac, session),
          ),
        );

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
    final next = health.hasNext ? () => health.turn(1) : null;
    final sessions = _sessionsIn(health.period);
    final ofDay = day == null ? null : found?.on(day);
    return [
      _page(
        health.view == PeriodKind.week
            ? WeekChart(
                week: health.period,
                activities: found,
                today: health.now(),
                selected: day,
                newActivities: _newIds,
                sessions: sessions,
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
                sessions: sessions,
                onDayTapped: pick,
                onPrevious: previous,
                onNext: next,
              ),
      ),
      _reachedGoals,
      _training([
        if (day != null || health.view == PeriodKind.week)
          for (final session in sessions)
            if ((day == null || session.day == day) &&
                // In the month the sign of its run says enough.
                (health.view == PeriodKind.week || session.run == null))
              session,
      ]),
      if (found == null)
        ..._reading
      else if (found.activities.isEmpty && day == null)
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
                    : ofDay!.activities.isEmpty
                    ? texts.noActivityYet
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
        for (final activity in (ofDay ?? found).activities)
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
    final sessions = _sessionsIn(Period.day(day));
    return [
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.betweenCards),
        child: CalendarStrip(
          selected: day,
          shownWeek: day,
          today: today,
          activitiesOn: (other) =>
              health.activitiesIn(Period.day(other))?.activities.length,
          sessionsOn: (other) => _sessionsIn(Period.day(other)),
          onSelected: (other) => health.show(day: other, isPlanned: true),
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
      _reachedGoals,
      if (ofDay == null)
        ..._reading
      // Without anything in the whole week, access can be what is missing.
      else if (week != null && week.activities.isEmpty && !day.isAfter(today))
        NothingFound(texts.noWorkouts)
      else if (ofDay.activities.isEmpty) ...[
        if (sessions.isEmpty) _page(const NoActivity()),
      ] else ...[
        _page(DayTimeline(ofDay, today: today)),
        for (final activity in ofDay.activities)
          _page(
            _tile(
              activity,
              timeOnly: true,
              preview: RoutePreview(
                activity,
                health: health,
                map: widget.map,
                reads: health.reads,
              ),
            ),
            // The card keeps its route when another one comes before it.
            key: ValueKey(activity.id),
          ),
      ],
      _training(sessions),
      const SizedBox(height: 20),
    ];
  }

  Widget _tile(Workout activity, {bool timeOnly = false, Widget? preview}) =>
      WorkoutTile(
        activity,
        health: widget.health,
        mac: widget.mac,
        providers: widget.providers,
        profile: widget.profile,
        map: widget.map,
        isNew: _newIds.contains(activity.id),
        stars: _stars[activity.id] ?? const [],
        session: widget.mac.training.sessionOf(
          activity.id,
          widget.health.now(),
        ),
        timeOnly: timeOnly,
        preview: preview,
      );
}
