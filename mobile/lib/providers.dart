import 'health/model.dart';
import 'providers/garmin/garmin_connect.dart';
import 'providers/provider_service.dart';
import 'providers/strava/strava.dart';
import 'widgets/line_icon.dart';

/// Where the user makes an app of their own at a provider that asks for one: the [page], and the
/// domain that has to be entered there for the way back after the login.
typedef OwnApp = ({String page, String callbackDomain});

/// Where activities can come from and go to. The connections, the screen of each provider and the
/// exchange with it are made from this description alone.
class ActivityProvider {
  const ActivityProvider({
    required this.id,
    required this.name,
    required this.icon,
    this.canImport = false,
    this.canExport = false,
    this.importIsToCome = false,
    this.signsIn = true,
    this.healthApps = const {},
    this.ownApp,
    this.service,
  }) : assert(canImport || canExport),
       assert(!canImport || !importIsToCome);

  /// The source of its activities in [Origin]; it never changes.
  final String id;

  /// Its brand name, the same in every language.
  final String name;

  final LineIcons icon;
  final bool canImport;
  final bool canExport;

  /// Whether its screen shows the import of the design, switched off and without function.
  final bool importIsToCome;

  /// Whether one signs in there to connect it. Only Apple Health does not: it asks for access, and
  /// is connected from the start.
  final bool signsIn;

  /// The bundle identifiers under which its own apps write to Apple Health.
  final Set<String> healthApps;

  /// Null if one can sign in there without an own app.
  final OwnApp? ownApp;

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
    // No import until it is settled what may be done with activities from there (ADR-0014).
    canExport: true,
    importIsToCome: true,
    healthApps: {'com.strava.stravaride'},
    ownApp: (
      page: 'https://www.strava.com/settings/api',
      callbackDomain: Strava.callbackDomain,
    ),
    service: Strava.new,
  ),
];

/// The one of [providers] with this [id], if there is one.
ActivityProvider? providerOf(
  String id, [
  List<ActivityProvider> providers = activityProviders,
]) => providers.where((provider) => provider.id == id).firstOrNull;
