import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../console/core_quoted_input_scrubber.dart';

/// Function that receives each uncaught error once, already scrubbed of the
/// input it quotes.
typedef CoreUncaughtErrorCallback = void Function(
  Object error,
  StackTrace stackTrace,
);

/// Error hooks of one Core bootstrap: framework errors, platform dispatcher
/// errors, and the isolate's own errors.
///
/// Built-in: `CoreStartup` creates one before its guarded zone, hands the
/// zone's uncaught errors to [report], and calls [install] as the first
/// startup step and [dispose] when the runtime is disposed.
///
/// Rules:
/// * A framework error is presented with `FlutterError.presentError`,
///   unless [presentsFrameworkErrors] is `false`, then reported as a
///   [FlutterError].
/// * A platform dispatcher error is reported, and the hook returns `true`,
///   so the runtime prints nothing more.
/// * An isolate error arrives as text, and is reported as a [RemoteError].
/// * The last [rememberedErrorCount] errors are remembered, so an error
///   that reaches two hooks, or a hook and the zone, is reported once.
/// * Every error is scrubbed through [CoreQuotedInputScrubber] before it
///   reaches [onUncaught].
/// * [dispose] puts the saved hooks back when this capture's hooks are
///   still installed. When a newer capture replaced them, this capture's
///   hooks pass every error through to the hooks it saved instead, so
///   captures can be disposed in any order.
final class CoreErrorCapture {
  /// Creates an error capture.
  ///
  /// Parameters:
  /// * [onUncaught] - Function that receives each uncaught error once.
  /// * [presentsFrameworkErrors] - Whether framework errors are also
  ///   presented on the console; `false` in a release build of the
  ///   production environment.
  CoreErrorCapture({
    required this.onUncaught,
    required this.presentsFrameworkErrors,
  });

  /// How many recently reported errors are remembered to skip repeats.
  static const rememberedErrorCount = 20;

  /// Function that receives each uncaught error once.
  final CoreUncaughtErrorCallback onUncaught;

  /// Whether framework errors are also presented on the console.
  final bool presentsFrameworkErrors;

  final List<Object> _recent = [];
  FlutterExceptionHandler? _savedFlutterHandler;
  ErrorCallback? _savedPlatformHandler;
  RawReceivePort? _isolatePort;
  bool _installed = false;
  bool _disposed = false;

  /// Whether the hooks are installed and not yet disposed.
  bool get isActive => _installed && !_disposed;

  /// Saves the current hooks, and installs this capture's.
  ///
  /// Does nothing when already installed or disposed.
  void install() {
    if (_installed || _disposed) return;
    _installed = true;
    _savedFlutterHandler = FlutterError.onError;
    _savedPlatformHandler = PlatformDispatcher.instance.onError;
    FlutterError.onError = _onFlutterError;
    PlatformDispatcher.instance.onError = _onPlatformError;
    final port = _isolatePort = RawReceivePort(handleIsolateMessage);
    Isolate.current.addErrorListener(port.sendPort);
  }

  /// Reports [error] as uncaught, unless it was reported recently.
  ///
  /// Parameters:
  /// * [error] - The error nothing caught.
  /// * [stackTrace] - Its stack trace.
  ///
  /// Never throws.
  void report(Object error, StackTrace stackTrace) {
    if (_seen(error)) return;
    _remember(error);
    try {
      onUncaught(CoreQuotedInputScrubber.scrub(error, stackTrace), stackTrace);
    } on Object {
      // Reporting must never raise another uncaught error.
    }
  }

  /// Handles one message of the isolate error listener: a list that holds
  /// the error's text and its stack trace's text.
  ///
  /// Parameters:
  /// * [message] - The listener's message.
  void handleIsolateMessage(Object? message) {
    if (_disposed) return;
    if (message case [final Object? text, final Object? stack]) {
      final error = RemoteError('$text', '${stack ?? ''}');
      report(error, error.stackTrace);
    }
  }

  /// Puts the saved hooks back, or turns this capture's into pass-throughs
  /// when a newer capture replaced them, and stops the isolate listener.
  ///
  /// Does nothing when already disposed.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (!_installed) return;
    if (FlutterError.onError == _onFlutterError) {
      FlutterError.onError = _savedFlutterHandler;
    }
    if (PlatformDispatcher.instance.onError == _onPlatformError) {
      PlatformDispatcher.instance.onError = _savedPlatformHandler;
    }
    final port = _isolatePort;
    if (port != null) {
      Isolate.current.removeErrorListener(port.sendPort);
      port.close();
    }
    _isolatePort = null;
    _recent.clear();
  }

  void _onFlutterError(FlutterErrorDetails details) {
    if (_disposed) {
      _savedFlutterHandler?.call(details);
      return;
    }
    if (presentsFrameworkErrors) FlutterError.presentError(details);
    final exception = details.exception;
    if (_seen(exception)) return;
    _remember(exception);
    final error = exception is FlutterError
        ? exception
        : FlutterError(CoreQuotedInputScrubber.describe(exception));
    try {
      onUncaught(error, details.stack ?? StackTrace.empty);
    } on Object {
      // Reporting must never raise another uncaught error.
    }
  }

  bool _onPlatformError(Object error, StackTrace stackTrace) {
    if (_disposed) {
      return _savedPlatformHandler?.call(error, stackTrace) ?? false;
    }
    report(error, stackTrace);
    return true;
  }

  bool _seen(Object error) => _recent.any(
    (recent) =>
        identical(recent, error) ||
        (error is RemoteError && '$recent' == error.toString()),
  );

  void _remember(Object error) {
    _recent.add(error);
    if (_recent.length > rememberedErrorCount) _recent.removeAt(0);
  }
}
