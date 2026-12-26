import '../health/splits.dart';
import '../health/values.dart';
import '../mac/entry_store.dart';

/// Shoes are for runs and walks, bikes for rides.
enum GearKind {
  shoes(EntryKind.shoes),
  bikes(EntryKind.bikes);

  const GearKind(this.entries);

  /// How they are kept on both devices.
  final EntryKind entries;

  /// What an activity of this [sport] can have been done with, as on the Mac.
  static GearKind of(String sport) =>
      familyOnMac(sport) == SportFamily.cycling ? bikes : shoes;
}

/// A pair of shoes or a bike.
class Gear {
  const Gear._(
    this.id,
    this.kind,
    this.value, {
    required this.name,
    required this.weight,
    required this.isInUse,
  });

  /// Null if this version cannot use the entry: it is left out then.
  static Gear? tryParse(GearKind kind, Entry entry) => switch (entry.value) {
    {'name': final String name, 'inUse': final bool isInUse}
        when name.trim().isNotEmpty =>
      Gear._(
        entry.id,
        kind,
        entry.value,
        name: name,
        weight: switch (entry.value['weight']) {
          final num weight when weight > 0 && kind == GearKind.bikes =>
            weight.toDouble(),
          _ => null,
        },
        isInUse: isInUse,
      ),
    _ => null,
  };

  final String id;
  final GearKind kind;

  /// As it is stored.
  final Map<String, dynamic> value;
  final String name;

  /// Kilograms, of a bike if the user gave it.
  final double? weight;

  /// Only then it is offered for activities.
  final bool isInUse;
}
