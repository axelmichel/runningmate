import 'dart:async';

import 'package:flutter/material.dart';

import '../health/course.dart';
import '../health/health_controller.dart';
import '../health/latest_read.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../health/recording.dart';
import '../mac/mac_controller.dart';
import '../providers/provider_controller.dart';
import '../map/map_controller.dart';
import '../profile/profile_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/screen_title.dart';
import '../theme/theme.dart';
import '../training/training.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import '../widgets/sport_icon.dart';
import 'activity_values.dart';
import 'analysis_screen.dart';
import 'calendar_strip.dart';
import 'caption_sheet.dart';
import 'effect_card.dart';
import 'gear_choice.dart';
import 'goal_cards.dart';
import 'goals_screen.dart';
import 'heart_rate_chart.dart';
import 'map_preview.dart';
import 'map_screen.dart';
import 'messages.dart';
import 'no_activity.dart';
import 'score_sheet.dart';
import 'segment_screen.dart';
import 'segments_card.dart';
import 'session_screen.dart';
import 'synced_with.dart';
import 'training_card.dart';

/// The details of an activity, and of those of any other day picked in the calendar strip. Route
/// and heart rate are read when an activity is shown.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen(
    this.activity, {
    super.key,
    required this.health,
    required this.mac,
    required this.providers,
    required this.profile,
    required this.map,
  });

  static Future<void> open(
    BuildContext context,
    Workout activity, {
    required MacController mac,
    required ProviderController providers,
    required ProfileController profile,
    required MapController map,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ActivityScreen(
        activity,
        health: mac.health,
        mac: mac,
        providers: providers,
        profile: profile,
        map: map,
      ),
    ),
  );

  /// Shown first; without route and heart rate.
  final Workout activity;
  final HealthController health;
  final MacController mac;
  final ProviderController providers;
  final ProfileController profile;
  final MapController map;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  late DateTime _day = dayOf(widget.activity.start);

  /// The activity picked on [_day]; null for its first one.
  late String? _picked = widget.activity.id;

  /// The Monday of the week in the calendar strip, which can be another than that of [_day].
  late DateTime _shownWeek = _weekOf(_day);

  /// The activity with route and heart rate, the id it was read for, and after which read of
  /// Apple Health.
  var _details = LatestRead<Workout>();
  String? _detailsId;
  int? _detailsAfter;

  /// The curves of [_details] and what else its analysis needs, found only once for each read;
  /// null without any curve.
  ({Course course, Recording recording})? _analysis;

  static DateTime _weekOf(DateTime day) => Period.week(day).start;

  @override
  void initState() {
    super.initState();
    widget.health.addListener(_update);
    // For its goals, gear and segments.
    widget.mac.addListener(_update);
    unawaited(_readDetails());
  }

  @override
  void dispose() {
    widget.health.removeListener(_update);
    widget.mac.removeListener(_update);
    super.dispose();
  }

  /// The activities of [_day], oldest first; null while they are not known.
  List<Workout>? get _activities {
    final ofDay = widget.health.activitiesIn(Period.day(_day));
    if (ofDay != null) return ofDay.activities.reversed.toList();
    return dayOf(widget.activity.start) == _day ? [widget.activity] : null;
  }

  /// The training of a day.
  List<SessionStatus> _sessionsOn(DateTime day) =>
      widget.mac.training.sessionsIn(Period.day(day), widget.health.now());

  Workout? get _activity {
    final activities = _activities ?? const [];
    for (final activity in activities) {
      if (activity.id == _picked) return activity;
    }
    return activities.firstOrNull;
  }

  void _update() {
    setState(() {});
    // Which activity is shown can have become known, or have changed, only now.
    unawaited(_readDetails());
  }

  /// Reads the details of the activity shown, and looks again for what is missing of them after
  /// each read of Apple Health.
  Future<void> _readDetails() async {
    final activity = _activity;
    final reads = widget.health.reads;
    if (activity?.id != _detailsId) {
      _detailsId = activity?.id;
      _details = LatestRead();
      _analysis = null;
    } else if (reads == _detailsAfter) {
      return;
    }
    _detailsAfter = reads;
    if (activity == null) return;
    final details = _details;
    await details.run(() => widget.health.details(activity));
    // Another activity can have been picked meanwhile.
    if (!mounted || details != _details) return;
    final read = details.value;
    setState(
      () => _analysis = switch (read) {
        null => null,
        final read => switch (Course.of(read)) {
          null => null,
          final course => (course: course, recording: Recording.of(read)),
        },
      },
    );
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
    final today = dayOf(widget.health.now());
    final opened = dayOf(widget.activity.start);
    final activities = _activities;
    final activity = _activity;
    final error = widget.health.error ?? _details.error;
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
            const AppBackButton(),
            Flexible(
              child: DefaultTextStyle.merge(
                style: theme.textTheme.titleSmall,
                child: ScreenTitle(
                  texts.monthTitle(
                    _shownWeek == _weekOf(_day) ? _day : _shownWeek,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: widget.health.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 8, bottom: 32),
          children: [
            CalendarStrip(
              selected: _day,
              shownWeek: _shownWeek,
              // The opened activity can be later than the clock of the iPhone says.
              today: opened.isAfter(today) ? opened : today,
              activitiesOn: (day) => widget.health
                  .activitiesIn(Period.day(day))
                  ?.activities
                  .length,
              sessionsOn: _sessionsOn,
              onSelected: (day) {
                if (day != _day) _pick(day, null);
              },
              onWeekShown: (monday) => setState(() => _shownWeek = monday),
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
                      _ActivitySwitch(
                        activities,
                        shown: activities.indexWhere(
                          (other) => other.id == activity.id,
                        ),
                        onPicked: (id) => _pick(_day, id),
                      ),
                    ..._content(
                      context,
                      activity,
                      reading: _details.error == null,
                    ),
                  ],
                ),
              )
            else if (activities != null)
              padded(
                _sessionsOn(_day).isEmpty
                    ? const NoActivity()
                    : TrainingCard(
                        _sessionsOn(_day),
                        zoneTwo: widget.mac.training.zoneTwo,
                        onOpen: _openSession,
                      ),
              )
            else if (error == null)
              const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
  }

  void _openSession(SessionStatus session) =>
      SessionScreen.open(context, widget.mac, session);

  void _openMap(Workout details) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MapScreen(
        details,
        _analysis?.course,
        map: widget.map,
        passes: widget.mac.segments.passesIn(details),
      ),
    ),
  );

  List<Widget> _content(
    BuildContext context,
    Workout activity, {
    required bool reading,
  }) {
    final texts = Texts.of(context);
    final details = _details.value;
    final passes = widget.mac.segments.passesIn(activity);
    return [
      _Title(
        activity,
        onEdit: () => CaptionSheet.open(context, activity, widget.mac),
      ),
      if (activity.caption[CaptionPart.comment] case final description?)
        Text(description, style: Theme.of(context).textTheme.bodyMedium),
      ActivityValues(details ?? activity),
      if (widget.mac.goals.stars(widget.health.now())[activity.id]
          case final goals?)
        ReachedGoals.by(
          activity.sport,
          goals,
          onTap: (context) => GoalsScreen.open(context, widget.mac),
        ),
      if ((details, _analysis) case (
        final details?,
        (:final course, :final recording),
      ))
        _AnalysisRow(
          recording,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AnalysisScreen(
                details,
                course,
                recording,
                health: widget.health,
                profile: widget.profile,
                mac: widget.mac,
              ),
            ),
          ),
        ),
      if (widget.mac.training.sessionOf(activity.id, widget.health.now())
          case final session?)
        TrainingCard(
          [session],
          zoneTwo: widget.mac.training.zoneTwo,
          onOpen: _openSession,
        ),
      if (details != null)
        details.hasRoute
            ? AppCard(
                padding: EdgeInsets.zero,
                child: GestureDetector(
                  // The button says so to VoiceOver.
                  excludeFromSemantics: true,
                  onTap: () => _openMap(details),
                  child: MapPreview(
                    details.id,
                    details.route,
                    key: ValueKey(details.id),
                    map: widget.map,
                    passes: passes,
                    button: _OpenMap(() => _openMap(details)),
                  ),
                ),
              )
            : _Missing(texts.noRoute)
      else if (reading)
        const Center(child: CircularProgressIndicator()),
      if (passes.isNotEmpty)
        SegmentsCard(
          passes,
          onOpen: (segment) => SegmentScreen.open(
            context,
            segment,
            mac: widget.mac,
            providers: widget.providers,
            profile: widget.profile,
            map: widget.map,
          ),
        ),
      if (widget.mac.gear.isAskedFor(activity))
        GearRow(activity, gear: widget.mac.gear),
      SyncedWith(
        activity,
        mac: widget.mac,
        providers: widget.providers,
        now: widget.health.now,
      ),
      if (details != null)
        details.hasHeartRate
            ? AppCard(
                padding: const EdgeInsets.all(16),
                child: HeartRateChart(details),
              )
            : _Missing(texts.noHeartRate),
      // Else it is in the analysis. Without any curve there is no heart rate and so no calculated
      // score.
      if (details != null && _analysis == null)
        EffectCard(
          null,
          calculatedScore: null,
          correctedScore: activity.correctedScore,
          onCorrect: () => ScoreSheet.open(
            context,
            activity,
            widget.mac,
            calculated: null,
            corrected: activity.correctedScore,
          ),
          vo2max: null,
          fromSplits: false,
        ),
    ];
  }
}

/// Steps through the activities of a day, in one line: the one shown and its position between the
/// arrows to the one before and after it.
class _ActivitySwitch extends StatelessWidget {
  const _ActivitySwitch(
    this.activities, {
    required this.shown,
    required this.onPicked,
  });

  final List<Workout> activities;

  /// Which of [activities] is shown.
  final int shown;
  final ValueChanged<String> onPicked;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final name = texts.activityName(activities[shown]);
    final position = shown + 1;
    final style = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: colors.text,
    );
    Widget step(LineIcons icon, String label, int to) {
      final isThere = to >= 0 && to < activities.length;
      return IconButton(
        tooltip: label,
        onPressed: isThere ? () => onPicked(activities[to].id) : null,
        // As high as the other switches.
        style: IconButton.styleFrom(
          fixedSize: const Size.square(AppSpacing.tapTarget),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: LineIcon(
          icon,
          size: 20,
          color: isThere ? colors.text : colors.text.withValues(alpha: 0.35),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.segmentedOuter),
      ),
      child: Row(
        children: [
          step(LineIcons.chevronLeft, texts.previousActivity, shown - 1),
          Expanded(
            child: Semantics(
              container: true,
              label: '$name, ${texts.positionOf(position, activities.length)}',
              excludeSemantics: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Only the name is cut; the position stays.
                  Flexible(
                    child: Text(
                      name,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                  Text(' · $position/${activities.length}', style: style),
                ],
              ),
            ),
          ),
          step(LineIcons.chevronRight, texts.nextActivity, shown + 1),
        ],
      ),
    );
  }
}

/// What the activity is called, with the icon of its sport, and when it started.
class _Title extends StatelessWidget {
  const _Title(this.activity, {required this.onEdit});

  final Workout activity;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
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
                  texts.titleOf(activity),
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
        IconButton(
          tooltip: texts.editTitleAndDescription,
          onPressed: onEdit,
          style: IconButton.styleFrom(
            fixedSize: const Size.square(AppSpacing.tapTarget),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: LineIcon(LineIcons.pencil, size: 20, color: colors.textMuted),
        ),
      ],
    );
  }
}

/// Leads to the analysis and says what it has.
class _AnalysisRow extends StatelessWidget {
  const _AnalysisRow(this.recording, {required this.onTap});

  final Recording recording;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return MergeSemantics(
      child: AppCard(
        onTap: onTap,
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
                  Text(
                    texts.analysisParts(recording),
                    style: theme.textTheme.bodySmall,
                  ),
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

/// Leads to the map.
class _OpenMap extends StatelessWidget implements PreferredSizeWidget {
  const _OpenMap(this.onTap);

  final VoidCallback onTap;

  static const _height = 34.0;

  @override
  Size get preferredSize => const Size.fromHeight(_height);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return MergeSemantics(
      child: Semantics(
        button: true,
        // Grows only a little with the text size, as its height is fixed.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Material(
            color: colors.card,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: colors.border),
              borderRadius: BorderRadius.circular(11),
            ),
            child: InkWell(
              onTap: onTap,
              child: Container(
                height: _height,
                padding: const EdgeInsets.symmetric(horizontal: 13),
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
