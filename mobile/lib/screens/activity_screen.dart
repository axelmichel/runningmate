import 'dart:async';

import 'package:flutter/material.dart';

import '../health/health_reader.dart';
import '../health/health_source.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/screen_title.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import '../widgets/segmented_switch.dart';
import '../widgets/sport_icon.dart';
import '../widgets/without_function.dart';
import 'activity_values.dart';
import 'calendar_strip.dart';
import 'heart_rate_chart.dart';
import 'messages.dart';
import 'route_map.dart';
import 'synced_with.dart';

/// The details of an activity, and of those of any other day picked in the calendar strip. Route
/// and heart rate are read when an activity is shown.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen(
    this.activity, {
    super.key,
    required this.source,
    required this.now,
  });

  /// Shown first; without route and heart rate.
  final Workout activity;
  final HealthSource source;
  final DateTime Function() now;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  late DateTime _day = dayOf(widget.activity.start);

  /// The activity picked on [_day]; null for its first one.
  late String? _picked = widget.activity.id;

  /// The Monday of the week in the calendar strip, which can be another than that of [_day].
  late DateTime _shownWeek = _weekOf(_day);

  /// The activities read so far, by the Monday of their week.
  final _weeks = <DateTime, _Read<PeriodActivities>>{};

  /// The activity with route and heart rate, and the id it was read for.
  var _details = _Read<Workout>();
  String? _detailsId;

  late final AppLifecycleListener _lifecycle;

  static DateTime _weekOf(DateTime day) => Period.week(day).start;

  @override
  void initState() {
    super.initState();
    unawaited(_readWeek(_shownWeek));
    unawaited(_readDetails());
    // Back from the background, e.g. from the next activity.
    _lifecycle = AppLifecycleListener(onShow: _refresh);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// The activities of [_day], oldest first; null while they are not known.
  List<Workout>? get _activities {
    final week = _weeks[_weekOf(_day)]?.value;
    if (week != null) {
      final ofDay = PeriodActivities(Period.day(_day), week.activities);
      return ofDay.activities.reversed.toList();
    }
    return dayOf(widget.activity.start) == _day ? [widget.activity] : null;
  }

  Workout? get _activity {
    final activities = _activities ?? const [];
    for (final activity in activities) {
      if (activity.id == _picked) return activity;
    }
    return activities.firstOrNull;
  }

  Future<void> _readWeek(DateTime monday) async {
    await _weeks
        .putIfAbsent(monday, _Read.new)
        .run(() => readPeriod(widget.source, Period.week(monday)));
    if (!mounted) return;
    setState(() {});
    // Which activity is shown can have become known, or have changed, only now.
    unawaited(_readDetails());
  }

  /// Reads the details of the activity shown, unless they were read or are being read already. A
  /// failed read is tried again.
  Future<void> _readDetails({bool again = false}) async {
    final activity = _activity;
    if (activity?.id != _detailsId) {
      _detailsId = activity?.id;
      _details = _Read();
    } else if (!again && _details.error == null) {
      return;
    }
    if (activity == null) return;
    await _details.run(() => readDetails(widget.source, activity));
    if (mounted) setState(() {});
  }

  Future<void> _refresh() async {
    await Future.wait({_shownWeek, _weekOf(_day)}.map(_readWeek));
    if (mounted) await _readDetails(again: true);
  }

  /// Reads the week also when it was read before: it can have changed or failed since.
  void _showWeek(DateTime monday) {
    setState(() => _shownWeek = monday);
    unawaited(_readWeek(monday));
  }

  void _pick(DateTime day, String? activity) {
    setState(() {
      _day = day;
      _picked = activity;
    });
    unawaited(_readDetails());
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final today = dayOf(widget.now());
    final opened = dayOf(widget.activity.start);
    final activities = _activities;
    final activity = _activity;
    final error =
        _weeks[_shownWeek]?.error ??
        _weeks[_weekOf(_day)]?.error ??
        _details.error;
    Widget padded(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: child,
    );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        // Also with something scrolled under it.
        backgroundColor: colors.background,
        titleSpacing: AppSpacing.page,
        title: Row(
          spacing: 12,
          children: [
            IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () => Navigator.of(context).maybePop(),
              style: IconButton.styleFrom(
                fixedSize: const Size.square(AppSpacing.tapTarget),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: colors.card,
                side: BorderSide(color: colors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
              ),
              icon: LineIcon(
                LineIcons.chevronLeft,
                size: 20,
                color: colors.text,
              ),
            ),
            Flexible(
              child: DefaultTextStyle.merge(
                style: theme.textTheme.titleSmall,
                child: ScreenTitle(
                  texts.month(_shownWeek == _weekOf(_day) ? _day : _shownWeek),
                ),
              ),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 8, bottom: 32),
          children: [
            CalendarStrip(
              selected: _day,
              shownWeek: _shownWeek,
              // The opened activity can be later than the clock of the iPhone says.
              today: opened.isAfter(today) ? opened : today,
              activitiesOn: (day) => switch (_weeks[_weekOf(day)]?.value) {
                final week? => PeriodActivities(
                  Period.day(day),
                  week.activities,
                ).activities.length,
                null => null,
              },
              onSelected: (day) {
                if (day != _day) _pick(day, null);
              },
              onWeekShown: _showWeek,
            ),
            const SizedBox(height: AppSpacing.betweenCards),
            // Has its own margin.
            if (error != null) ReadError(error),
            if (activity != null)
              padded(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.betweenCards,
                  children: [
                    if (activities!.length > 1)
                      SegmentedSwitch(
                        quiet: true,
                        columns: 2,
                        segments: [
                          for (final other in activities)
                            (other.id, texts.activityName(other)),
                        ],
                        selected: activity.id,
                        onChanged: (id) => _pick(_day, id),
                      ),
                    ..._content(context, activity, reading: error == null),
                  ],
                ),
              )
            else if (activities != null)
              padded(const _NoActivity())
            else if (error == null)
              const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    Workout activity, {
    required bool reading,
  }) {
    final texts = Texts.of(context);
    final details = _details.value;
    return [
      _Title(activity),
      ActivityValues(details ?? activity),
      if (details != null && (details.hasRoute || details.hasHeartRate))
        const _AnalysisRow(),
      if (details != null)
        details.hasRoute
            ? AppCard(
                padding: EdgeInsets.zero,
                child: Stack(
                  children: [
                    RouteMap(
                      details.route,
                      coveredBelow: _OpenMap.height + _OpenMap.inset,
                    ),
                    const Positioned(
                      right: _OpenMap.inset,
                      bottom: _OpenMap.inset,
                      child: _OpenMap(),
                    ),
                  ],
                ),
              )
            : _Missing(texts.noRoute)
      else if (reading)
        const Center(child: CircularProgressIndicator()),
      SyncedWith(activity.sourceName),
      if (details != null)
        details.hasHeartRate
            ? AppCard(
                padding: const EdgeInsets.all(16),
                child: HeartRateChart(details),
              )
            : _Missing(texts.noHeartRate),
    ];
  }
}

/// What was last read. Reads can overlap, for example after pulling down: only the newest one says
/// what is shown. A failed one keeps the value read before.
class _Read<T extends Object> {
  int _reads = 0;
  T? value;
  Exception? error;

  Future<void> run(Future<T> Function() read) async {
    final number = ++_reads;
    try {
      final result = await read();
      if (number != _reads) return;
      value = result;
      error = null;
    } on Exception catch (failure) {
      if (number == _reads) error = failure;
    }
  }
}

/// The sport with its icon, and when the activity started.
class _Title extends StatelessWidget {
  const _Title(this.activity);

  final Workout activity;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context).textTheme;
    return Row(
      spacing: 12,
      children: [
        SportIcon(activity.sport, large: true),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  texts.sport(activity.sport),
                  style: theme.headlineSmall,
                ),
              ),
              Text(
                texts.dayAndTime(activity.start),
                style: theme.bodySmall!.copyWith(fontSize: 14),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Leads to the analysis once there is one.
class _AnalysisRow extends StatelessWidget {
  const _AnalysisRow();

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return WithoutFunction(
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        child: Row(
          spacing: 12,
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(13),
              ),
              child: LineIcon(LineIcons.chart, size: 22, color: colors.primary),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 1,
                children: [
                  Text(texts.analysis, style: theme.textTheme.titleSmall),
                  Text(texts.analysisParts, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            LineIcon(LineIcons.chevronRight, size: 20, color: colors.textMuted),
          ],
        ),
      ),
    );
  }
}

/// Leads to the map once there is one.
class _OpenMap extends StatelessWidget {
  const _OpenMap();

  static const height = 34.0;

  /// From the edges of the map.
  static const inset = 10.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return WithoutFunction(
      // Grows only a little with the text size, as its height is fixed.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: colors.card,
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              LineIcon(LineIcons.expand, size: 15, color: colors.text),
              Text(
                Texts.of(context).openMap,
                style: theme.textTheme.bodyMedium!.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Says that the activity has no route or no heart rate.
class _Missing extends StatelessWidget {
  const _Missing(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      AppCard(child: Text(text, style: Theme.of(context).textTheme.bodySmall));
}

/// Instead of the details on a day without activity.
class _NoActivity extends StatelessWidget {
  const _NoActivity();

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context).textTheme;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Text(
            texts.noActivity,
            style: theme.titleMedium,
            textAlign: TextAlign.center,
          ),
          Text(
            texts.noActivityThatDay,
            style: theme.bodySmall!.copyWith(fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
