import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:foundations/foundations.dart';
import 'package:go_router/go_router.dart';

import 'core_navigator.dart';

/// Core's sign-in guard: keeps signed-out users away from routes that need
/// sign-in, and brings them back after they sign in.
///
/// Use this only inside Core: startup builds one when the host gives a
/// sign-in path, passes [redirect] to the router, and disposes it at
/// teardown.
///
/// Built-in: a route needs sign-in when its own flag or an ancestor's says
/// so, as [ModularAppContainer.requiresAuthentication] reports.
///
/// Rules:
/// * [redirect] runs on every navigation, deep links included. A signed-out
///   user who opens a route that needs sign-in goes to [signInPath], and
///   the requested location is remembered, in memory only, unless
///   [returnToRequestedLocation] is `false`.
/// * A signed-in user who opens [signInPath] goes to the remembered
///   location, which is then forgotten, or to [initialLocation].
/// * When the session ends, every remembered location is dropped. If any
///   screen on the stack needs sign-in, the user goes to [signInPath] and
///   nothing is remembered, so the next sign-in lands on [initialLocation],
///   whoever signs in.
/// * When another user signs in, the remembered location is dropped.
/// * When a user signs in on the sign-in screen, the guard moves to the
///   remembered location or [initialLocation]. A push that was redirected
///   to sign-in then completes with [RouteCancelled].
/// * The guard reacts to session changes itself, rather than through the
///   router's refresh, because go_router's redirect sees only the screen
///   that `go` opened, not the screens pushed on top of it.
final class CoreSignInGuard {
  /// Creates a guard, and starts following [session].
  ///
  /// Parameters:
  /// * [session] - The session read on every navigation and followed for
  ///   changes.
  /// * [signInPath] - The location a guarded route redirects to.
  /// * [initialLocation] - Where a signed-in user lands when nothing is
  ///   remembered.
  /// * [requiresAuthentication] - Whether the route with a given full path
  ///   pattern needs sign-in; `null` for a route no micro app declares.
  /// * [returnToRequestedLocation] - Whether to remember the location a
  ///   signed-out user asked for; defaults to `true`.
  CoreSignInGuard({
    required SessionContext session,
    required this.signInPath,
    required this.initialLocation,
    required this.requiresAuthentication,
    this.returnToRequestedLocation = true,
  }) : _session = session,
       _userId = _userIdOf(session.current) {
    _subscription = session.changes.listen(_onSessionChange);
  }

  /// Location a guarded route redirects to.
  final String signInPath;

  /// Location a signed-in user lands on when nothing is remembered.
  final String initialLocation;

  /// Whether the route with a given full path pattern needs sign-in.
  final bool? Function(String fullPath) requiresAuthentication;

  /// Whether the location a signed-out user asked for is remembered.
  final bool returnToRequestedLocation;

  final SessionContext _session;
  StreamSubscription<SessionState>? _subscription;
  String? _userId;
  String? _remembered;

  /// Optional location the guard brings the user to after sign-in.
  String? get rememberedLocation => _remembered;

  /// Returns where go_router should go instead of [state], or `null` to let
  /// the navigation through.
  ///
  /// Parameters:
  /// * [context] - Unused; go_router's `redirect` signature requires it.
  /// * [state] - The navigation.
  String? redirect(BuildContext context, GoRouterState state) {
    final signedIn = _session.current is Authenticated;
    if (signedIn) {
      if (!_isSignIn(state.uri.path)) return null;
      final target = _remembered ?? initialLocation;
      _remembered = null;
      return target;
    }
    if (!_needsSignIn(state.fullPath)) return null;
    if (returnToRequestedLocation) _remembered = state.uri.toString();
    return signInPath;
  }

  /// Stops following the session. Calling it again does nothing.
  Future<void> dispose() async {
    final subscription = _subscription;
    _subscription = null;
    unawaited(subscription?.cancel());
  }

  bool _isSignIn(String path) => path == Uri.parse(signInPath).path;

  bool _needsSignIn(String? fullPath) =>
      fullPath != null &&
      fullPath.isNotEmpty &&
      (requiresAuthentication(fullPath) ?? false);

  void _onSessionChange(SessionState state) {
    final userId = _userIdOf(state);
    final previous = _userId;
    _userId = userId;
    // A sign-out, or another user, drops what the last user asked for.
    if (userId == null || (previous != null && previous != userId)) {
      _remembered = null;
    }
    final navigation = Injector.I.get<CoreRouterNavigation>();
    if (navigation == null) return;
    if (userId == null) {
      if (navigation.screenPatterns.any(_needsSignIn)) {
        navigation.go(signInPath, body: const {});
      }
      return;
    }
    final locations = navigation.locations;
    if (locations.isNotEmpty && _isSignIn(locations.last)) {
      final target = _remembered ?? initialLocation;
      _remembered = null;
      navigation.go(target, body: const {});
    }
  }

  static String? _userIdOf(SessionState state) => switch (state) {
    Authenticated(:final identity) => identity.userId,
    Unauthenticated() => null,
  };
}
