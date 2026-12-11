/// @docImport '../../core.dart';
library;

import 'package:flutter/foundation.dart';

/// Classification of a [CoreStartupProblem].
///
/// Use this to find, in a test or in a startup exception callback, which rule
/// of the configuration broke.
///
/// Built-in: Core checks the whole configuration in one pass and gives each
/// problem found exactly one type.
///
/// Usage from a host's test:
/// ```dart
/// final exception = exceptions.single as CoreStartupException;
/// expect(
///   exception.problems.first.type,
///   CoreStartupProblemType.stubInProduction,
/// );
/// ```
enum CoreStartupProblemType {
  /// Configuration with no environment values for the chosen environment.
  missingEnvironmentValues,

  /// Stand-in, such as the device permissions stand-in, configured for the
  /// production environment.
  standInInProduction,

  /// Stub endpoint configured for the production environment.
  stubInProduction,

  /// API header named `Authorization`, which would put a credential in the
  /// configuration.
  authorizationApiHeader,

  /// Two API headers with the same name, compared without case.
  duplicateApiHeader,

  /// Environment's base address that isn't an absolute `http` or `https`
  /// address.
  invalidBaseUrl,

  /// API header name that isn't a valid HTTP header name.
  invalidApiHeaderName,

  /// Sign-in path that neither a configured micro app nor the host declares.
  signInRouteNotDeclared,

  /// Sign-in route that itself requires sign-in.
  signInRouteRequiresSignIn,

  /// Route that requires sign-in, with no sign-in path to send users to.
  signInPathMissing,
}

/// Value that describes one problem found in the configuration at startup.
///
/// Use this to read why startup stopped, from
/// [CoreStartupException.problems].
///
/// Built-in: Core writes a [message] that names the culprit, such as the
/// header, the micro app, or the path. It never includes a credential, a
/// header value, or personal data.
///
/// Usage from a host's test:
/// ```dart
/// final exception = exceptions.single as CoreStartupException;
/// expect(
///   exception.problems.map((problem) => problem.type),
///   [CoreStartupProblemType.duplicateApiHeader],
/// );
/// ```
@immutable
final class CoreStartupProblem {
  /// Creates a startup problem.
  ///
  /// Parameters:
  /// * [type] - The rule that broke.
  /// * [message] - A sentence that names the culprit.
  const CoreStartupProblem({required this.type, required this.message});

  /// Rule of the configuration that broke.
  final CoreStartupProblemType type;

  /// Sentence that names the culprit, such as
  /// `Two API headers are named "X-Device-Id".`
  final String message;

  @override
  bool operator ==(Object other) =>
      other is CoreStartupProblem &&
      other.type == type &&
      other.message == message;

  @override
  int get hashCode => Object.hash(type, message);

  @override
  String toString() => '${type.name}: $message';
}

/// Exception that stops startup because Core's configuration can't start,
/// naming every problem found.
///
/// Use this to fix a host's configuration: [problems] lists every culprit at
/// once, so one run shows them all.
///
/// This is **not** for exceptions that Foundations already names: a
/// [ModularAppStartupException], a [DuplicateEndpointException], or a micro
/// app's initialization error reaches the host unchanged.
///
/// Built-in: Core collects every problem in one pass, then stops startup with
/// one exception. It never reaches the host as a throw: the bootstrap hands
/// it to the host's startup exception callback and shows the startup exception
/// screen, which offers a retry.
///
/// Usage from a host:
/// ```dart
/// await CoreBootstrap.run(
///   runApp,
///   configuration: configuration,
///   onStartupException: (error, stackTrace) {
///     if (error is CoreStartupException) {
///       for (final problem in error.problems) {
///         debugPrint('${problem.type.name}: ${problem.message}');
///       }
///     }
///   },
/// );
/// ```
final class CoreStartupException implements Exception {
  /// Creates a startup exception.
  ///
  /// Parameters:
  /// * [problems] - Every problem found, in the order Core checked them; not
  ///   empty.
  const CoreStartupException(this.problems);

  /// Every problem found, in the order Core checked them.
  final List<CoreStartupProblem> problems;

  /// Returns a description that lists every problem, one per line.
  @override
  String toString() {
    final count = problems.length;
    final lines = problems.map((problem) => '  - $problem').join('\n');
    return 'CoreStartupException: Core could not start, with $count '
        '${count == 1 ? 'problem' : 'problems'}:\n$lines';
  }
}
