/// @docImport 'package:flutter/widgets.dart';
/// @docImport 'core_bootstrap.dart';
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:foundations/foundations.dart';

import '../implementations/api/core_api_header.dart';
import '../implementations/inter_module/core_inter_module_stub_endpoint.dart';
import '../implementations/telemetry/core_analytics.dart';
import '../implementations/telemetry/core_app_logger.dart';
import '../implementations/telemetry/core_crash_reporter.dart';
import '../implementations/telemetry/core_feature_flags.dart';
import 'core_builders.dart';
import 'core_environment_values.dart';
import 'core_host_type.dart';
import 'core_injector_overrides.dart';

/// Value that holds everything a host gives Core at startup.
///
/// Use this in `main` of the App Shell and of every micro app example, and
/// pass it to [CoreBootstrap.run]. Both run the same code; only the
/// configuration differs.
///
/// This is **not** a place for micro app settings: each micro app reads its
/// own values from `Injector.I`, under its id, once Core has started it.
///
/// Built-in: analytics, crash reporting, logging, and feature flags left
/// out get Core's defaults ([CoreAnalytics], [CoreCrashReporter],
/// [CoreAppLogger], and an empty [CoreFeatureFlags]), which log each call
/// through `dart:developer` and send nothing, so an example passes none of
/// them. Core adds its own stored keys to [host], and declares no route or
/// texts of its own.
///
/// Rules:
/// * [hostType] is required: [CoreHostType.appShell] locks every micro
///   app's context and capabilities, and ignores [overrides];
///   [CoreHostType.example] applies them.
/// * [environmentValues] must have an entry for [environment], with an
///   absolute `http` or `https` base address.
/// * [notFoundBuilder] and [startupExceptionBuilder] are required: Core has
///   no screens or texts of its own, so the host's screens carry the host's
///   translated texts.
/// * [sessionChanges] can be single-subscription: Core listens once, before
///   any micro app initializes. `null` keeps the user signed out.
/// * The host creates and starts its own implementations before it calls
///   [CoreBootstrap.run], and disposes them after Core's runtime: Core never
///   starts or disposes an analytics, crash reporting, logging, or feature
///   flags implementation, Core's defaults included.
/// * No credential or personal data goes into the configuration's values
///   that Core logs: the startup summary lists only descriptions,
///   addresses, and ids.
///
/// Usage from a micro app example:
/// ```dart
/// final configuration = CoreConfiguration(
///   hostType: CoreHostType.example,
///   microApps: [TransfersMicroApp()],
///   environment: AppInfoEnvironment.development,
///   environmentValues: {
///     AppInfoEnvironment.development: CoreEnvironmentValues(
///       baseUrl: Uri.parse('https://dev.api.example.com'),
///     ),
///   },
///   stateAdapter: const RiverpodStateAdapter(),
///   initialLocation: '/transfers',
///   notFoundBuilder: (context, location) => NotFoundScreen(location),
///   startupExceptionBuilder: (context, details, retry) =>
///       StartupExceptionScreen(details: details, onRetry: retry),
/// );
/// ```
@immutable
final class CoreConfiguration {
  /// Creates a configuration.
  ///
  /// Parameters:
  /// * [hostType] - Whether the App Shell or a micro app's example starts
  ///   Core.
  /// * [microApps] - The micro apps, in initialization order.
  /// * [host] - Optional host declarations: routes, localization delegates,
  ///   stored keys, and endpoints; defaults to none.
  /// * [stubs] - Optional stand-ins for other micro apps' endpoints, for
  ///   examples; defaults to none. Refused in production.
  /// * [environment] - The environment the app runs in.
  /// * [environmentValues] - Each environment's settings; must hold
  ///   [environment].
  /// * [analytics] - Optional analytics implementation, such as the App
  ///   Shell's over a vendor; defaults to a new [CoreAnalytics].
  /// * [crashReporter] - Optional crash reporter; defaults to a new
  ///   [CoreCrashReporter].
  /// * [logger] - Optional logger; defaults to a new [CoreAppLogger].
  /// * [featureFlags] - Optional feature flags implementation; defaults to
  ///   a new, empty [CoreFeatureFlags].
  /// * [overrides] - Optional function that registers replacements of
  ///   micro apps' capabilities, applied with [CoreHostType.example] only;
  ///   defaults to `null`, none.
  /// * [sessionChanges] - Optional stream of session states; `null` keeps
  ///   the user signed out.
  /// * [signInPath] - Optional location of the sign-in route.
  /// * [apiHeaders] - Optional headers added to every API call; defaults to
  ///   none.
  /// * [appWrappers] - Optional widgets put around every route, the first
  ///   outermost; defaults to none.
  /// * [apiInterceptors] - Optional interceptors run around each API call,
  ///   in order: before it is sent and when it fails; defaults to none.
  ///   List the auth micro app's interceptor last, so its `Authorization`
  ///   header wins.
  /// * [stateAdapter] - The adapter of the root state scope, which Core also
  ///   registers in `Injector.I`.
  /// * [brand] - Optional live brand; `null` means the white label.
  /// * [initialLocation] - Where the app opens.
  /// * [supportedLocales] - Optional locales; defaults to English.
  /// * [returnToRequestedLocation] - Optional flag for resuming a guarded
  ///   deep link after sign-in; defaults to `true`.
  /// * [notFoundBuilder] - The host's screen for a location no route
  ///   matches.
  /// * [startupExceptionBuilder] - The host's screen for a failed startup.
  CoreConfiguration({
    required this.hostType,
    required this.microApps,
    this.host = const ModularAppHost(),
    this.stubs = const [],
    required this.environment,
    required this.environmentValues,
    Analytics? analytics,
    CrashReporter? crashReporter,
    AppLogger? logger,
    FeatureFlags? featureFlags,
    this.overrides,
    this.sessionChanges,
    this.signInPath,
    this.apiHeaders = const [],
    this.appWrappers = const [],
    this.apiInterceptors = const [],
    required this.stateAdapter,
    this.brand,
    required this.initialLocation,
    this.supportedLocales = const [Locale('en')],
    this.returnToRequestedLocation = true,
    required this.notFoundBuilder,
    required this.startupExceptionBuilder,
  }) : analytics = analytics ?? CoreAnalytics(),
       crashReporter = crashReporter ?? CoreCrashReporter(),
       logger = logger ?? CoreAppLogger(),
       featureFlags = featureFlags ?? CoreFeatureFlags();

  /// Type of the host: the App Shell or a micro app's example.
  final CoreHostType hostType;

  /// Micro apps, in initialization order, which Core keeps.
  final List<MicroApp> microApps;

  /// Host's own routes, localization delegates, stored keys, and endpoints.
  final ModularAppHost host;

  /// Stand-ins for other micro apps' endpoints, for examples only.
  final List<CoreInterModuleStubEndpoint> stubs;

  /// Environment the app runs in.
  final AppInfoEnvironment environment;

  /// Settings of each environment.
  final Map<AppInfoEnvironment, CoreEnvironmentValues> environmentValues;

  /// Analytics implementation: the host's, or a [CoreAnalytics].
  final Analytics analytics;

  /// Crash reporter: the host's, or a [CoreCrashReporter].
  final CrashReporter crashReporter;

  /// Logger: the host's, or a [CoreAppLogger].
  final AppLogger logger;

  /// Feature flags implementation: the host's, or an empty
  /// [CoreFeatureFlags].
  final FeatureFlags featureFlags;

  /// Optional function that registers replacements of micro apps'
  /// capabilities; `null` means none.
  final CoreInjectorOverrides? overrides;

  /// Optional stream of session states that Core builds the session from.
  final Stream<SessionState>? sessionChanges;

  /// Optional location of the sign-in route, where signed-out users go.
  final String? signInPath;

  /// Headers the host adds to every API call.
  final List<CoreApiHeader> apiHeaders;

  /// Widgets put around every route, inside localization, theme, and
  /// brand; the first is outermost.
  final List<TransitionBuilder> appWrappers;

  /// Interceptors run around each API call, in list order: their
  /// [ApiCallInterceptor.onRequest] after the API headers and before
  /// sending, and their [ApiCallInterceptor.onError] when a sent call fails,
  /// with at most one retry per call.
  final List<ApiCallInterceptor> apiInterceptors;

  /// Adapter of the root state scope.
  ///
  /// Core also registers it unnamed in `Injector.I` before any micro app
  /// initializes, so a micro app makes its own state stores with the same
  /// adapter, without the host passing it twice:
  /// ```dart
  /// final stateAdapter = Injector.I.get<StateAdapter>()!;
  /// ```
  /// No micro app can override or unregister it there.
  final StateAdapter stateAdapter;

  /// Optional live brand; a new value applies on the next frame.
  final ValueListenable<DsBrand>? brand;

  /// Location where the app opens.
  final String initialLocation;

  /// Locales the app supports.
  final List<Locale> supportedLocales;

  /// Whether a guarded deep link resumes after sign-in.
  final bool returnToRequestedLocation;

  /// Host's screen for a location no route matches.
  final CoreNotFoundBuilder notFoundBuilder;

  /// Host's screen for a failed startup.
  final CoreStartupExceptionBuilder startupExceptionBuilder;

  /// Returns a copy with the given fields replaced; every other field is
  /// kept.
  ///
  /// Parameters: one optional parameter per field, of the same type. A
  /// parameter left out, or `null`, keeps the current value, so `copyWith`
  /// can't clear a field.
  CoreConfiguration copyWith({
    CoreHostType? hostType,
    List<MicroApp>? microApps,
    ModularAppHost? host,
    List<CoreInterModuleStubEndpoint>? stubs,
    AppInfoEnvironment? environment,
    Map<AppInfoEnvironment, CoreEnvironmentValues>? environmentValues,
    Analytics? analytics,
    CrashReporter? crashReporter,
    AppLogger? logger,
    FeatureFlags? featureFlags,
    CoreInjectorOverrides? overrides,
    Stream<SessionState>? sessionChanges,
    String? signInPath,
    List<CoreApiHeader>? apiHeaders,
    List<TransitionBuilder>? appWrappers,
    List<ApiCallInterceptor>? apiInterceptors,
    StateAdapter? stateAdapter,
    ValueListenable<DsBrand>? brand,
    String? initialLocation,
    List<Locale>? supportedLocales,
    bool? returnToRequestedLocation,
    CoreNotFoundBuilder? notFoundBuilder,
    CoreStartupExceptionBuilder? startupExceptionBuilder,
  }) => CoreConfiguration(
    hostType: hostType ?? this.hostType,
    microApps: microApps ?? this.microApps,
    host: host ?? this.host,
    stubs: stubs ?? this.stubs,
    environment: environment ?? this.environment,
    environmentValues: environmentValues ?? this.environmentValues,
    analytics: analytics ?? this.analytics,
    crashReporter: crashReporter ?? this.crashReporter,
    logger: logger ?? this.logger,
    featureFlags: featureFlags ?? this.featureFlags,
    overrides: overrides ?? this.overrides,
    sessionChanges: sessionChanges ?? this.sessionChanges,
    signInPath: signInPath ?? this.signInPath,
    apiHeaders: apiHeaders ?? this.apiHeaders,
    appWrappers: appWrappers ?? this.appWrappers,
    apiInterceptors: apiInterceptors ?? this.apiInterceptors,
    stateAdapter: stateAdapter ?? this.stateAdapter,
    brand: brand ?? this.brand,
    initialLocation: initialLocation ?? this.initialLocation,
    supportedLocales: supportedLocales ?? this.supportedLocales,
    returnToRequestedLocation:
        returnToRequestedLocation ?? this.returnToRequestedLocation,
    notFoundBuilder: notFoundBuilder ?? this.notFoundBuilder,
    startupExceptionBuilder:
        startupExceptionBuilder ?? this.startupExceptionBuilder,
  );
}
