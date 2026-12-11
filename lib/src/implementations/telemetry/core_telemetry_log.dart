import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:foundations/foundations.dart';

import '../../console/core_console.dart';
import '../../console/core_console_line.dart';
import '../../console/core_credential_masker.dart';
import '../../console/core_quoted_input_scrubber.dart';
import 'core_telemetry_keys.dart';

/// Log records of Core's default analytics, crash reporting, logging, and
/// feature flags implementations.
///
/// This is **not** exported: the defaults build their records here, and
/// tests check the records here.
///
/// Built-in: [write] logs through `dart:developer`'s `log`, under the name
/// [CoreConsole.logName], in every build except a release build. Inside a
/// zone that holds a function under [sinkKey], the records go to that
/// function instead, so a test can read them.
abstract final class CoreTelemetryLog {
  /// Zone key under which a test puts a `void Function(String record)` that
  /// receives the records instead of `dart:developer`'s `log`.
  static const sinkKey = #coreTelemetryLogSink;

  /// Number of stack frames a crash record keeps, Core's own frames left
  /// out.
  static const stackFrameCount = 5;

  /// Logs [line] as one masked record, except in a release build.
  ///
  /// Parameters:
  /// * [line] - The record to log.
  static void write(CoreConsoleLine line) {
    if (kReleaseMode) return;
    final record = recordOf(line);
    switch (Zone.current[sinkKey]) {
      case final void Function(String record) sink:
        sink(record);
      case _:
        CoreConsole.log(record);
    }
  }

  /// Returns [line] as it is logged, with every JWT masked.
  ///
  /// Parameters:
  /// * [line] - The record to format.
  static String recordOf(CoreConsoleLine line) =>
      CoreCredentialMasker.maskJwts(line.format());

  /// Returns the record of an analytics event or screen view.
  ///
  /// Parameters:
  /// * [isScreenView] - Whether the call was a screen view.
  /// * [name] - The event or screen name.
  /// * [properties] - The call's properties, Core's keys included.
  static CoreConsoleLine analytics({
    required bool isScreenView,
    required String name,
    required Map<String, Object> properties,
  }) => CoreConsoleLine(
    tag: CoreConsoleTag.analytics,
    owner: _ownerOf(properties),
    direction: CoreConsoleDirection.sent,
    details:
        '${isScreenView ? 'screen' : 'event'} $name${_described(properties)}',
  );

  /// Returns the record of a log entry.
  ///
  /// Parameters:
  /// * [level] - The entry's level.
  /// * [message] - The entry's message.
  /// * [error] - Optional error of the entry.
  /// * [context] - The entry's context, Core's keys included.
  static CoreConsoleLine log({
    required LogLevel level,
    required String message,
    Object? error,
    required Map<String, Object> context,
  }) => CoreConsoleLine(
    tag: CoreConsoleTag.log,
    owner: _ownerOf(context),
    direction: CoreConsoleDirection.sent,
    details: '${level.name} $message${_described(context)}',
    continuation: [
      if (error != null) 'error: ${CoreQuotedInputScrubber.describe(error)}',
    ],
  );

  /// Returns the record of a reported error.
  ///
  /// Parameters:
  /// * [error] - The reported error.
  /// * [stackTrace] - Optional stack trace of [error].
  /// * [reason] - Optional reason given with the error.
  /// * [context] - The report's context, Core's keys included.
  ///
  /// An error reported with [CoreTelemetryKeys.uncaughtReason] is marked
  /// `uncaught`. A framework error shows its type only, because the
  /// framework prints its own report.
  static CoreConsoleLine crash({
    required Object error,
    StackTrace? stackTrace,
    String? reason,
    required Map<String, Object> context,
  }) {
    final owner = _ownerOf(context);
    final isFramework = error is FlutterError;
    final isUncaught = reason == CoreTelemetryKeys.uncaughtReason;
    final own = _ownValues(context);
    final details = StringBuffer(
      isFramework ? 'FlutterError' : CoreQuotedInputScrubber.describe(error),
    );
    if (reason != null && !isUncaught) details.write(' | reason: $reason');
    if (own.isNotEmpty) {
      details.write(' | context: ${CoreConsole.describeBody(own)}');
    }
    if (context[CoreTelemetryKeys.route] case final Object route) {
      details.write(' | route: $route ($owner)');
    }
    return CoreConsoleLine(
      tag: CoreConsoleTag.crash,
      owner: owner,
      direction: CoreConsoleDirection.sent,
      details: details.toString(),
      marks: [if (isUncaught) CoreConsoleMark.uncaught],
      continuation: isFramework || stackTrace == null
          ? const []
          : _framesOf(stackTrace),
    );
  }

  /// Returns the record of a feature flag change or fallback.
  ///
  /// Parameters:
  /// * [details] - What happened to the flag.
  static CoreConsoleLine flags(String details) => CoreConsoleLine(
    tag: CoreConsoleTag.flags,
    owner: CoreConsoleLine.hostOwner,
    direction: CoreConsoleDirection.received,
    details: details,
  );

  /// Returns the micro app id in [values], or `host` when there is none.
  static String _ownerOf(Map<String, Object> values) =>
      switch (values[CoreTelemetryKeys.microAppId]) {
        final String id => id,
        _ => CoreConsoleLine.hostOwner,
      };

  /// Returns [values] without the keys Core adds.
  static Map<String, Object> _ownValues(Map<String, Object> values) => {
    for (final MapEntry(:key, :value) in values.entries)
      if (key != CoreTelemetryKeys.microAppId && key != CoreTelemetryKeys.route)
        key: value,
  };

  /// Returns [values] without Core's keys, masked, after a space; or
  /// nothing when no value is left.
  static String _described(Map<String, Object> values) {
    final own = _ownValues(values);
    return own.isEmpty ? '' : ' ${CoreConsole.describeBody(own)}';
  }

  static List<String> _framesOf(StackTrace stackTrace) => stackTrace
      .toString()
      .split('\n')
      .map((frame) => frame.trim())
      .where((frame) => frame.isNotEmpty && !frame.contains('package:core/'))
      .take(stackFrameCount)
      .toList();
}
