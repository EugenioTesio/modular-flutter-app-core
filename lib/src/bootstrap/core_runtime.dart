/// @docImport 'core_bootstrap.dart';
library;

/// Value that names the stage a [CoreRuntime] is in.
///
/// Use this in a host's test, or in an example's debug screen, to check
/// whether Core started, failed, or was torn down.
///
/// This is **not** the session: a running Core may have a signed-out user.
///
/// Built-in: Core moves the runtime from [starting] to [running] or
/// [failed], back to [starting] on a retry, and to [disposed] once torn down.
///
/// Usage from a host's test:
/// ```dart
/// final runtime = await CoreBootstrap.run(
///   tester.pumpWidget,
///   configuration: configuration,
/// );
/// expect(runtime.state, CoreRuntimeState.running);
/// ```
enum CoreRuntimeState {
  /// Startup runs; the runner has nothing yet, so the native splash shows.
  starting,

  /// The runner has the app.
  running,

  /// Startup failed; the runner has the host's startup exception screen.
  failed,

  /// The runtime was torn down.
  disposed,
}

/// Handle on the Core that [CoreBootstrap.run] started for one host.
///
/// Use this in tests, and in examples that start Core again, to tear the
/// previous one down first.
///
/// This is **not** a service locator: it gives access to nothing a micro
/// app uses. Micro apps read their context and capabilities from
/// `Injector.I`, under their id.
///
/// Built-in: a retry from the startup exception screen runs on the same
/// handle, so [dispose] always tears down whatever runs now.
///
/// Rules:
/// * [dispose] runs the micro apps' teardown in reverse order, then
///   releases Core's own resources and disposes the host's cross-cutting
///   implementations in reverse start order.
/// * Calling [dispose] again does nothing.
///
/// Usage from a host's test:
/// ```dart
/// final runtime = await CoreBootstrap.run(
///   tester.pumpWidget,
///   configuration: configuration,
/// );
/// addTearDown(runtime.dispose);
/// ```
abstract interface class CoreRuntime {
  /// Stage the runtime is in.
  CoreRuntimeState get state;

  /// Tears down the micro apps in reverse order, then Core's own resources.
  ///
  /// Completes once everything is released. Never throws: each exception is
  /// reported, and the rest still runs. Calling it again does nothing.
  Future<void> dispose();
}
