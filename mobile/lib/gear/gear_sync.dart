import '../mac/entry_store.dart';
import '../mac/entry_sync.dart';
import '../mac/mac_link.dart';
import 'gear.dart';
import 'gear_store.dart';

/// Exchanges shoes and bikes with the Mac in both directions, and then which activity was done with
/// them. The activities come before it. Returns like [exchangeEntries].
Future<bool> exchangeGear(
  EntryStore entries,
  GearStore store,
  MacLink link, {
  required OnProgress onProgress,
}) async {
  var worked = true;
  for (final kind in GearKind.values) {
    worked =
        await exchangeEntries(
          kind.entries,
          entries,
          link,
          onProgress: onProgress,
        ) &&
        worked;
  }
  final List<MacGearChoice> onMac;
  try {
    onMac = await link.gearChoices();
  } on MacRefusal catch (refusal) {
    if (!refusal.isUnknown) rethrow;
    return worked;
  }
  final toTell = await store.match(onMac);
  if (toTell.isNotEmpty) onProgress(0, toTell.length);
  for (final (index, choice) in toTell.indexed) {
    try {
      await link.sendGearChoice(choice);
    } on MacRefusal catch (refusal) {
      if (refusal.notPaired) rethrow;
      // Unknown is the activity: the choice waits until the Mac has it.
      if (!refusal.isUnknown) worked = false;
    }
    onProgress(index + 1, toTell.length);
  }
  return worked;
}
