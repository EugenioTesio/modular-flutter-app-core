import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:foundations/foundations.dart';

import '../../console/core_console.dart';
import '../../console/core_console_line.dart';
import '../../console/core_quoted_input_scrubber.dart';
import 'core_telemetry_keys.dart';

/// [Analytics] that one micro app calls, over the implementation Core uses.
///
/// Built-in: Core builds one per micro app. It adds the micro app's id under
/// [CoreTelemetryKeys.microAppId], and a failing implementation never fails
/// the micro app's call; [warnings] prints the first failure of each method.
final class MicroAppAnalytics implements Analytics {
  /// Creates a micro app's analytics.
  ///
  /// Parameters:
  /// * [inner] - The implementation Core uses: the host's or Core's default.
  /// * [microAppId] - The micro app's id.
  /// * [warnings] - Optional warnings of this bootstrap; without them,
  ///   failures are dropped silently.
  const MicroAppAnalytics({
    required this.inner,
    required this.microAppId,
    this.warnings,
  });

  /// Implementation that receives the calls.
  final Analytics inner;

  /// Id of the micro app this analytics belongs to.
  final String microAppId;

  /// Optional warnings that print the first failure of each method.
  final MicroAppTelemetryWarnings? warnings;

  @override
  Future<void> logEvent(
    String name, {
    Map<String, Object> properties = const {},
  }) => MicroAppTelemetry.guard(
    () => inner.logEvent(name, properties: _with(properties)),
    onFailure: (error) =>
        warnings?.implementationFailed(inner, 'logEvent', error),
  );

  @override
  Future<void> logScreenView(
    String screenName, {
    Map<String, Object> properties = const {},
  }) => MicroAppTelemetry.guard(
    () => inner.logScreenView(screenName, properties: _with(properties)),
    onFailure: (error) =>
        warnings?.implementationFailed(inner, 'logScreenView', error),
  );

  Map<String, Object> _with(Map<String, Object> properties) => {
    ...properties,
    CoreTelemetryKeys.microAppId: microAppId,
  };
}

/// [CrashReporter] that one micro app calls, over the implementation Core
/// uses.
///
/// Built-in: Core builds one per micro app, and the container reports a
/// failing `initialize` or `dispose` through it too.
///
/// Rules:
/// * Each error is scrubbed of the input it quotes, through
///   [CoreQuotedInputScrubber], before it reaches the implementation.
/// * The micro app's id goes under [CoreTelemetryKeys.microAppId]. The
///   reason and context travel with that one report only, and a `null`
///   stack trace is passed on as given.
/// * [setUserIdentifier] is ignored, because only Core sets the user
///   identifier; debug builds print a warning the first time.
/// * A failing implementation never fails the micro app's call; [warnings]
///   prints the first failure of each method.
final class MicroAppCrashReporter implements CrashReporter {
  /// Creates a micro app's crash reporter.
  ///
  /// Parameters:
  /// * [inner] - The implementation Core uses: the host's or Core's default.
  /// * [microAppId] - The micro app's id.
  /// * [warnings] - Optional warnings of this bootstrap; without them,
  ///   failures and ignored calls are dropped silently.
  const MicroAppCrashReporter({
    required this.inner,
    required this.microAppId,
    this.warnings,
  });

  /// Implementation that receives the reports.
  final CrashReporter inner;

  /// Id of the micro app this crash reporter belongs to.
  final String microAppId;

  /// Optional warnings that print the first failure of each method.
  final MicroAppTelemetryWarnings? warnings;

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stackTrace, {
    String? reason,
    Map<String, Object> context = const {},
  }) => MicroAppTelemetry.guard(
    () => inner.recordError(
      CoreQuotedInputScrubber.scrub(error, stackTrace ?? StackTrace.current),
      stackTrace,
      reason: reason,
      context: {...context, CoreTelemetryKeys.microAppId: microAppId},
    ),
    onFailure: (exception) =>
        warnings?.implementationFailed(inner, 'recordError', exception),
  );

  /// Ignores the call, because only Core sets the user identifier.
  ///
  /// Parameters:
  /// * [pseudonymousId] - Ignored.
  ///
  /// Debug builds print a warning the first time a micro app calls it.
  @override
  Future<void> setUserIdentifier(String? pseudonymousId) async {
    if (kDebugMode) warnings?.userIdentifierIgnored(microAppId);
  }
}

/// [AppLogger] that one micro app calls, over the implementation Core uses.
///
/// Built-in: Core builds one per micro app. It adds the micro app's id under
/// [CoreTelemetryKeys.microAppId], and a failing implementation never fails
/// the micro app's call; [warnings] prints the first failure.
final class MicroAppLogger implements AppLogger {
  /// Creates a micro app's logger.
  ///
  /// Parameters:
  /// * [inner] - The implementation Core uses: the host's or Core's default.
  /// * [microAppId] - The micro app's id.
  /// * [warnings] - Optional warnings of this bootstrap; without them,
  ///   failures are dropped silently.
  const MicroAppLogger({
    required this.inner,
    required this.microAppId,
    this.warnings,
  });

  /// Implementation that receives the entries.
  final AppLogger inner;

  /// Id of the micro app this logger belongs to.
  final String microAppId;

  /// Optional warnings that print the first failure.
  final MicroAppTelemetryWarnings? warnings;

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
    } on Object catch (error) {
      // A broken logger must not break the micro app that logs.
      warnings?.implementationFailed(inner, 'log', error);
    }
  }
}

/// [FeatureFlags] that one micro app reads, over the implementation Core
/// uses.
///
/// Built-in: Core builds one per micro app. A read never waits, a read that
/// throws gives the flag's default, and errors on [changes] are dropped;
/// [warnings] prints the first failure of each.
final class MicroAppFeatureFlags implements FeatureFlags {
  /// Creates a micro app's feature flags.
  ///
  /// Parameters:
  /// * [inner] - The implementation Core uses: the host's or Core's default.
  /// * [warnings] - Optional warnings of this bootstrap; without them,
  ///   failures are dropped silently.
  const MicroAppFeatureFlags({required this.inner, this.warnings});

  /// Implementation that answers the reads.
  final FeatureFlags inner;

  /// Optional warnings that print the first failure of each member.
  final MicroAppTelemetryWarnings? warnings;

  @override
  T valueOf<T extends Object>(FeatureFlag<T> flag) {
    try {
      return inner.valueOf(flag);
    } on Object catch (error) {
      warnings?.implementationFailed(inner, 'valueOf', error);
      return flag.defaultValue;
    }
  }

  @override
  Stream<void> get changes => inner.changes.handleError(
    (Object error) => warnings?.implementationFailed(inner, 'changes', error),
  );
}

/// Exception isolation shared by the per-micro-app telemetry.
abstract final class MicroAppTelemetry {
  /// Runs [call], and drops whatever it throws or fails with.
  ///
  /// Parameters:
  /// * [call] - The call to the implementation.
  /// * [onFailure] - Optional function that receives what [call] threw or
  ///   failed with.
  ///
  /// Completes once [call] completes. Never fails.
  static Future<void> guard(
    Future<void> Function() call, {
    void Function(Object error)? onFailure,
  }) async {
    try {
      await call();
    } on Object catch (error) {
      // A broken implementation must not break the micro app that calls it.
      try {
        onFailure?.call(error);
      } on Object {
        // Warnings are diagnostics only.
      }
    }
  }
}

/// Warnings that one bootstrap prints about the telemetry implementations
/// its micro apps call.
///
/// Built-in: Core creates one per startup attempt, shared by every micro
/// app's analytics, crash reporter, logger, and feature flags.
///
/// Rules:
/// * The first failure of each implementation and method prints one `log`
///   warning from `host`, naming the implementation's type, the method, and
///   the error's type only, never its message. Later failures of the same
///   method print nothing.
/// * A micro app's call to set the user identifier prints one `crash`
///   warning per micro app.
final class MicroAppTelemetryWarnings {
  /// Creates the warnings of one bootstrap.
  ///
  /// Parameters:
  /// * [console] - The console the warnings go to.
  MicroAppTelemetryWarnings({required this.console});

  /// Console the warnings go to.
  final CoreConsole console;

  final Set<String> _printed = {};

  /// Prints a warning the first time [method] of [implementation] fails.
  ///
  /// Parameters:
  /// * [implementation] - The implementation that failed.
  /// * [method] - The name of the method that failed, such as `logEvent`.
  /// * [error] - What it threw or failed with; only its type is printed.
  void implementationFailed(
    Object implementation,
    String method,
    Object error,
  ) {
    final name = '${implementation.runtimeType}.$method';
    if (!_printed.add(name)) return;
    console.emit(
      CoreConsoleLine(
        tag: CoreConsoleTag.log,
        owner: CoreConsoleLine.hostOwner,
        details:
            'WARNING $name failed with ${error.runtimeType}; '
            'later failures are not printed',
      ),
    );
  }

  /// Prints a warning the first time [microAppId] sets the user identifier.
  ///
  /// Parameters:
  /// * [microAppId] - The micro app that called.
  void userIdentifierIgnored(String microAppId) {
    if (!_printed.add('$microAppId.setUserIdentifier')) return;
    console.emit(
      CoreConsoleLine(
        tag: CoreConsoleTag.crash,
        owner: microAppId,
        details:
            'WARNING setUserIdentifier ignored: only Core sets the user '
            'identifier',
      ),
    );
  }
}
