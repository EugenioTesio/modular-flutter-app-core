/// @docImport 'core_configuration.dart';
/// @docImport 'core_injector_overrides.dart';
library;

/// Type of the host that starts Core, which decides whether a micro app's
/// context and capabilities can be replaced.
///
/// Use this as [CoreConfiguration.hostType]: the App Shell passes
/// [appShell], and each micro app's example project passes [example].
///
/// This is **not** the environment: the App Shell and an example both run
/// in development, staging, or production.
///
/// Built-in: Core registers each micro app's `MicroAppContext`, and each of
/// its 12 capabilities, in `Injector.I` under the micro app's id, whichever
/// the type.
///
/// Rules:
/// * [appShell]: overriding or unregistering a micro app's context or one
///   of its capabilities has no effect and logs a warning, and
///   [CoreConfiguration.overrides] is ignored with a warning.
/// * [example]: [CoreConfiguration.overrides] replaces capabilities before
///   the micro apps start, and a micro app can replace its own at runtime.
///
/// Usage from a micro app example:
/// ```dart
/// final configuration = CoreConfiguration(
///   hostType: CoreHostType.example,
///   microApps: [TransfersMicroApp()],
///   // …
/// );
/// ```
enum CoreHostType {
  /// The App Shell, where every micro app's context is locked.
  appShell,

  /// A micro app's example project, where overrides take effect.
  example,
}
