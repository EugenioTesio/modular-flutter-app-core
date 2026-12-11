import 'dart:async';

/// The one error zone that guards a whole Core startup and the app it runs.
///
/// Rules:
/// * [run] creates the zone first, and runs the body inside it, so every
///   callback the startup or a micro app registers runs there too.
/// * The returned future completes through a completer created outside the
///   zone, so a caller in another zone receives the result.
/// * Errors that nothing caught go to the handler, which hands them to
///   crash reporting, also while the startup still runs.
/// * Printed lines, from `print` or `debugPrint` by any code inside the
///   zone, pass through unchanged, unless the zone drops them all, as in a
///   release build of the production environment.
abstract final class CoreGuardedZone {
  /// Runs [body] in a new guarded zone, and returns its result.
  ///
  /// Parameters:
  /// * [body] - The startup, run inside the zone.
  /// * [onUncaught] - Function that receives each error nothing caught.
  /// * [dropsPrints] - Optional flag that drops every printed line; defaults
  ///   to `false`.
  ///
  /// Fails only with what [body] fails with before it completes.
  static Future<T> run<T>(
    Future<T> Function() body, {
    required void Function(Object error, StackTrace stackTrace) onUncaught,
    bool dropsPrints = false,
  }) {
    final result = Completer<T>();
    runZonedGuarded(
      () => body().then(result.complete, onError: result.completeError),
      onUncaught,
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) {
          if (!dropsPrints) parent.print(zone, line);
        },
      ),
    );
    return result.future;
  }
}
