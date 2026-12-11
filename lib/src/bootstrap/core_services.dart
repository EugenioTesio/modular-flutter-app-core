/// @docImport '../injection/injector_impl.dart';
/// @docImport 'core_context_factory.dart';
library;

import 'package:foundations/foundations.dart';

/// Value that holds Core's shared, unscoped capabilities for one startup
/// attempt.
///
/// Use this only inside Core: [CoreContextFactory] reads it from
/// `Injector.I` and wraps each capability for one micro app.
///
/// This is **not** something a micro app can reach: Core doesn't export
/// this type, so no micro app can name it, while an unnamed capability type
/// such as [Analytics] would be readable by every micro app.
///
/// Built-in: startup registers one with [InjectorImpl.registerCoreService],
/// so no reset, override, or unregister removes or replaces it.
final class CoreServices {
  /// Creates the shared services of one startup attempt.
  ///
  /// Parameters:
  /// * [analytics] - The analytics implementation in use.
  /// * [crashReporter] - The crash reporter in use.
  /// * [logger] - The logger in use.
  /// * [featureFlags] - The feature flags in use.
  /// * [session] - The session every micro app shares.
  /// * [keyValueStore] - The backing general store, unscoped.
  /// * [secureKeyValueStore] - The backing secure store, unscoped.
  /// * [devicePermissions] - The device permissions every micro app shares.
  /// * [appInfo] - The app information every micro app shares.
  const CoreServices({
    required this.analytics,
    required this.crashReporter,
    required this.logger,
    required this.featureFlags,
    required this.session,
    required this.keyValueStore,
    required this.secureKeyValueStore,
    required this.devicePermissions,
    required this.appInfo,
  });

  /// Analytics implementation in use, the host's or Core's default.
  final Analytics analytics;

  /// Crash reporter in use, the host's or Core's default.
  final CrashReporter crashReporter;

  /// Logger in use, the host's or Core's default.
  final AppLogger logger;

  /// Feature flags in use, the host's or Core's default.
  final FeatureFlags featureFlags;

  /// Session every micro app shares.
  final SessionContext session;

  /// Backing general store, which accepts any key.
  final KeyValueStore keyValueStore;

  /// Backing secure store, which accepts any key.
  final SecureKeyValueStore secureKeyValueStore;

  /// Device permissions every micro app shares.
  final DevicePermissions devicePermissions;

  /// App information every micro app shares.
  final AppInfo appInfo;
}
