/// @docImport 'package:foundations/foundations.dart';
library;

import 'package:flutter/widgets.dart';

/// Function that builds the screen shown when startup fails.
///
/// Use this to give the host's own startup exception screen, in its own design
/// and with its own translated texts, as the required `startupExceptionBuilder`
/// parameter of Core's configuration.
///
/// This is **not** called for errors after startup: those go to crash
/// reporting, and the app keeps running.
///
/// Built-in: Core has no screen or texts of its own. It calls this builder
/// inside an app with the host's localization delegates, supported locales,
/// theme, and brand, so the screen can use the host's texts and the Design
/// System. When `retry` is called, Core tears down what started and runs the
/// whole startup again.
///
/// Rules:
/// * `details` is the error's type and message, with credentials and quoted
///   input removed, outside release builds. In a release build it is `null`,
///   because the details can name internals.
/// * The error has already been reported to crash reporting and printed.
///
/// Usage from a host:
/// ```dart
/// startupExceptionBuilder: (context, details, retry) =>
///     StartupExceptionScreen(details: details, onRetry: retry),
/// ```
typedef CoreStartupExceptionBuilder = Widget Function(
  BuildContext context,
  String? details,
  VoidCallback retry,
);

/// Function that builds the screen shown for a location that no route
/// matches.
///
/// Use this to give the host's own not-found screen, in its own design and
/// with its own translated texts, as the required `notFoundBuilder`
/// parameter of Core's configuration.
///
/// This is **not** called when a micro app navigates to an unknown path in
/// code: the navigator returns a [RouteNotFoundException] in an `Err` for
/// that instead.
///
/// Built-in: Core has no screen or texts of its own. It calls this builder
/// inside the running app, so the screen has the host's texts, theme, and
/// brand, and can navigate back to the app's first screen.
///
/// Usage from a host:
/// ```dart
/// notFoundBuilder: (context, location) => NotFoundScreen(
///   path: location.path,
/// ),
/// ```
typedef CoreNotFoundBuilder = Widget Function(
  BuildContext context,
  Uri location,
);
