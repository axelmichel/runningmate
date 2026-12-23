import 'package:flutter/material.dart';

import '../health/model.dart';
import '../texts.dart';
import 'value_row.dart';

/// The values of one day; "–" where Apple Health has none.
class DayCard extends StatelessWidget {
  const DayCard(this.values, {super.key});

  final DailyValues values;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    Widget row<T extends Object>(
      HealthKind kind,
      T? value,
      String Function(T) format,
    ) => ValueRow(texts.kindName(kind), value == null ? '–' : format(value));
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              texts.day(values.day),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            row(
              HealthKind.restingHeartRate,
              values.restingHeartRate,
              texts.bpm,
            ),
            row(HealthKind.hrv, values.hrvMs, texts.milliseconds),
            row(HealthKind.sleep, values.sleep, texts.hoursAndMinutes),
            row(HealthKind.weight, values.weightKg, texts.kilograms),
            row(
              HealthKind.vo2max,
              values.vo2max,
              (value) => texts.number(value, decimals: 1),
            ),
            row(HealthKind.steps, values.steps, texts.number),
          ],
        ),
      ),
    );
  }
}
