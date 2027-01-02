import 'dart:async';

import 'package:flutter/material.dart';

import '../health/course.dart';
import '../health/fitness.dart';
import '../health/health_controller.dart';
import '../health/health_source.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../health/recording.dart';
import '../health/summary_reader.dart';
import '../health/training_effect.dart';
import '../health/values.dart';
import '../mac/mac_controller.dart';
import '../profile/profile.dart';
import '../profile/profile_controller.dart';
import '../profile/training.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_back_button.dart';
import '../widgets/hint_card.dart';
import 'course_card.dart';
import 'effect_card.dart';
import 'first_read_card.dart';
import 'fitness_card.dart';
import 'messages.dart';
import 'score_sheet.dart';
import 'zones_card.dart';

/// The curves of an activity, its time in the heart rate zones, its training effect and the fitness
/// up to it. What is missing for them is said instead. The last two need the activities before it,
/// whose heart rate is read once.
class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen(
    this.activity,
    this.course,
    this.recording, {
    super.key,
    required this.health,
    required this.profile,
    required this.mac,
  });

  /// With route and heart rate, which [course] and [recording] were made from.
  final Workout activity;
  final Course course;
  final Recording recording;
  final HealthController health;
  final ProfileController profile;

  /// Keeps a correction of the effect score.
  final MacController mac;

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  /// With the activities of the last [historyDays], enough for the effect.
  Training? _recent;

  /// With all before, and the trend, which needs them.
  ({Training training, List<FitnessDay> trend})? _whole;

  /// How far the reading of the activities before is, while there is something to read.
  SummariesRead? _progress;
  Exception? _error;

  /// The newest of [_read], and after which change it began.
  int _run = 0;
  int? _changes;

  /// What of the profile the load of the activities depends on, as [_read] last took it.
  (int?, DateTime?, Object?)? _heart;

  (int?, DateTime?, Object?) get _heartNow {
    final profile = widget.profile.profile;
    return (profile.maximumHeartRate, profile.birthday, profile[Detail.sex]);
  }

  @override
  void initState() {
    super.initState();
    widget.health.addListener(_update);
    widget.profile.addListener(_update);
    unawaited(_read());
  }

  @override
  void dispose() {
    widget.health.removeListener(_update);
    widget.profile.removeListener(_update);
    super.dispose();
  }

  void _update() {
    setState(() {});
    // There can be other activities or heart rates, or what was missing before.
    if (widget.health.changes != _changes || _heartNow != _heart) {
      unawaited(_read());
    }
  }

  Future<void> _read() async {
    final run = ++_run;
    final health = widget.health;
    _changes = health.changes;
    _heart = _heartNow;
    bool isNewest() => mounted && run == _run;

    void showProgress(SummariesRead read) {
      if (isNewest()) setState(() => _progress = read);
    }

    /// Null if there is something newer.
    Future<(Training, List<PastActivity>)?> upToHere(DateTime? from) async {
      final past = await health.summaries(
        from: from,
        upTo: widget.activity.start,
        goOn: isNewest,
        onRead: showProgress,
      );
      return isNewest()
          ? (Training(widget.activity, widget.recording, past), past)
          : null;
    }

    try {
      final from = Training.firstOf(widget.activity);
      if (!health.hasActivitiesSince(from)) return;
      final recent = await upToHere(from);
      if (recent == null) return;
      setState(() => _recent = recent.$1);
      if (!health.hasActivitiesSince(null)) return;
      final whole = await upToHere(null);
      if (whole == null) return;
      final (training, past) = whole;
      final profile = widget.profile.profile;
      HeartRateBasis basis(Workout activity) =>
          basisFor(activity, profile, health.history);
      final peakEpocs = await health.peakEpocs(
        [for (final other in past) other.activity],
        basisOf: basis,
        goOn: isNewest,
        onRead: showProgress,
      );
      if (!isNewest()) return;
      setState(() {
        _whole = (
          training: training,
          trend: training.trend(basis(widget.activity), peakEpocs),
        );
        _progress = null;
        _error = null;
      });
    } on HealthLocked {
      // It goes on when the app is shown again.
      if (isNewest()) setState(() => _error = null);
    } on Exception catch (failure) {
      if (isNewest()) setState(() => _error = failure);
    }
  }

  /// The effect score the user gave the activity, as of the last change here or on the Mac.
  int? get _correctedScore =>
      (widget.health.allActivities
                  .where((activity) => activity.id == widget.activity.id)
                  .firstOrNull ??
              widget.activity)
          .correctedScore;

  /// The training effect with the effect score, which can be corrected without heart rate, too.
  Widget _effectCard(
    Training training,
    Profile profile,
    Vo2max? vo2max,
    double? resting,
  ) {
    final corrected = _correctedScore;
    final calculated = training.score(profile);
    return EffectCard(
      training.effect(profile, vo2max, resting: resting),
      calculatedScore: calculated,
      correctedScore: corrected,
      onCorrect: () => ScoreSheet.open(
        context,
        widget.activity,
        widget.mac,
        calculated: calculated,
        corrected: corrected,
      ),
      vo2max: vo2max,
      fromSplits: widget.recording.fromSplits,
    );
  }

  List<Widget> _content(Profile profile) {
    final texts = Texts.of(context);
    final activity = widget.activity;
    final recording = widget.recording;
    final health = widget.health;
    final zones = profile.zones;
    final recent = _recent;
    final whole = _whole;
    final measuredDay = Training.measuredDay(activity);
    final resting = health.history
        .latest(HealthKind.restingHeartRate, measuredDay)
        ?.value;
    final vo2max = recent?.vo2max(
      profile,
      measured: health.history.latest(HealthKind.vo2max, measuredDay),
      resting: resting,
    );
    return [
      CourseCard(widget.course, zones: zones),
      if (!recording.hasHeartRate)
        activity.hasHeartRate
            ? HintCard(
                title: texts.noHeartRateAlong,
                text: texts.heartRateNeededAlong,
              )
            : HintCard(title: texts.noHeartRate, text: texts.heartRateNeeded)
      else
        ZonesCard(
          recording,
          zones,
          average: heartRateRange(activity.heartRate)!.average,
        ),
      if (recent != null) _effectCard(recent, profile, vo2max, resting),
      if (whole == null)
        ?switch ((health.firstRead, _progress)) {
          _ when _failure != null => null,
          ((:final from, :final share), _) => FirstReadCard(
            texts.firstRead(from),
            share,
          ),
          (_, (:final from, :final share)) => FirstReadCard(
            texts.readingTraining(from),
            share,
          ),
          _ => const Center(child: CircularProgressIndicator()),
        }
      else if (whole.trend.isNotEmpty)
        FitnessCard(whole.training, whole.trend, today: dayOf(health.now())),
    ];
  }

  Exception? get _failure => widget.health.error ?? _error;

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
                        texts.shortTitleOf(widget.activity),
                        texts.shortDay(widget.activity.start),
                        texts.timeOfDay(widget.activity.start),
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
      body: RefreshIndicator(
        onRefresh: widget.health.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 8, bottom: 32),
          children: [
            // Has its own margin.
            if (_failure case final failure?) ReadError(failure),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: ListenableBuilder(
                listenable: widget.profile,
                builder: (context, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.betweenCards,
                  children: _content(widget.profile.profile),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
