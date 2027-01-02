import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../health/health_store.dart';
import '../health/model.dart';
import 'entry_sync.dart' show OnProgress;
import 'mac_link.dart';
import 'mac_store.dart';

typedef _Texts = Map<CaptionPart, CaptionText>;

/// Keeps in the database of the [HealthStore] what the user calls the activities and says about
/// them, and which effect scores they corrected. Each part has its own time of the last change
/// (ADR-0018, ADR-0022).
class CaptionStore {
  CaptionStore(this._health);

  final HealthStore _health;

  Future<Database> get _database => _health.database;

  /// By the id of the activity, only for those that are still there.
  static Future<Map<String, _Texts>> _all(DatabaseExecutor database) async {
    final all = <String, _Texts>{};
    for (final row in await database.rawQuery(
      'SELECT activity_captions.* FROM activity_captions '
      'JOIN activities ON activities.source = activity_captions.source '
      'AND activities.id = activity_captions.id',
    )) {
      final activity = Origin(row['source']! as String, row['id']! as String);
      final part = CaptionPart.values.byName(row['part']! as String);
      (all[activity.key] ??= {})[part] = (
        text: row['text'] as String?,
        changed: row['changed_s']! as int,
      );
    }
    return all;
  }

  static Future<void> _set(
    Transaction transaction,
    String activity,
    CaptionPart part,
    CaptionText text,
  ) {
    final [source, id] = HealthStore.idArgs(activity);
    return transaction.insert('activity_captions', {
      'source': source,
      'id': id,
      'part': part.name,
      'text': text.text,
      'changed_s': text.changed,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// The user [typed] these parts of what is said about the [activity]; one with nothing but
  /// spaces is cleared. That is later than the change before, whatever the clock says.
  Future<void> change(String activity, Map<CaptionPart, String> typed) async =>
      (await _database).transaction((transaction) async {
        final before = (await _all(transaction))[activity] ?? const {};
        for (final MapEntry(key: part, :value) in typed.entries) {
          final trimmed = value.trim();
          final text = trimmed.isEmpty ? null : trimmed;
          if (before[part]?.text == text) continue;
          await _set(transaction, activity, part, (
            text: text,
            changed: max(
              HealthStore.seconds(_health.now()),
              (before[part]?.changed ?? 0) + 1,
            ),
          ));
        }
      });

  /// Takes over what counts of the Mac and returns what it has to be told: of each part the last
  /// change wins, that of the Mac if both are equally late. What is said about an activity that
  /// only one of them has waits there.
  Future<List<MacCaption>> match(List<MacCaption> mac) async =>
      (await _database).transaction((transaction) async {
        final own = await _all(transaction);
        final onMac = await MacStore.keysOnMac(transaction);
        final here = await MacStore.activitiesOf(transaction, [
          for (final theirs in mac) theirs.origin.key,
        ]);
        final onBoth = {
          for (final theirs in mac) ?here[theirs.origin.key]: theirs,
        };
        final toTell = <MacCaption>[];
        for (final activity in {...onBoth.keys, ...own.keys}) {
          final theirs = onBoth[activity];
          final later = <CaptionPart, CaptionText>{};
          for (final part in CaptionPart.values) {
            final mine = own[activity]?[part];
            final other = theirs?.texts[part];
            if (mine != null && mine.changed > (other?.changed ?? -1)) {
              later[part] = mine;
            } else if (other != null && other != mine) {
              await _set(transaction, activity, part, other);
            }
          }
          if (later.isEmpty) continue;
          if (theirs?.origin.key ?? onMac[activity] case final there?) {
            toTell.add((origin: Origin.of(there), texts: later));
          }
        }
        return toTell;
      });
}

/// Exchanges titles, comments and corrected effect scores with the Mac in both directions. The
/// activities come before it. Returns whether all of it worked; an app on the Mac that is too old for
/// it is no failure. One that only lacks the effect scores ignores them, and is told them each time.
Future<bool> exchangeCaptions(
  CaptionStore store,
  MacLink link, {
  required OnProgress onProgress,
}) async {
  final List<MacCaption> onMac;
  try {
    onMac = await link.captions();
  } on MacRefusal catch (refusal) {
    if (!refusal.isUnknown) rethrow;
    return true;
  }
  var worked = true;
  final toTell = await store.match(onMac);
  if (toTell.isNotEmpty) onProgress(0, toTell.length);
  for (final (index, caption) in toTell.indexed) {
    try {
      await link.sendCaption(caption);
    } on MacRefusal catch (refusal) {
      if (refusal.notPaired) rethrow;
      // Unknown is the activity: what is said about it waits until the Mac has it.
      if (!refusal.isUnknown) worked = false;
    }
    onProgress(index + 1, toTell.length);
  }
  return worked;
}
