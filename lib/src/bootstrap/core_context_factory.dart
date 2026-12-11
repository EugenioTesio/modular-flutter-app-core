import 'package:foundations/foundations.dart';

import '../console/core_console.dart';
import '../implementations/api/core_api_client.dart';
import '../implementations/inter_module/core_inter_module_facade.dart';
import '../implementations/permissions/micro_app_device_permissions.dart';
import '../implementations/routing/core_navigator.dart';
import '../implementations/storage/core_scoped_key_value_store.dart';
import '../implementations/telemetry/micro_app_telemetry.dart';
import 'core_injector_overrides.dart';
import 'core_services.dart';

/// Builder of one [MicroAppContext] per micro app, over the services Core
/// shares between them, which it reads from `Injector.I`.
///
/// Built-in: startup builds one per attempt and passes [contextFor] to
/// `ModularAppContainer.bootstrap`, which registers each context, and each
/// of its capabilities, in `Injector.I` under the micro app's id.
///
/// Rules:
/// * Each capability comes from [staged] under the micro app's id, else
///   from [staged] without a name, else from Core's [CoreServices].
/// * Core's communication, API client, and navigator are facades bound to
///   the micro app's id, over the shared services Core registered in
///   `Injector.I`; the session, permissions, and app information are shared
///   as they are.
/// * Analytics, crash reporting, logging, and flags wrap the implementation
///   in use, the staged one or Core's, so every call carries the micro app's
///   id and a failing implementation never fails the micro app.
/// * Both stores are built per micro app over the staged or Core's backing
///   store, and each accepts only the keys that micro app declared.
/// * The stores and the device permissions log their calls to Core's
///   console, named after the micro app, whichever implementation is in
///   use.
final class CoreContextFactory {
  /// Creates the factory.
  ///
  /// Parameters:
  /// * [staged] - The injector the host's [CoreInjectorOverrides] filled;
  ///   empty when there are none.
  const CoreContextFactory({required this.staged});

  /// Injector that holds the host's replacements.
  final InjectorAbstraction staged;

  /// Returns the context of [microApp].
  ///
  /// Parameters:
  /// * [microApp] - The micro app the context is for.
  ///
  /// Reads Core's [CoreServices] from `Injector.I`, where startup registered
  /// them before the micro apps start.
  MicroAppContext contextFor(MicroApp microApp) {
    final services = Injector.I.get<CoreServices>()!;
    final console = Injector.I.get<CoreConsole>();
    final warnings = Injector.I.get<MicroAppTelemetryWarnings>();
    final id = microApp.id;
    final declaredKeys = microApp.storedKeys;
    T? replaced<T extends Object>() =>
        staged.get<T>(instanceName: id) ?? staged.get<T>();
    return MicroAppContext(
      communication:
          replaced<InterModuleCommunication>() ??
          CoreInterModuleFacade(callerId: id),
      apiClient: replaced<ApiClient>() ?? CoreApiClient(owner: id),
      analytics: MicroAppAnalytics(
        inner: replaced<Analytics>() ?? services.analytics,
        microAppId: id,
        warnings: warnings,
      ),
      crashReporter: MicroAppCrashReporter(
        inner: replaced<CrashReporter>() ?? services.crashReporter,
        microAppId: id,
        warnings: warnings,
      ),
      logger: MicroAppLogger(
        inner: replaced<AppLogger>() ?? services.logger,
        microAppId: id,
        warnings: warnings,
      ),
      featureFlags: MicroAppFeatureFlags(
        inner: replaced<FeatureFlags>() ?? services.featureFlags,
        warnings: warnings,
      ),
      keyValueStore: CoreScopedKeyValueStore(
        backing: replaced<KeyValueStore>() ?? services.keyValueStore,
        declaredKeys: declaredKeys,
        owner: id,
        console: console,
      ),
      secureKeyValueStore: CoreScopedSecureKeyValueStore(
        backing:
            replaced<SecureKeyValueStore>() ?? services.secureKeyValueStore,
        declaredKeys: declaredKeys,
        owner: id,
        console: console,
      ),
      navigator: replaced<AppNavigator>() ?? CoreNavigator(microAppId: id),
      session: replaced<SessionContext>() ?? services.session,
      devicePermissions: MicroAppDevicePermissions(
        inner: replaced<DevicePermissions>() ?? services.devicePermissions,
        owner: id,
        console: console,
      ),
      appInfo: replaced<AppInfo>() ?? services.appInfo,
    );
  }
}
