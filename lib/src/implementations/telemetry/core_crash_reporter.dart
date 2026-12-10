/// @docImport '../../bootstrap/core_configuration.dart';
library;

import 'dart:async';

import 'package:foundations/foundations.dart';

import 'core_telemetry_keys.dart';
import 'core_telemetry_log.dart';

/// Crash reporter that logs each error, and sends nothing anywhere.
///
/// Use this to see in a micro app's example which errors it reports, and
/// the ones nothing caught: in the IDE's debug console or DevTools, or by
/// listening to [reports], for example from a debug screen or a test.
///
/// This is **not** a crash collector: nothing is stored or uploaded. The
/// App Shell passes its own crash reporter, such as one over Firebase
/// Crashlytics, to collect reports.
///
/// Built-in: [CoreConfiguration.crashReporter] defaults to one, so an
/// example passes nothing.
///
/// Rules:
/// * Each error logs one `crash` record through `dart:developer`'s `log`:
///   the error's type and message without the input it quotes, the reason,
///   the context, and the route of an uncaught error, then up to five stack
///   frames, Core's own frames left out. Nothing is logged in a release
///   build.
/// * An error reported with [CoreTelemetryKeys.uncaughtReason] is marked
///   `uncaught`. A framework error logs its type only, because the
///   framework prints its own report.
/// * [setUserIdentifier] logs nothing: Core's session record already shows
///   the id.
/// * [reports] carries the values as given, so keep it inside the app.
///
/// Usage from a micro app:
/// ```dart
/// await context.crashReporter.recordError(
///   error,
///   stackTrace,
///   reason: 'balance refresh failed',
/// );
/// // Logs: [crash] accounts sent StateError: … | reason: balance refresh failed
/// ```
final class CoreCrashReporter implements CrashReporter {
  /// Creates a logging crash reporter.
  CoreCrashReporter();

  final StreamController<CoreCrashReport> _reports =
      StreamController.broadcast();

  /// Stream of every error this crash reporter receives, in order. Each
  /// listener gets only what comes after it subscribes.
  Stream<CoreCrashReport> get reports => _reports.stream;

  /// Optional pseudonymous id that later reports carry; `null` until one is
  /// set, and after it is cleared.
  String? get userIdentifier => _userIdentifier;
  String? _userIdentifier;

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stackTrace, {
    String? reason,
    Map<String, Object> context = const {},
  }) async {
    CoreTelemetryLog.write(
      CoreTelemetryLog.crash(
        error: error,
        stackTrace: stackTrace,
        reason: reason,
        context: context,
      ),
    );
    if (_reports.isClosed) return;
    _reports.add(
      CoreCrashReport(
        error: error,
        stackTrace: stackTrace,
        reason: reason,
        context: context,
      ),
    );
  }

  @override
  Future<void> setUserIdentifier(String? pseudonymousId) async =>
      _userIdentifier = pseudonymousId;

  /// Closes [reports], without waiting for its listeners.
  ///
  /// Core never calls it: the instance belongs to the configuration. Later
  /// errors are still logged.
  Future<void> dispose() async => unawaited(_reports.close());
}

/// Value that describes one error that [CoreCrashReporter] received.
///
/// Use this to check in a test or a debug screen which errors were
/// reported.
///
/// This is **not** uploaded anywhere: it exists only in
/// [CoreCrashReporter.reports].
///
/// Usage from a micro app example's test:
/// ```dart
/// final uncaught = crashReporter.reports.where(
///   (report) => report.reason == CoreTelemetryKeys.uncaughtReason,
/// );
/// ```
final class CoreCrashReport {
  /// Creates a crash report.
  ///
  /// Parameters:
  /// * [error] - The reported error.
  /// * [stackTrace] - Optional stack trace of [error].
  /// * [reason] - Optional reason given with the error.
  /// * [context] - Optional context; defaults to empty.
  const CoreCrashReport({
    required this.error,
    this.stackTrace,
    this.reason,
    this.context = const {},
  });

  /// Reported error.
  final Object error;

  /// Optional stack trace of [error].
  final StackTrace? stackTrace;

  /// Optional reason given with the error;
  /// [CoreTelemetryKeys.uncaughtReason] for an error that nothing caught.
  final String? reason;

  /// Context as given, with Core's [CoreTelemetryKeys] for an error from a
  /// micro app or one that nothing caught.
  final Map<String, Object> context;
}
