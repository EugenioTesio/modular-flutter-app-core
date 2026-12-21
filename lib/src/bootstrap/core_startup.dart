import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:foundations/foundations.dart';
import 'package:go_router/go_router.dart';

import '../console/core_console.dart';
import '../console/core_console_line.dart';
import '../console/core_credential_masker.dart';
import '../console/core_quoted_input_scrubber.dart';
import '../exceptions/core_startup_exception.dart';
import '../implementations/api/core_api_request_sender.dart';
import '../implementations/api/core_api_transport.dart';
import '../implementations/app_info/core_platform_app_info.dart';
import '../implementations/inter_module/core_inter_module_facade.dart';
import '../implementations/inter_module/core_inter_module_registry.dart';
import '../implementations/inter_module/core_inter_module_stub_endpoint.dart';
import '../implementations/permissions/core_platform_device_permissions.dart';
import '../implementations/permissions/device_permissions_stand_in.dart';
import '../implementations/routing/core_navigator.dart';
import '../implementations/routing/core_router_builder.dart';
import '../implementations/routing/sign_in_guard.dart';
import '../implementations/session/core_session_context.dart';
import '../implementations/session/session_records.dart';
import '../implementations/storage/core_platform_key_value_store.dart';
import '../implementations/storage/core_platform_secure_key_value_store.dart';
import '../implementations/storage/install_marker.dart';
import '../implementations/telemetry/core_telemetry_keys.dart';
import '../implementations/telemetry/error_capture.dart';
import '../implementations/telemetry/micro_app_telemetry.dart';
import '../injection/injector_impl.dart';
import 'core_app.dart';
import 'core_configuration.dart';
import 'core_context_factory.dart';
import 'core_guarded_zone.dart';
import 'core_host_type.dart';
import 'core_runtime.dart';
import 'core_services.dart';
import 'core_startup_checks.dart';
import 'core_startup_exception_app.dart';
import 'core_startup_summary.dart';
import 'core_stored_keys.dart';
import 'core_telemetry.dart';

/// Startup sequence of one Core, and the [CoreRuntime] that tears it down.
///
/// Built-in: [CoreStartup.run] creates the guarded zone and installs the
/// error hooks, then runs the startup steps in order: checks, the injector and the host's overrides,
/// app information, the session, the shared services, the container's
/// bootstrap, the router, the summary, and the runner. Each attempt
/// initializes its own [InjectorImpl] as `Injector.I` and disposes it at
/// teardown, so a
/// second live bootstrap fails with an `InjectorAlreadyInitializedException`.
/// The configuration's telemetry is used from the start, so every exception
/// has a crash reporter. An exception is reported, everything the attempt
/// started is torn down, and the host's exception screen goes to the runner,
/// with a retry that starts again in the same zone.
final class CoreStartup implements CoreRuntime {
  CoreStartup._({
    required this.runner,
    required this.configuration,
    required this.onStartupException,
    required this.isReleaseBuild,
    required void Function(String record)? consoleSink,
  }) : console = CoreConsole(
         environment: configuration.environment,
         isReleaseBuild: isReleaseBuild,
         sink: consoleSink,
       ),
       telemetry = CoreTelemetry(configuration),
       _brand = ValueNotifier(DsBrand.whiteLabel) {
    errorCapture = CoreErrorCapture(
      onUncaught: _onUncaught,
      presentsFrameworkErrors: console.isOn,
    );
  }

  /// Delay after which a still-running `initialize` is named in a warning.
  static const slowInitializeAfter = Duration(seconds: 10);

  /// Function that shows a root widget.
  final FutureOr<void> Function(Widget app) runner;

  /// Host's configuration.
  final CoreConfiguration configuration;

  /// Optional callback that receives every startup exception.
  final void Function(Object error, StackTrace stackTrace)? onStartupException;

  /// Whether this is a release build.
  final bool isReleaseBuild;

  /// Console of this bootstrap.
  final CoreConsole console;

  /// Analytics, crash reporting, logging, and feature flags of this
  /// bootstrap.
  final CoreTelemetry telemetry;

  /// Error hooks of this bootstrap, installed in the first startup step and
  /// released when the runtime is disposed.
  late final CoreErrorCapture errorCapture;

  final ValueNotifier<DsBrand> _brand;
  late final Zone _zone;
  _CoreAttempt? _attempt;
  CoreRuntimeState _state = CoreRuntimeState.starting;

  @override
  CoreRuntimeState get state => _state;

  /// Starts Core, then passes the first screen to [runner].
  ///
  /// Parameters:
  /// * [runner] - Function that shows a root widget.
  /// * [configuration] - The host's configuration.
  /// * [onStartupException] - Optional callback for every startup exception.
  /// * [isReleaseBuild] - Whether this is a release build.
  /// * [consoleSink] - Optional function that receives each console
  ///   record; defaults to `dart:developer`'s `log`. Tests pass one that
  ///   collects the records.
  ///
  /// Returns the runtime once [runner] has the app or the exception screen.
  /// Never throws.
  static Future<CoreRuntime> run(
    FutureOr<void> Function(Widget app) runner, {
    required CoreConfiguration configuration,
    void Function(Object error, StackTrace stackTrace)? onStartupException,
    required bool isReleaseBuild,
    void Function(String record)? consoleSink,
  }) {
    final startup = CoreStartup._(
      runner: runner,
      configuration: configuration,
      onStartupException: onStartupException,
      isReleaseBuild: isReleaseBuild,
      consoleSink: consoleSink,
    );
    return CoreGuardedZone.run(
      () async {
        startup._zone = Zone.current;
        WidgetsFlutterBinding.ensureInitialized();
        startup.errorCapture.install();
        await startup._start();
        return startup;
      },
      onUncaught: startup.errorCapture.report,
      dropsPrints: !startup.console.isOn,
    );
  }

  Future<void> _start() async {
    _state = CoreRuntimeState.starting;
    final attempt = _attempt = _CoreAttempt(this);
    try {
      await attempt.start();
      if (_state == CoreRuntimeState.disposed) return;
      _state = CoreRuntimeState.running;
      await runner(attempt.app!);
    } on Object catch (error, stackTrace) {
      await _fail(attempt, error, stackTrace);
    }
  }

  Future<void> _fail(
    _CoreAttempt attempt,
    Object error,
    StackTrace stackTrace,
  ) async {
    await attempt.report(error, stackTrace);
    await attempt.tearDown();
    if (_state == CoreRuntimeState.disposed) return;
    _state = CoreRuntimeState.failed;
    try {
      onStartupException?.call(error, stackTrace);
    } on Object {
      // The host's callback must not stop the exception screen.
    }
    await runner(
      CoreStartupExceptionApp(
        builder: configuration.startupExceptionBuilder,
        details: isReleaseBuild ? null : detailsOf(error),
        retry: _retry,
        brand: configuration.brand ?? _brand,
        localizationsDelegates: configuration.host.localizationsDelegates,
        supportedLocales: configuration.supportedLocales,
      ),
    );
  }

  void _retry() {
    if (_state != CoreRuntimeState.failed) return;
    _zone.run(_start);
  }

  /// Hands an uncaught error, already scrubbed, to the crash reporter in
  /// use, with the route on top and the micro app that declares it.
  void _onUncaught(Object error, StackTrace stackTrace) {
    final route = _attempt?.routePattern;
    final owner = route == null ? null : _attempt?.microAppIdOf(route);
    unawaited(
      telemetry.crashReporter
          .recordError(
            error,
            stackTrace,
            reason: CoreTelemetryKeys.uncaughtReason,
            context: {
              CoreTelemetryKeys.route: ?route,
              CoreTelemetryKeys.microAppId: ?owner,
            },
          )
          .catchError((Object _) {}),
    );
  }

  /// Prints a startup warning.
  ///
  /// Parameters:
  /// * [message] - The warning, without credentials or personal data.
  void warn(String message) => console.emit(
    CoreConsoleLine(
      tag: CoreConsoleTag.startup,
      owner: CoreConsoleLine.hostOwner,
      details: 'WARNING $message',
    ),
  );

  @override
  Future<void> dispose() async {
    if (_state == CoreRuntimeState.disposed) return;
    _state = CoreRuntimeState.disposed;
    await _attempt?.tearDown();
    errorCapture.dispose();
    _brand.dispose();
  }

  /// Returns the text the exception screen shows outside release builds: the
  /// error's type and message, without credentials or quoted input.
  ///
  /// Parameters:
  /// * [error] - The startup exception.
  static String detailsOf(Object error) {
    final text = CoreCredentialMasker.maskJwts(
      CoreQuotedInputScrubber.describe(error),
    );
    final type = '${error.runtimeType}';
    return text.startsWith(type) ? text : '$type: $text';
  }
}

/// One run of the startup steps, and what it started.
final class _CoreAttempt {
  _CoreAttempt(this.startup);

  final CoreStartup startup;
  CoreSessionContext? _session;
  CoreApiTransport? _transport;
  InjectorImpl? _injector;
  InjectorInstance? _instance;
  ModularAppContainer? _container;
  GoRouter? _router;
  CoreRouterNavigation? _navigation;
  CoreSignInGuard? _signInGuard;
  bool _tornDown = false;
  Object? _initializeError;

  /// App passed to the runner once startup succeeded.
  Widget? app;

  CoreConfiguration get configuration => startup.configuration;

  CoreTelemetry get telemetry => startup.telemetry;

  /// Optional pattern of the route on top, once the router exists.
  String? get routePattern => _navigation?.topRoutePattern;

  /// Returns the id of the micro app that declares [routePattern], or `null`
  /// for a host route.
  String? microAppIdOf(String routePattern) {
    final container = _container;
    if (container == null || !container.isInitialized) return null;
    return container.microAppIdOf(routePattern);
  }

  Future<void> start() async {
    // Step 2: checks that need no I/O, then the injector that micro apps
    // reach as Injector.I, and the host's overrides.
    final problems = CoreStartupChecks.problemsOf(configuration);
    final injector = _injector = InjectorImpl(
      hostType: configuration.hostType,
      storedKeysByMicroApp: {
        for (final microApp in configuration.microApps)
          microApp.id: microApp.storedKeys,
      },
      onWarning: startup.warn,
    );
    _instance = Injector.init(injector);
    // The console goes in first, so every facade, navigator, store, and
    // permissions wrapper built from here on logs to this bootstrap. The
    // host's state adapter follows, unnamed, for the micro apps that make
    // their own state stores.
    injector
      ..registerCoreService(startup.console)
      ..registerCoreService(MicroAppTelemetryWarnings(console: startup.console))
      ..registerCoreService<StateAdapter>(configuration.stateAdapter);
    final staged = _stage();
    final keyValueStore =
        staged.get<KeyValueStore>() ?? CorePlatformKeyValueStore();

    // Step 3: app information.
    final appInfo =
        staged.get<AppInfo>() ??
        await CorePlatformAppInfo.read(
          environment: configuration.environment,
          onWarning: startup.warn,
        );

    // Step 4: the problems found in step 2, and a permissions stand-in in
    // production.
    final allProblems = [
      ...problems,
      if (configuration.environment == AppInfoEnvironment.production &&
          staged.get<DevicePermissions>() is DevicePermissionsStandIn)
        const CoreStartupProblem(
          type: CoreStartupProblemType.standInInProduction,
          message: 'the production environment uses DevicePermissionsStandIn',
        ),
    ];
    if (allProblems.isNotEmpty) throw CoreStartupException(allProblems);

    // Step 5: the reinstall wipe, before any micro app initializes, and so
    // before the auth micro app restores the session.
    final secureKeyValueStore = CorePlatformSecureKeyValueStore();
    await _checkInstall(keyValueStore, secureKeyValueStore);

    // Step 6: the session.
    final sessionRecords = CoreSessionRecords(
      console: startup.console,
      crashReporter: telemetry.crashReporter,
    );
    final session = _session = CoreSessionContext(
      sessionChanges: configuration.sessionChanges,
      onState: sessionRecords.onState,
      onWarning: sessionRecords.warn,
    );

    // Step 7: shared services and the context factory.
    final values = configuration.environmentValues[configuration.environment]!;
    final transport = _transport = CoreApiTransport();
    final requestSender = CoreApiRequestSender(
      transport: transport,
      baseUrl: values.baseUrl,
      callTimeout: values.callTimeout,
      apiHeaders: configuration.apiHeaders,
      interceptors: configuration.apiInterceptors,
      console: startup.console,
      onWarning: (message) => startup.console.emit(
        CoreConsoleLine(
          tag: CoreConsoleTag.network,
          owner: CoreConsoleLine.hostOwner,
          details: 'WARNING $message',
        ),
      ),
    );
    // Core's shared services go into Injector.I as types Core doesn't
    // export, so no micro app can name them, and no reset or override
    // removes them. The capabilities are grouped in CoreServices, because
    // an unnamed capability type would be readable by every micro app.
    final registry = CoreInterModuleRegistry(
      owners: {
        for (final microApp in configuration.microApps) ...{
          for (final provider in microApp.dataEndpoints)
            (EndpointType.data, provider.endpoint.url): microApp.id,
          for (final provider in microApp.widgetEndpoints)
            (EndpointType.widget, provider.endpoint.url): microApp.id,
        },
      },
      stubs: {for (final stub in configuration.stubs) (stub.type, stub.url)},
    );
    injector
      ..registerCoreService(registry)
      ..registerCoreService(requestSender)
      ..registerCoreService(
        CoreServices(
          analytics: telemetry.analytics,
          crashReporter: telemetry.crashReporter,
          logger: telemetry.logger,
          featureFlags: telemetry.featureFlags,
          session: session,
          keyValueStore: keyValueStore,
          secureKeyValueStore: secureKeyValueStore,
          devicePermissions: const CorePlatformDevicePermissions(),
          appInfo: appInfo,
        ),
      );
    final factory = CoreContextFactory(staged: staged);

    // Step 8: the container checks and initializes the micro apps.
    final host = configuration.host;
    final container = _container = ModularAppContainer(
      microApps: [
        for (final microApp in configuration.microApps)
          _TimedMicroApp(
            microApp,
            onException: (error) => _initializeError = error,
            onSlow: startup.isReleaseBuild
                ? null
                : (id) => startup.warn(
                    'micro app $id is still initializing after '
                    '${CoreStartup.slowInitializeAfter.inSeconds} s',
                  ),
          ),
      ],
      host: ModularAppHost(
        routes: host.routes,
        localizationsDelegates: host.localizationsDelegates,
        storedKeys: {...host.storedKeys, ...CoreStoredKeys.all},
        // Stubs are host endpoints, so they follow the same dispatch rules,
        // and one at an included micro app's address is a duplicate.
        dataEndpoints: [
          ...host.dataEndpoints,
          ...configuration.stubs.whereType<CoreInterModuleStubDataEndpoint>(),
        ],
        widgetEndpoints: [
          ...host.widgetEndpoints,
          ...configuration.stubs.whereType<CoreInterModuleStubWidgetEndpoint>(),
        ],
      ),
    );
    await container.bootstrap(
      communication: CoreInterModuleFacade(),
      contextFor: factory.contextFor,
    );

    // Step 9: registration ends, so a 404 always means the micro app isn't
    // in this build.
    registry.close();
    final signInProblems = CoreStartupChecks.signInProblemsOf(
      container,
      signInPath: configuration.signInPath,
    );
    if (signInProblems.isNotEmpty) {
      throw CoreStartupException(signInProblems);
    }

    // Step 10: router, app, summary.
    final signInPath = configuration.signInPath;
    final guard = _signInGuard = signInPath == null
        ? null
        : CoreSignInGuard(
            session: session,
            signInPath: signInPath,
            initialLocation: configuration.initialLocation,
            requiresAuthentication: container.requiresAuthentication,
            returnToRequestedLocation: configuration.returnToRequestedLocation,
          );
    final router = _router = CoreRouterBuilder.build(
      routes: container.routes,
      initialLocation: configuration.initialLocation,
      notFoundBuilder: configuration.notFoundBuilder,
      redirect: guard?.redirect,
    );
    injector.registerCoreService(_navigation = CoreRouterNavigation(router));
    app = CoreApp(
      router: router,
      stateAdapter: configuration.stateAdapter,
      brand: configuration.brand ?? startup._brand,
      localizationsDelegates: container.localizationsDelegates,
      supportedLocales: configuration.supportedLocales,
      appWrappers: configuration.appWrappers,
    );
    // Before the first screen: wait for the session's first state, so every
    // micro app reads it from the first screen.
    if (configuration.sessionChanges != null) {
      await _waitForFirstState(session, sessionRecords);
    }
    CoreStartupSummary.print(
      console: startup.console,
      configuration: configuration,
      staged: staged,
      values: values,
      descriptions: telemetry.descriptions,
      notCollected: telemetry.notCollected,
      microAppIds: [for (final app in configuration.microApps) app.id],
      isReleaseBuild: startup.isReleaseBuild,
    );
  }

  Future<void> _checkInstall(
    KeyValueStore general,
    CorePlatformSecureKeyValueStore secure,
  ) async {
    final outcome = await CoreInstallMarker(
      general: general,
      secure: secure,
      deleteAllSecure: secure.deleteAll,
    ).check();
    final details = switch (outcome) {
      CoreInstallCheck.kept => null,
      CoreInstallCheck.wiped => 'secure wiped after install',
      CoreInstallCheck.failed =>
        'WARNING install check failed: the stores are unavailable',
    };
    if (details == null) return;
    startup.console.emit(
      CoreConsoleLine(
        tag: CoreConsoleTag.storage,
        owner: CoreConsoleLine.hostOwner,
        direction: outcome == CoreInstallCheck.wiped
            ? CoreConsoleDirection.sent
            : null,
        details: details,
      ),
    );
  }

  /// How long startup waits for the session's first state.
  static const firstStateWait = Duration(seconds: 5);

  static Future<void> _waitForFirstState(
    CoreSessionContext session,
    CoreSessionRecords records,
  ) async {
    if (session.hasFirstState) return;
    final arrived = Completer<void>();
    final timer = Timer(firstStateWait, () {
      if (!arrived.isCompleted) arrived.complete();
    });
    unawaited(
      session.firstState.then((_) {
        if (!arrived.isCompleted) arrived.complete();
      }),
    );
    await arrived.future;
    timer.cancel();
    if (!session.hasFirstState) {
      records.warn('no first state after 5 s, starting signed out');
    }
  }

  /// Returns the injector that holds the host's overrides, never initialized
  /// as `Injector.I`.
  ///
  /// With [CoreHostType.example], it runs the configuration's overrides and
  /// logs one line per replacement, or a warning for one that has no
  /// effect. With [CoreHostType.appShell], it ignores them with a warning.
  InjectorImpl _stage() {
    final staged = InjectorImpl(
      hostType: CoreHostType.example,
      storedKeysByMicroApp: const {},
      onWarning: startup.warn,
    );
    final overrides = configuration.overrides;
    if (overrides == null) return staged;
    if (configuration.hostType == CoreHostType.appShell) {
      startup.warn('overrides have no effect in the App Shell');
      return staged;
    }
    overrides(staged);
    final ids = {for (final microApp in configuration.microApps) microApp.id};
    for (final (type, name) in staged.registrations) {
      if (!InjectorImpl.capabilityTypes.contains(type)) {
        startup.warn(
          'override of $type has no effect: '
          "only a micro app context's capabilities can be replaced",
        );
      } else if (name != null && !ids.contains(name)) {
        startup.warn(
          'override of $type under $name has no effect: '
          'no micro app has that id',
        );
      } else {
        startup.console.emit(
          CoreConsoleLine(
            tag: CoreConsoleTag.startup,
            owner: name ?? CoreConsoleLine.hostOwner,
            details: 'overrode $type',
          ),
        );
      }
    }
    return staged;
  }

  /// Reports a startup exception through the crash reporter, and logs it.
  Future<void> report(Object error, StackTrace stackTrace) async {
    startup.warn('startup failed: ${error.runtimeType}');
    // The container already reported a failing initialize, with its id.
    if (identical(error, _initializeError)) return;
    try {
      await telemetry.crashReporter.recordError(
        CoreQuotedInputScrubber.scrub(error, stackTrace),
        stackTrace,
        reason: 'startup failed',
      );
    } on Object {
      // Reporting must not stop the exception path.
    }
  }

  /// Tears down what this attempt started, once.
  Future<void> tearDown() async {
    if (_tornDown) return;
    _tornDown = true;
    final container = _container;
    if (container != null && container.isInitialized) {
      for (final (id, error) in await container.dispose()) {
        await _guard(
          () => telemetry.crashReporter.recordError(
            CoreQuotedInputScrubber.scrub(error, StackTrace.empty),
            StackTrace.empty,
            reason: 'micro app failed to dispose',
            context: {CoreTelemetryKeys.microAppId: id},
          ),
        );
      }
    }
    await _guard(() async => _signInGuard?.dispose());
    await _guard(() async => _session?.dispose());
    _navigation?.dispose();
    _router?.dispose();
    _transport?.close();
    // The micro apps are disposed: empty Injector.I and remove every
    // registration.
    _instance?.dispose();
    await _guard(() async => _injector?.close());
  }

  static Future<void> _guard(Future<void> Function() body) async {
    try {
      await body();
    } on Object {
      // Teardown goes on after an exception.
    }
  }
}

/// [MicroApp] that warns when its `initialize` runs longer than
/// [CoreStartup.slowInitializeAfter], and otherwise forwards every call.
final class _TimedMicroApp implements MicroApp {
  _TimedMicroApp(this.inner, {required this.onException, required this.onSlow});

  final MicroApp inner;
  final void Function(Object error) onException;
  final void Function(String id)? onSlow;

  @override
  String get id => inner.id;

  @override
  Set<String> get storedKeys => inner.storedKeys;

  @override
  Future<void> initialize() async {
    final warn = onSlow;
    final timer = warn == null
        ? null
        : Timer(CoreStartup.slowInitializeAfter, () => warn(id));
    try {
      await inner.initialize();
    } on Object catch (error) {
      onException(error);
      rethrow;
    } finally {
      timer?.cancel();
    }
  }

  @override
  List<MicroAppRouteNode> get routes => inner.routes;

  @override
  List<LocalizationsDelegate<Object?>> get localizationsDelegates =>
      inner.localizationsDelegates;

  @override
  List<DataEndpointProvider> get dataEndpoints => inner.dataEndpoints;

  @override
  List<WidgetEndpointProvider> get widgetEndpoints => inner.widgetEndpoints;

  @override
  Future<void> dispose() => inner.dispose();
}
