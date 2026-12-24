import 'dart:math';

import 'package:flutter/material.dart';

import '../health/health_reader.dart';
import '../health/health_source.dart';
import '../health/model.dart';
import '../texts.dart';
import '../theme/screen_title.dart';
import 'heart_rate_chart.dart';
import 'messages.dart';
import 'value_row.dart';

/// The details of one workout; route and heart rate are read when the screen opens.
class WorkoutScreen extends StatefulWidget {
  const WorkoutScreen(this.workout, {super.key, required this.source});

  /// Without route and heart rate.
  final Workout workout;
  final HealthSource source;

  @override
  State<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends State<WorkoutScreen> {
  Workout? _details;
  Object? _error;

  /// Counts the reads: pulling down can start one while another still runs.
  int _reads = 0;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final read = ++_reads;
    // Only the newest read says what is shown.
    bool outdated() => !mounted || read != _reads;
    try {
      final details = await readDetails(widget.source, widget.workout);
      if (outdated()) return;
      setState(() {
        _details = details;
        _error = null;
      });
    } on Exception catch (error) {
      if (!outdated()) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final workout = widget.workout;
    final distance = workout.distanceMeters;
    final energy = workout.energyKcal;
    final details = _details;
    final error = _error;
    return Scaffold(
      appBar: AppBar(title: ScreenTitle(texts.sport(workout.sport))),
      body: RefreshIndicator(
        onRefresh: _read,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ValueRow(texts.start, texts.dateTime(workout.start)),
            ValueRow(texts.end, texts.dateTime(workout.end)),
            if (distance != null)
              ValueRow(texts.distance, texts.kilometers(distance)),
            ValueRow(texts.duration, texts.clock(workout.duration)),
            if (energy != null)
              ValueRow(texts.energy, texts.kilocalories(energy)),
            ValueRow(texts.source, workout.sourceName),
            if (error != null) ReadError(error),
            if (details != null)
              ..._detailRows(context, details)
            else if (error == null)
              const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
  }

  List<Widget> _detailRows(BuildContext context, Workout workout) {
    final texts = Texts.of(context);
    final beats = [for (final point in workout.heartRate) point.bpm];
    final heartRateSource = workout.heartRateSource;
    return [
      ValueRow(
        texts.route,
        workout.hasRoute
            ? texts.routePoints(workout.route.length)
            : texts.noRoute,
      ),
      const SizedBox(height: 16),
      Text(texts.heartRate, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      if (beats.isEmpty)
        Text(texts.noHeartRate)
      else ...[
        HeartRateChart(workout),
        const SizedBox(height: 8),
        ValueRow(
          texts.averageHeartRate,
          texts.bpm(beats.reduce((a, b) => a + b) / beats.length),
        ),
        ValueRow(texts.maximumHeartRate, texts.bpm(beats.reduce(max))),
        if (heartRateSource != null) Text(texts.heartRateFrom(heartRateSource)),
      ],
    ];
  }
}
