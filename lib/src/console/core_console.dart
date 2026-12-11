import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:foundations/foundations.dart';

import 'core_console_line.dart';
import 'core_credential_masker.dart';

/// Sink that logs Core's console records for one bootstrap.
///
/// Use this inside Core: every part that logs receives the bootstrap's
/// console and hands it one [CoreConsoleLine] per event.
///
/// This is **not** exported, has no options, and there is no global
/// console: each bootstrap builds its own.
///
/// Built-in:
/// * It logs through `dart:developer`'s `log`, under the name [logName],
///   one call per record, so records show in DevTools and in the IDE's debug
///   console. Tests pass their own sink.
/// * It logs nothing in a release build of the production environment.
/// * It hands out call ids, unique within this console.
/// * It masks every JWT in every record, and its helpers mask headers and
///   bodies, and shorten long values to [maxBodyLength] characters.
final class CoreConsole {
  /// Creates a console.
  ///
  /// Parameters:
  /// * [environment] - The environment the host runs in.
  /// * [isReleaseBuild] - Optional flag for a release build; defaults to
  ///   [kReleaseMode]. Tests set it to check the release behavior.
  /// * [sink] - Optional function that receives each record; defaults to
  ///   [log]. Tests pass one that collects the records.
  CoreConsole({
    required this.environment,
    this.isReleaseBuild = kReleaseMode,
    void Function(String record)? sink,
  }) : _sink = sink ?? log;

  /// Name that every record carries in `dart:developer`'s log.
  static const logName = 'core';

  /// Number of characters a body or a value keeps before it is cut.
  static const maxBodyLength = 1000;

  /// Environment the host runs in.
  final AppInfoEnvironment environment;

  /// Whether this is a release build.
  final bool isReleaseBuild;

  final void Function(String record) _sink;

  int _lastCallId = 0;

  /// Whether the console logs at all: `false` only in a release build of
  /// the production environment.
  bool get isOn =>
      !(isReleaseBuild && environment == AppInfoEnvironment.production);

  /// Returns a new call id, unique within this console.
  int nextCallId() => ++_lastCallId;

  /// Logs [line] as one record, unless the console is off.
  ///
  /// Parameters:
  /// * [line] - The record to log.
  ///
  /// Masks every JWT in the record first. Never throws: a sink that throws
  /// is ignored, so logging never breaks the app.
  void emit(CoreConsoleLine line) {
    if (!isOn) return;
    final record = CoreCredentialMasker.maskJwts(line.format());
    try {
      _sink(record);
    } on Object {
      // Logging is diagnostics only. A broken sink must not break a call.
    }
  }

  /// Logs [record] through `dart:developer`'s `log`, under [logName].
  ///
  /// Parameters:
  /// * [record] - The formatted record.
  static void log(String record) => developer.log(record, name: logName);

  /// Returns [body] as logged: masked, compact, and shortened.
  ///
  /// Parameters:
  /// * [body] - A decoded body or a value, such as a map of parameters.
  ///
  /// Maps print as `{key: value}` and lists as `[a, b]`, with strings
  /// unquoted. Text longer than [maxBodyLength] is cut and ends in
  /// `… (+N chars)`.
  static String describeBody(Object? body) =>
      shorten(CoreConsoleValues.compact(CoreCredentialMasker.maskBody(body)));

  /// Returns [headers] as logged, with credentials and API headers masked.
  ///
  /// Parameters:
  /// * [headers] - The headers of a request or a response.
  /// * [apiHeaderNames] - Optional names of the host's headers; defaults to
  ///   none.
  static String describeHeaders(
    Map<String, String> headers, {
    Set<String> apiHeaderNames = const {},
  }) => CoreConsoleValues.compact(
    CoreCredentialMasker.maskHeaders(headers, apiHeaderNames: apiHeaderNames),
  );

  /// Returns [text] cut to [maxBodyLength] characters, followed by
  /// ` … (+N chars)` when anything was cut.
  ///
  /// Parameters:
  /// * [text] - The text to shorten.
  static String shorten(String text) {
    if (text.length <= maxBodyLength) return text;
    return '${text.substring(0, maxBodyLength)} '
        '… (+${text.length - maxBodyLength} chars)';
  }
}

/// Formatting of values in console records.
abstract final class CoreConsoleValues {
  /// Returns [value] in the compact form that console records use.
  ///
  /// Parameters:
  /// * [value] - Any value.
  ///
  /// Maps print as `{key: value, …}`, lists as `[a, b]`, strings without
  /// quotes, and other values with their `toString`. Never throws.
  static String compact(Object? value) => switch (value) {
    Map<Object?, Object?>() =>
      '{${value.entries.map((entry) => '${entry.key}: ${compact(entry.value)}').join(', ')}}',
    Iterable<Object?>() => '[${value.map(compact).join(', ')}]',
    _ => '$value',
  };
}
