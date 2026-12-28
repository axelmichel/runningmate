import 'entry_store.dart';
import 'mac_link.dart';

/// Is called with how many of all are done, first with none, unless there is nothing to do.
typedef OnProgress = void Function(int done, int total);

/// Exchanges the entries of a [kind] with the Mac in both directions. Returns whether every one of
/// them was; what did not is caught up on the next time. An app on the Mac that is too old for them
/// is no error, and neither is something the Mac cannot take yet as it lacks what that refers to, such
/// as the run of a session: that waits, and the entries do not count as told. [asOnMac] says what is sent
/// for a value, if it names something the Mac has under another name.
Future<bool> exchangeEntries(
  EntryKind kind,
  EntryStore store,
  MacLink link, {
  required OnProgress onProgress,
  Future<Map<String, dynamic>> Function(Map<String, dynamic> value)? asOnMac,
}) async {
  final untold = await store.untold(kind);
  final MacEntries onMac;
  try {
    onMac = await link.entries(kind);
  } on MacRefusal catch (refusal) {
    if (!refusal.isUnknown) rethrow;
    await store.setUnmatched(kind);
    return true;
  }
  final toTell = await store.match(kind, onMac);
  final total = toTell.deleted.length + toTell.changed.length;
  if (total > 0) onProgress(0, total);
  var done = 0;
  var worked = true;
  var waits = false;

  /// An error with one does not keep the others from being exchanged.
  Future<void> tell(Future<void> request) async {
    try {
      await request;
    } on MacRefusal catch (refusal) {
      if (refusal.notPaired) rethrow;
      if (refusal.isUnknown) {
        waits = true;
      } else {
        worked = false;
      }
    }
    onProgress(++done, total);
  }

  for (final id in toTell.deleted) {
    await tell(link.deleteEntry(kind, id));
  }
  for (final entry in toTell.changed) {
    final value = await asOnMac?.call(entry.value) ?? entry.value;
    await tell(
      link.sendEntry(kind, (
        id: entry.id,
        changed: entry.changed,
        value: value,
      )),
    );
  }
  if (worked && !waits) await store.setTold(kind, toTell.isMarked ? 1 : untold);
  return worked;
}
