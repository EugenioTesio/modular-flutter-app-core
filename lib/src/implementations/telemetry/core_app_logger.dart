/// @docImport '../../bootstrap/core_configuration.dart';
library;

import 'dart:async';

import 'package:foundations/foundations.dart';

import 'core_telemetry_keys.dart';
import 'core_telemetry_log.dart';

/// Logger that writes each entry to `dart:developer`'s log.
///
/// Use this to read a micro app's log entries in its example: in the IDE's
/// debug console or DevTools, or by listening to [entries], for example
/// from a debug screen or a test.
///
/// This is **not** a log store: entries are not kept. The App Shell passes
/// its own logger to keep or ship entries.
///
/// Built-in: [CoreConfiguration.logger] defaults to one, so an example
/// passes nothing.
///
/// Rules:
/// * Each entry, at every level, logs one `log` record, named after the
///   calling micro app, or `host`. Nothing is logged in a release build.
/// * Credential fields in the logged context are masked, and the error is
///   logged on its own line without the input it quotes. [entries] carries
///   the values as given, so keep it inside the app.
///
/// Usage from a micro app:
/// ```dart
/// context.logger.info('balances loaded', context: {'count': 3});
/// // Logs: [log] accounts sent info balances loaded {count: 3}
/// ```
final class CoreAppLogger implements AppLogger {
  /// Creates a logger that writes to `dart:developer`'s log.
  CoreAppLogger();

  final StreamController<CoreLogEntry> _entries = StreamController.broadcast();

  /// Stream of every entry this logger receives, in order. Each listener
  /// gets only what comes after it subscribes.
  Stream<CoreLogEntry> get entries => _entries.stream;

  @override
  void log(
    LogLevel level,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object> context = const {},
  }) {
    CoreTelemetryLog.write(
      CoreTelemetryLog.log(
        level: level,
        message: message,
        error: error,
        context: context,
      ),
    );
    if (_entries.isClosed) return;
    _entries.add(
      CoreLogEntry(
        level: level,
        message: message,
        error: error,
        stackTrace: stackTrace,
        context: context,
      ),
    );
  }

  /// Closes [entries], without waiting for its listeners.
  ///
  /// Core never calls it: the instance belongs to the configuration. Later
  /// entries are still logged.
  Future<void> dispose() async => unawaited(_entries.close());
}

/// Value that describes one entry that [CoreAppLogger] received.
///
/// Use this to check in a test or a debug screen what a micro app logged.
///
/// This is **not** kept anywhere: it exists only in [CoreAppLogger.entries].
///
/// Usage from a micro app example's test:
/// ```dart
/// final warnings = logger.entries.where(
///   (entry) => entry.level == LogLevel.warning,
/// );
/// ```
final class CoreLogEntry {
  /// Creates a log entry.
  ///
  /// Parameters:
  /// * [level] - The entry's level.
  /// * [message] - The entry's message.
  /// * [error] - Optional error of the entry.
  /// * [stackTrace] - Optional stack trace of [error].
  /// * [context] - Optional context; defaults to empty.
  const CoreLogEntry({
    required this.level,
    required this.message,
    this.error,
    this.stackTrace,
    this.context = const {},
  });

  /// Level of the entry.
  final LogLevel level;

  /// Message of the entry.
  final String message;

  /// Optional error of the entry.
  final Object? error;

  /// Optional stack trace of [error].
  final StackTrace? stackTrace;

  /// Context as given, with Core's [CoreTelemetryKeys.microAppId] for an
  /// entry from a micro app.
  final Map<String, Object> context;
}
