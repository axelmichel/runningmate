import 'dart:math';

import '../health/health_controller.dart';
import '../health/health_reader.dart';
import '../health/period.dart';
import 'daily_store.dart';
import 'entry_sync.dart' show OnProgress;
import 'mac_link.dart';

/// So many days go in one request, so that little is lost if it is interrupted.
const _atOnce = 31;

/// Deletes the daily values on the Mac if the user wants that, and sends those it lacks as long as
/// [isOn]: at first the last year, or all from [stepsFrom] on if that is earlier, then the days that
/// changed since, and always the last [lateValueDays]. An app on the Mac that is too old for them is no
/// error; the [store] knows it then.
Future<void> exchangeDailyValues(
  HealthController health,
  DailyStore store,
  MacLink link, {
  required DateTime? stepsFrom,
  required bool Function() isOn,
  required OnProgress onProgress,
}) async {
  try {
    if ((await store.state()).isToDelete) {
      await link.deleteDailyValues();
      await store.setNoneThere(isTooOld: false);
    }
    final readAt = health.history.readAt;
    if (readAt == null) return;
    // The newest first: they are looked at most, and leave no gap if the others are still to come.
    final days = _toSend(health, await store.sent(), dayOf(readAt), stepsFrom);
    onProgress(0, days.length);
    for (var from = 0; from < days.length && isOn(); from += _atOnce) {
      final some = days.skip(from).take(_atOnce).toSet();
      final whole = [
        for (final day in await health.wholeDays(some.last, some.first))
          if (some.contains(day.values.day)) day,
      ];
      // It can have been turned off while they were read.
      if (!isOn()) break;
      final asSent = {
        for (final (:values, training: steps, hours: _, asleep: _) in whole)
          values.day: DailyStore.asSent(
            values,
            // What could not be told follows.
            steps == null ? null : health.trainingOn(values.day),
          ),
      };
      await store.setSent(asSent.map((day, _) => MapEntry(day, '')));
      await link.sendDailyValues(readAt, whole);
      await store.setSent(asSent, at: health.now());
      onProgress(min(from + _atOnce, days.length), days.length);
    }
  } on MacRefusal catch (refusal) {
    if (!refusal.isUnknown) rethrow;
    await store.setNoneThere(isTooOld: true);
  }
}

/// Also those without any value: so the Mac knows that there is none.
List<DateTime> _toSend(
  HealthController health,
  Map<DateTime, String> sent,
  DateTime today,
  DateTime? stepsFrom,
) {
  var first = DateTime(today.year - 1, today.month, today.day);
  // What was sent once is kept up to date.
  for (final day in [?stepsFrom, ...sent.keys]) {
    if (day.isBefore(first)) first = day;
  }
  // Earlier ones are not read yet, which is not the same as having no value.
  if (health.firstReadOfValues?.from case final read?
      when read.isAfter(first)) {
    first = read;
  }
  final late = daysAfter(today, 1 - lateValueDays);
  return [
    for (var day = today; !day.isBefore(first); day = daysAfter(day, -1))
      if (!day.isBefore(late) ||
          sent[day] !=
              DailyStore.asSent(
                health.history.valuesOf(day),
                health.trainingOn(day),
              ))
        day,
  ];
}
