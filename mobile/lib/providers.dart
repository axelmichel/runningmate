import 'health/model.dart';
import 'widgets/line_icon.dart';

/// Where activities can come from and go to. The connections and the screen of each provider are
/// made from this description alone.
class ActivityProvider {
  const ActivityProvider({
    required this.id,
    required this.name,
    required this.icon,
    this.canImport = false,
    this.canExport = false,
    this.signsIn = true,
  }) : assert(canImport || canExport);

  /// The source of its activities in [Origin]; it never changes.
  final String id;

  /// Its brand name, the same in every language.
  final String name;

  final LineIcons icon;
  final bool canImport;
  final bool canExport;

  /// Whether one signs in there to connect it. Only Apple Health does not: it asks for access, and
  /// is connected from the start. No other provider can be connected yet.
  final bool signsIn;
}

/// All providers, in the order they are listed.
const activityProviders = [
  ActivityProvider(
    id: Origin.health,
    name: 'Apple Health',
    icon: LineIcons.heart,
    canImport: true,
    signsIn: false,
  ),
  ActivityProvider(
    id: 'garmin',
    name: 'Garmin Connect',
    icon: LineIcons.watch,
    canImport: true,
    canExport: true,
  ),
  ActivityProvider(
    id: 'strava',
    name: 'Strava',
    icon: LineIcons.mountain,
    canImport: true,
    canExport: true,
  ),
];

/// The one of [activityProviders] with this [id], if there is one.
ActivityProvider? providerOf(String id) =>
    activityProviders.where((provider) => provider.id == id).firstOrNull;
