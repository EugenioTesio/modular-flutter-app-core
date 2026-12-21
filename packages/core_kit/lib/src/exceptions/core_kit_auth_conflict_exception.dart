/// @docImport '../core_kit_auth.dart';
/// @docImport 'package:auth_microapp/auth_microapp.dart';
/// @docImport 'package:core/core.dart';
library;

import 'package:flutter/foundation.dart';

/// Type of conflict that stops [CoreKitAuth.withAuth].
///
/// Use this to see which part of a configuration already does what
/// [CoreKitAuth.withAuth] would add.
///
/// This is **not** a sign-in outcome: those are [AuthExceptionType]s.
///
/// Built-in: [CoreKitAuthConflictException.conflicts] holds each one found.
///
/// Usage from a host:
/// ```dart
/// if (exception.conflicts.contains(CoreKitAuthConflictType.signInPath)) {
///   // The configuration sets signInPath itself.
/// }
/// ```
enum CoreKitAuthConflictType {
  /// Session stream the configuration already has, in
  /// [CoreConfiguration.sessionChanges].
  sessionChanges,

  /// Sign-in path the configuration already has, in
  /// [CoreConfiguration.signInPath].
  signInPath,

  /// Micro app with the id `auth` that the configuration already lists.
  authMicroApp,
}

/// Exception thrown when [CoreKitAuth.withAuth] is called on a configuration
/// that already connects a session or lists the auth micro app.
///
/// Use this to find a wiring mistake: remove what [conflicts] names from the
/// configuration, or don't call [CoreKitAuth.withAuth].
///
/// This is **not** something to recover from at runtime: a host sees it the
/// first time it runs, before Core starts.
///
/// Built-in: [CoreKitAuth.withAuth] throws it, with every conflict it found.
/// Calling it twice on one configuration finds all three.
///
/// Usage from a host:
/// ```dart
/// // Throws: .withAuth() sets the sign-in path itself.
/// CoreConfiguration(signInPath: '/login' /* … */).withAuth();
/// ```
@immutable
final class CoreKitAuthConflictException implements Exception {
  /// Creates a conflict exception.
  ///
  /// Parameters:
  /// * [conflicts] - Every conflict found; never empty.
  const CoreKitAuthConflictException({required this.conflicts});

  /// Conflicts found in the configuration; never empty.
  final Set<CoreKitAuthConflictType> conflicts;

  @override
  bool operator ==(Object other) =>
      other is CoreKitAuthConflictException &&
      setEquals(other.conflicts, conflicts);

  @override
  int get hashCode => Object.hashAllUnordered(conflicts);

  @override
  String toString() =>
      'CoreKitAuthConflictException: the configuration already has '
      '${conflicts.map(_describe).join(', ')}';

  static String _describe(CoreKitAuthConflictType type) => switch (type) {
    CoreKitAuthConflictType.sessionChanges =>
      'a session stream (sessionChanges)',
    CoreKitAuthConflictType.signInPath => 'a sign-in path (signInPath)',
    CoreKitAuthConflictType.authMicroApp =>
      'the auth micro app (a micro app with the id auth)',
  };
}
