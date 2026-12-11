import 'dart:async';

import 'package:foundations/foundations.dart';

import '../../console/core_console.dart';
import '../../console/core_console_line.dart';

/// Records of the session that Core follows: one `session` record and the
/// crash reporter's user identifier for each applied state.
///
/// Use this only inside Core: startup passes [onState] to the session
/// context, and [warn] for its warnings.
///
/// Rules:
/// * The first state and each applied change print one `session` record:
///   `signed in as <userId>`, `switched to <userId>`, or `signed out`.
/// * The crash reporter gets the user id for a signed-in state, and `null`
///   for a signed-out one.
/// * Only the user id appears: never a name, an email, or a token.
final class CoreSessionRecords {
  /// Creates the records.
  ///
  /// Parameters:
  /// * [console] - The console the records print to.
  /// * [crashReporter] - The crash reporter in use.
  const CoreSessionRecords({
    required this.console,
    required this.crashReporter,
  });

  /// Console the records print to.
  final CoreConsole console;

  /// Crash reporter that gets the user identifier.
  final CrashReporter crashReporter;

  /// Prints the record for [next], and sets the user identifier.
  ///
  /// Parameters:
  /// * [previous] - The state before.
  /// * [next] - The state now current.
  void onState(SessionState previous, SessionState next) {
    final userId = switch (next) {
      Authenticated(:final identity) => identity.userId,
      Unauthenticated() => null,
    };
    final details = switch ((previous, next)) {
      (_, Unauthenticated()) => 'signed out',
      (Authenticated(), Authenticated()) => 'switched to $userId',
      (_, Authenticated()) => 'signed in as $userId',
    };
    console.emit(
      CoreConsoleLine(
        tag: CoreConsoleTag.session,
        owner: CoreConsoleLine.hostOwner,
        direction: CoreConsoleDirection.received,
        details: details,
      ),
    );
    unawaited(
      crashReporter.setUserIdentifier(userId).catchError((Object _) {}),
    );
  }

  /// Prints a `session` warning.
  ///
  /// Parameters:
  /// * [message] - The warning, without values from the stream.
  void warn(String message) => console.emit(
    CoreConsoleLine(
      tag: CoreConsoleTag.session,
      owner: CoreConsoleLine.hostOwner,
      details: 'WARNING $message',
    ),
  );
}
