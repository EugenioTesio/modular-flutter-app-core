/// Keys that Core adds to the properties and context it hands to analytics,
/// crash reporting, and logging implementations.
///
/// Use this in the App Shell's implementations to read the calling micro
/// app, for example to set it as a vendor's custom key.
///
/// This is **not** a list of keys a micro app may use: a micro app's own
/// value under one of these keys is replaced by Core's.
///
/// Built-in: Core adds [microAppId] to every call a micro app makes, and
/// [route] to the context of an error that nothing caught, reported with
/// [uncaughtReason].
///
/// Usage from the App Shell's analytics implementation:
/// ```dart
/// final microAppId = properties[CoreTelemetryKeys.microAppId];
/// ```
abstract final class CoreTelemetryKeys {
  /// Key that holds the id of the micro app that made the call.
  static const microAppId = 'micro_app_id';

  /// Key that holds the route pattern shown when an uncaught error happened.
  static const route = 'route';

  /// Reason that Core gives an error that nothing caught.
  static const uncaughtReason = 'uncaught';
}
