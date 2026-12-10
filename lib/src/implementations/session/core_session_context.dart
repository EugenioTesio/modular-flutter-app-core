import 'dart:async';

import 'package:foundations/foundations.dart';

/// Core's session context, built from the stream of session states that the
/// host connects.
///
/// Built-in: Core creates one per bootstrap, before any micro app
/// initializes, and gives the same instance to every micro app as its
/// [MicroAppContext.session]. It holds identity only, never a token.
///
/// Rules:
/// * [current] starts as [Unauthenticated].
/// * A state equal to [current] is skipped. Every other state replaces
///   [current] and goes out on [changes] once.
/// * [changes] is a broadcast stream that doesn't replay earlier states.
/// * [dispose] cancels the subscription and closes [changes].
final class CoreSessionContext implements SessionContext {
  /// Creates a session context, and listens to [sessionChanges] when given.
  ///
  /// Parameters:
  /// * [sessionChanges] - Optional stream of session states; `null` keeps the
  ///   user signed out.
  CoreSessionContext({Stream<SessionState>? sessionChanges}) {
    _subscription = sessionChanges?.listen(
      _apply,
      onError: (Object error, StackTrace stackTrace) {},
    );
  }

  final StreamController<SessionState> _changes =
      StreamController<SessionState>.broadcast();
  StreamSubscription<SessionState>? _subscription;
  SessionState _current = const Unauthenticated();

  @override
  SessionState get current => _current;

  @override
  Stream<SessionState> get changes => _changes.stream;

  /// Cancels the subscription to the host's stream, and closes [changes].
  /// Calling it again does nothing.
  Future<void> dispose() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    if (!_changes.isClosed) await _changes.close();
  }

  void _apply(SessionState state) {
    if (state == _current || _changes.isClosed) return;
    _current = state;
    _changes.add(state);
  }
}
