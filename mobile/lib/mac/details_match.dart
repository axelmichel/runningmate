import '../profile/matching.dart';
import '../profile/profile_controller.dart';
import 'mac_link.dart';

/// The sides the user chose, each with the values it was chosen for.
typedef Choices = Map<Matched, ({Difference between, Side side})>;

/// Matches the details with the Mac as [Comparison] says. As long as the user has to choose
/// something, nothing changes on either side, and that is returned; else null.
///
/// The Mac comes first: if storing here fails then, the next match finds the same again.
Future<Comparison?> matchDetails(
  ProfileController profile,
  MacLink link, {
  required int now,
  Choices choices = const {},
}) async {
  final mac = await link.details();
  if (!profile.profile.matching.isOn) return null;
  final compared = profile.profile;
  final comparison = compared.compare(mac, now: now);
  final chosen = {
    for (final MapEntry(key: matched, value: difference)
        in comparison.differences.entries)
      // Not if something else is there by now.
      if (choices[matched] case (:final between, :final side)
          when between == difference)
        matched: side,
  };
  if (chosen.length < comparison.differences.length) return comparison;
  final agreed = comparison.agreedWith(chosen);
  if (agreed == null) return comparison;
  final changes = {
    for (final MapEntry(key: matched, :value) in agreed.entries)
      if (value != comparison.mac[matched]!.value)
        matched: (value: value, seen: mac[matched]?.changed),
  };
  if (changes.isNotEmpty) await link.changeDetails(changes);
  await profile.agree(agreed, compared: compared);
  return null;
}
