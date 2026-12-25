import 'health/model.dart';
import 'providers/garmin/garmin_connect.dart';
import 'providers/provider_service.dart';
import 'widgets/line_icon.dart';

/// Where activities can come from and go to. The connections, the screen of each provider and the
/// exchange with it are made from this description alone.
class ActivityProvider {
  const ActivityProvider({
    required this.id,
    required this.name,
    required this.icon,
    this.canImport = false,
    this.canExport = false,
    this.signsIn = true,
    this.healthApps = const {},
    this.service,
  }) : assert(canImport || canExport);

  /// The source of its activities in [Origin]; it never changes.
  final String id;

  /// Its brand name, the same in every language.
  final String name;

  final LineIcons icon;
  final bool canImport;
  final bool canExport;

  /// Whether one signs in there to connect it. Only Apple Health does not: it asks for access, and
  /// is connected from the start.
  final bool signsIn;

  /// The bundle identifiers under which its own apps write to Apple Health.
  final Set<String> healthApps;

  /// Makes what reaches it; null as long as it cannot be connected.
  final ProviderService Function()? service;
}

/// All providers, in the order they are listed and exchanged with.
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
    healthApps: {'com.garmin.connect.mobile'},
    service: GarminConnect.new,
  ),
  ActivityProvider(
    id: 'strava',
    name: 'Strava',
    icon: LineIcons.mountain,
    canImport: true,
    canExport: true,
  ),
];

/// The one of [providers] with this [id], if there is one.
ActivityProvider? providerOf(
  String id, [
  List<ActivityProvider> providers = activityProviders,
]) => providers.where((provider) => provider.id == id).firstOrNull;
