import 'dart:async';

import 'package:foundations/foundations.dart';

/// Function that Core calls when a session state is applied.
///
/// Parameters:
/// * previous - The state before, [Unauthenticated] for the first state.
/// * next - The state now current.
typedef CoreSessionStateCallback = void Function(
  SessionState previous,
  SessionState next,
);

/// Core's session context, built from the stream of session states that the
/// host connects.
///
/// Built-in: Core creates one per bootstrap, before any micro app
/// initializes, and gives the same instance to every micro app as its
/// [MicroAppContext.session]. It holds identity only, never a token.
///
/// Rules:
/// * [current] starts as [Unauthenticated].
/// * The stream's first state always counts as the first state, and reaches
///   [onState], even when it equals [current]; it goes out on [changes]
///   only when it differs.
/// * After the first, a state equal to [current] is skipped. Every other
///   state replaces [current], reaches [onState], and goes out on [changes]
///   once.
/// * [changes] is a broadcast stream that doesn't replay earlier states.
/// * A stream error keeps [current], reaches no listener, and calls
///   [onWarning] with the error's type only. The end of the stream keeps
///   [current], leaves [changes] open, and calls [onWarning].
/// * [dispose] cancels the subscription and closes [changes].
final class CoreSessionContext implements SessionContext {
  /// Creates a session context, and listens to [sessionChanges] when given.
  ///
  /// Parameters:
  /// * [sessionChanges] - Optional stream of session states; `null` keeps the
  ///   user signed out.
  /// * [onState] - Optional callback for the first state and every applied
  ///   change.
  /// * [onWarning] - Optional callback for a stream error or the end of the
  ///   stream; the message holds no value from the stream.
  CoreSessionContext({
    Stream<SessionState>? sessionChanges,
    this.onState,
    this.onWarning,
  }) {
    _subscription = sessionChanges?.listen(
      _apply,
      onError: (Object error, StackTrace stackTrace) => onWarning?.call(
        'stream error ${error.runtimeType}, keeping ${describe(_current)}',
      ),
      onDone: () {
        onWarning?.call('stream ended, keeping ${describe(_current)}');
        if (!_firstState.isCompleted) _firstState.complete();
      },
    );
  }

  /// Optional callback for the first state and every applied change.
  final CoreSessionStateCallback? onState;

  /// Optional callback for a stream error or the end of the stream.
  final void Function(String message)? onWarning;
  final StreamController<SessionState> _changes =
      StreamController<SessionState>.broadcast();
  final Completer<void> _firstState = Completer<void>();
  StreamSubscription<SessionState>? _subscription;
  SessionState _current = const Unauthenticated();

  @override
  SessionState get current => _current;

  @override
  Stream<SessionState> get changes => _changes.stream;

  /// Whether the stream has published its first state.
  bool get hasFirstState => _hasFirstState;
  bool _hasFirstState = false;

  /// Future that completes when the stream publishes its first state, or
  /// ends without one. It never completes without a stream.
  Future<void> get firstState => _firstState.future;

  /// Returns `signed in` or `signed out` for [state], without its identity.
  ///
  /// Parameters:
  /// * [state] - The state to describe.
  static String describe(SessionState state) => switch (state) {
    Authenticated() => 'signed in',
    Unauthenticated() => 'signed out',
  };

  /// Cancels the subscription to the host's stream, and closes [changes].
  /// Calling it again does nothing.
  ///
  /// It doesn't wait for the host's stream to finish cancelling, so a stream
  /// that never does can't hold up teardown.
  Future<void> dispose() async {
    final subscription = _subscription;
    _subscription = null;
    unawaited(subscription?.cancel());
    if (!_changes.isClosed) await _changes.close();
  }

  void _apply(SessionState state) {
    if (_changes.isClosed) return;
    final first = !_hasFirstState;
    _hasFirstState = true;
    if (!_firstState.isCompleted) _firstState.complete();
    if (state == _current) {
      if (first) onState?.call(_current, state);
      return;
    }
    final previous = _current;
    _current = state;
    onState?.call(previous, state);
    _changes.add(state);
  }
}
