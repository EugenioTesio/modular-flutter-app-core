import 'dart:async';

import 'package:foundations/foundations.dart';

import 'core_telemetry_keys.dart';

/// [Analytics] that one micro app calls, over the implementation Core uses.
///
/// Built-in: Core builds one per micro app. It adds the micro app's id under
/// [CoreTelemetryKeys.microAppId], and a failing implementation never fails
/// the micro app's call.
final class MicroAppAnalytics implements Analytics {
  /// Creates a micro app's analytics.
  ///
  /// Parameters:
  /// * [inner] - The implementation Core uses: the host's or Core's default.
  /// * [microAppId] - The micro app's id.
  const MicroAppAnalytics({required this.inner, required this.microAppId});

  /// Implementation that receives the calls.
  final Analytics inner;

  /// Id of the micro app this analytics belongs to.
  final String microAppId;

  @override
  Future<void> logEvent(
    String name, {
    Map<String, Object> properties = const {},
  }) => MicroAppTelemetry.guard(
    () => inner.logEvent(name, properties: _with(properties)),
  );

  @override
  Future<void> logScreenView(
    String screenName, {
    Map<String, Object> properties = const {},
  }) => MicroAppTelemetry.guard(
    () => inner.logScreenView(screenName, properties: _with(properties)),
  );

  Map<String, Object> _with(Map<String, Object> properties) => {
    ...properties,
    CoreTelemetryKeys.microAppId: microAppId,
  };
}

/// [CrashReporter] that one micro app calls, over the implementation Core
/// uses.
///
/// Built-in: Core builds one per micro app. It adds the micro app's id under
/// [CoreTelemetryKeys.microAppId], and a failing implementation never fails
/// the micro app's call.
final class MicroAppCrashReporter implements CrashReporter {
  /// Creates a micro app's crash reporter.
  ///
  /// Parameters:
  /// * [inner] - The implementation Core uses: the host's or Core's default.
  /// * [microAppId] - The micro app's id.
  const MicroAppCrashReporter({required this.inner, required this.microAppId});

  /// Implementation that receives the reports.
  final CrashReporter inner;

  /// Id of the micro app this crash reporter belongs to.
  final String microAppId;

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stackTrace, {
    String? reason,
    Map<String, Object> context = const {},
  }) => MicroAppTelemetry.guard(
    () => inner.recordError(
      error,
      stackTrace,
      reason: reason,
      context: {...context, CoreTelemetryKeys.microAppId: microAppId},
    ),
  );

  @override
  Future<void> setUserIdentifier(String? pseudonymousId) =>
      MicroAppTelemetry.guard(() => inner.setUserIdentifier(pseudonymousId));
}

/// [AppLogger] that one micro app calls, over the implementation Core uses.
///
/// Built-in: Core builds one per micro app. It adds the micro app's id under
/// [CoreTelemetryKeys.microAppId], and a failing implementation never fails
/// the micro app's call.
final class MicroAppLogger implements AppLogger {
  /// Creates a micro app's logger.
  ///
  /// Parameters:
  /// * [inner] - The implementation Core uses: the host's or Core's default.
  /// * [microAppId] - The micro app's id.
  const MicroAppLogger({required this.inner, required this.microAppId});

  /// Implementation that receives the entries.
  final AppLogger inner;

  /// Id of the micro app this logger belongs to.
  final String microAppId;

  @override
  void log(
    LogLevel level,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object> context = const {},
  }) {
    try {
      inner.log(
        level,
        message,
        error: error,
        stackTrace: stackTrace,
        context: {...context, CoreTelemetryKeys.microAppId: microAppId},
      );
    } on Object {
      // A broken logger must not break the micro app that logs.
    }
  }
}

/// [FeatureFlags] that one micro app reads, over the implementation Core
/// uses.
///
/// Built-in: Core builds one per micro app. A read that throws gives the
/// flag's default, and errors on [changes] are dropped.
final class MicroAppFeatureFlags implements FeatureFlags {
  /// Creates a micro app's feature flags.
  ///
  /// Parameters:
  /// * [inner] - The implementation Core uses: the host's or Core's default.
  const MicroAppFeatureFlags({required this.inner});

  /// Implementation that answers the reads.
  final FeatureFlags inner;

  @override
  T valueOf<T extends Object>(FeatureFlag<T> flag) {
    try {
      return inner.valueOf(flag);
    } on Object {
      return flag.defaultValue;
    }
  }

  @override
  Stream<void> get changes => inner.changes.handleError((Object _) {});
}

/// Exception isolation shared by the per-micro-app telemetry.
abstract final class MicroAppTelemetry {
  /// Runs [call], and drops whatever it throws or fails with.
  ///
  /// Parameters:
  /// * [call] - The call to the implementation.
  ///
  /// Completes once [call] completes. Never fails.
  static Future<void> guard(Future<void> Function() call) async {
    try {
      await call();
    } on Object {
      // A broken implementation must not break the micro app that calls it.
    }
  }
}
