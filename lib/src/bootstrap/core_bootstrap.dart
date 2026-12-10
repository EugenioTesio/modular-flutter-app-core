/// @docImport 'package:flutter/widgets.dart';
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'core_configuration.dart';
import 'core_runtime.dart';
import 'core_startup.dart';

/// Class that starts Core for one host, then hands the app to Flutter.
///
/// Use this as the first statement of `main` in the App Shell and in every
/// micro app example. Both run the same code; only the configuration
/// differs.
///
/// This is **not** a widget: the host never builds Core's app itself, and
/// never calls [WidgetsFlutterBinding.ensureInitialized] before it.
///
/// Built-in: it guards the whole startup in one error zone, starts the
/// host's cross-cutting implementations before anything else touches the
/// device, the network, or a micro app, and keeps the native splash screen
/// up until the first screen is ready.
///
/// Rules:
/// * The micro apps initialize in the configuration's order, each with its
///   own context.
/// * A failed startup is reported through crash reporting, handed to
///   `onStartupException`, and shows the host's startup exception screen, whose
///   retry starts Core again in the same zone.
/// * Outside release builds, a startup summary is logged once, without
///   credentials or personal data.
///
/// Usage from a micro app example:
/// ```dart
/// Future<void> main() async {
///   await CoreBootstrap.run(runApp, configuration: configuration);
/// }
/// ```
abstract final class CoreBootstrap {
  /// Starts Core, then passes the first screen to [runner].
  ///
  /// Parameters:
  /// * [runner] - Function that shows a root widget, normally Flutter's
  ///   [runApp]. A widget test passes `tester.pumpWidget`, and a host can
  ///   wrap the app before running it. Called again after a retry.
  /// * [configuration] - Everything the host gives Core.
  /// * [onStartupException] - Optional callback that receives every startup
  ///   exception, before the exception screen shows.
  ///
  /// Returns the [CoreRuntime] once [runner] has the app or the startup
  /// exception screen. Never throws: a failed startup shows that screen.
  static Future<CoreRuntime> run(
    FutureOr<void> Function(Widget app) runner, {
    required CoreConfiguration configuration,
    void Function(Object error, StackTrace stackTrace)? onStartupException,
  }) => CoreStartup.run(
    runner,
    configuration: configuration,
    onStartupException: onStartupException,
    isReleaseBuild: kReleaseMode,
  );
}
