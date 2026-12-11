import 'dart:async';

import 'package:foundations/foundations.dart';
import 'package:go_router/go_router.dart';

import '../../console/core_console.dart';
import '../../console/core_console_line.dart';

/// Shared navigation over Core's one [GoRouter].
///
/// Built-in: Core builds one per bootstrap, once the router exists, and
/// every micro app's [CoreNavigator] calls it.
///
/// Rules:
/// * go_router's match list is the only record of the stack: nothing is
///   copied, so nothing can drift from what is on screen.
/// * Every screen that closes completes its opener: `pop` through
///   go_router, and `go`, `replace`, and `popUntil` here, because go_router
///   drops the screens they close without completing their openers.
/// * A pushed screen that anything else closes, such as a guard redirect or
///   a deep link, completes its opener with [RouteCancelled] once the
///   router reports the new stack.
/// * [dispose] stops following the router; call it before the router is
///   disposed.
final class CoreRouterNavigation {
  /// Creates the navigation over [router], and starts following its stack.
  ///
  /// Parameters:
  /// * [router] - Core's router.
  CoreRouterNavigation(this.router) {
    _open = _openCompleters();
    router.routerDelegate.addListener(_cancelDroppedScreens);
  }

  /// Core's router.
  final GoRouter router;

  Set<Completer<Object?>> _open = {};

  /// Stops following the router's stack. Calling it again does nothing.
  void dispose() {
    router.routerDelegate.removeListener(_cancelDroppedScreens);
    _open = {};
  }

  Set<Completer<Object?>> _openCompleters() => {
    for (final screen in _screens.whereType<ImperativeRouteMatch>())
      screen.completer,
  };

  void _cancelDroppedScreens() {
    final open = _openCompleters();
    for (final completer in _open.difference(open)) {
      if (!completer.isCompleted) completer.complete();
    }
    _open = open;
  }

  /// Paths of the screens on the stack, bottom first, without query
  /// strings. A route group adds no entry of its own.
  List<String> get locations => [
    for (final screen in _screens) screen.matchedLocation,
  ];

  /// Full path pattern of the top screen, such as
  /// `/accounts/details/:accountId`, or `null` when nothing is shown.
  String? get topRoutePattern {
    final patterns = screenPatterns;
    return patterns.isEmpty ? null : patterns.last;
  }

  /// Full path patterns of the stack's top screens, bottom first: the
  /// screen that `go` opened, then each pushed screen.
  ///
  /// The screens under the one `go` opened are its ancestors, which a route
  /// pattern already covers, so they add no entry.
  List<String> get screenPatterns {
    final stack = router.routerDelegate.currentConfiguration;
    if (stack.isEmpty) return const [];
    return [
      if (stack.fullPath.isNotEmpty) stack.fullPath,
      for (final screen in _screens.whereType<ImperativeRouteMatch>())
        screen.matches.fullPath,
    ];
  }

  List<RouteMatch> get _screens =>
      _screensIn(router.routerDelegate.currentConfiguration.matches).toList();

  static Iterable<RouteMatch> _screensIn(List<RouteMatchBase> matches) sync* {
    for (final match in matches) {
      switch (match) {
        case ShellRouteMatch(:final matches):
          yield* _screensIn(matches);
        case RouteMatch():
          yield match;
      }
    }
  }

  bool _matches(String path) {
    final uri = Uri.tryParse(path);
    return uri != null && !router.configuration.findMatch(uri).isError;
  }

  static NavigationResult _outcome(Object? result) =>
      result is Map<String, Object>
      ? RouteCompleted(result)
      : const RouteCancelled();

  void _cancelClosedScreens(void Function() navigate) {
    final before = _screens.whereType<ImperativeRouteMatch>().toList();
    navigate();
    final open = {
      for (final screen in _screens.whereType<ImperativeRouteMatch>())
        screen.completer,
    };
    for (final screen in before) {
      if (!open.contains(screen.completer) && !screen.completer.isCompleted) {
        screen.complete();
      }
    }
  }

  /// Opens [path] on top, and waits for it to close.
  ///
  /// Parameters:
  /// * [path] - The location to open.
  /// * [body] - Values the screen receives.
  ///
  /// Returns `Err(RouteNotFoundException)` when no route matches.
  Future<Result<NavigationResult, NavigationException>> push(
    String path, {
    required Map<String, Object> body,
  }) async {
    if (!_matches(path)) return Err(RouteNotFoundException(path));
    final result = await router.push<Object?>(path, extra: body);
    return Ok(_outcome(result));
  }

  /// Replaces the whole stack with [path].
  ///
  /// Parameters:
  /// * [path] - The location to show.
  /// * [body] - Values the screen receives.
  ///
  /// Returns `Err(RouteNotFoundException)` when no route matches.
  Result<void, NavigationException> go(
    String path, {
    required Map<String, Object> body,
  }) {
    if (!_matches(path)) return Err(RouteNotFoundException(path));
    _cancelClosedScreens(() => router.go(path, extra: body));
    return const Ok(null);
  }

  /// Replaces the top screen with [path], and waits for it to close.
  ///
  /// Parameters:
  /// * [path] - The location to show.
  /// * [body] - Values the screen receives.
  ///
  /// Returns `Err(RouteNotFoundException)` when no route matches. When the
  /// replaced screen was the only one, completes at once with
  /// [RouteCancelled], because the new first screen can't be closed.
  Future<Result<NavigationResult, NavigationException>> replace(
    String path, {
    required Map<String, Object> body,
  }) async {
    if (!_matches(path)) return Err(RouteNotFoundException(path));
    final stack = router.routerDelegate.currentConfiguration;
    if (stack.isEmpty || stack.remove(stack.last).isEmpty) {
      _cancelClosedScreens(() => router.go(path, extra: body));
      return const Ok(RouteCancelled());
    }
    late final Future<Object?> result;
    _cancelClosedScreens(
      () => result = router.pushReplacement<Object?>(path, extra: body),
    );
    return Ok(_outcome(await result));
  }

  /// Closes the top screen, if one can close.
  ///
  /// Parameters:
  /// * [result] - Optional result for the opener; `null` means cancelled.
  ///
  /// Returns whether a screen closed.
  bool pop({Map<String, Object>? result}) {
    if (!router.canPop()) return false;
    router.pop(result);
    return true;
  }

  /// Closes every screen above the last one at [path].
  ///
  /// Parameters:
  /// * [path] - The location to return to.
  ///
  /// Returns `Err(RouteNotFoundException)` when [path] isn't on the stack.
  Result<void, NavigationException> popUntil(String path) {
    final target = Uri.tryParse(path)?.path;
    final screens = _screens;
    final index = screens.lastIndexWhere(
      (screen) => screen.matchedLocation == target,
    );
    if (index == -1) return Err(RouteNotFoundException(path));
    if (index == screens.length - 1) return const Ok(null);
    // Cuts the match list in one step: until the next frame, go_router's
    // pages still point at the matches they were built from, so popping
    // screen by screen out of a group would complete an opener twice.
    final stack = router.routerDelegate.currentConfiguration;
    _cancelClosedScreens(
      () => router.restore(stack.remove(screens[index + 1])),
    );
    return const Ok(null);
  }
}

/// [AppNavigator] that one micro app calls, bound to its id.
///
/// Use this only inside Core: it reads the shared [CoreRouterNavigation]
/// that Core registers in `Injector.I` once the router exists.
///
/// Built-in: Core builds one per micro app. Every micro app moves through
/// the same stack; the id names the caller in the console.
///
/// Each call logs one `navigation` record with its path, its masked body or
/// result, and its outcome. A push or a replace logs when its screen
/// closes, because that is when its outcome is known.
final class CoreNavigator implements AppNavigator {
  /// Creates a micro app's navigator.
  ///
  /// Parameters:
  /// * [microAppId] - The micro app's id, or `null` for the host.
  ///
  /// Reads the console from `Injector.I` once; without one it logs nothing.
  /// Core builds the router after the micro apps initialize, so a micro app
  /// that navigates during `initialize` fails with a [StateError].
  CoreNavigator({this.microAppId}) : _console = Injector.I.get<CoreConsole>();

  /// Optional id of the micro app this navigator belongs to.
  final String? microAppId;

  final CoreConsole? _console;

  // The shared navigation, read on every call because it exists only once
  // the router is built.
  CoreRouterNavigation get _navigation =>
      Injector.I.get<CoreRouterNavigation>() ??
      (throw StateError('Navigation is ready after initialize.'));

  @override
  Future<Result<NavigationResult, NavigationException>> push(
    String path, {
    Map<String, Object> body = const {},
  }) async =>
      _logged('push', path, body, await _navigation.push(path, body: body));

  @override
  Result<void, NavigationException> go(
    String path, {
    Map<String, Object> body = const {},
  }) => _logged('go', path, body, _navigation.go(path, body: body));

  @override
  Future<Result<NavigationResult, NavigationException>> replace(
    String path, {
    Map<String, Object> body = const {},
  }) async => _logged(
    'replace',
    path,
    body,
    await _navigation.replace(path, body: body),
  );

  @override
  void pop({Map<String, Object>? result}) {
    final closed = _navigation.pop(result: result);
    _emit(
      [
        'pop',
        if (result != null) 'result: ${CoreConsole.describeBody(result)}',
        '-> ${closed ? 'closed' : 'nothing to close'}',
      ].join(' '),
    );
  }

  @override
  Result<void, NavigationException> popUntil(String path) =>
      _logged('popUntil', path, const {}, _navigation.popUntil(path));

  Result<T, NavigationException> _logged<T>(
    String operation,
    String path,
    Map<String, Object> body,
    Result<T, NavigationException> result,
  ) {
    final outcome = switch (result) {
      Ok(value: RouteCompleted(:final result)) =>
        'completed ${CoreConsole.describeBody(result)}',
      Ok(value: RouteCancelled()) => 'cancelled',
      Ok() => 'ok',
      Err(exception: RouteNotFoundException()) => 'not found',
    };
    _emit(
      [
        operation,
        path,
        if (body.isNotEmpty) 'body: ${CoreConsole.describeBody(body)}',
        '-> $outcome',
      ].join(' '),
    );
    return result;
  }

  void _emit(String details) => _console?.emit(
    CoreConsoleLine(
      tag: CoreConsoleTag.navigation,
      owner: microAppId ?? CoreConsoleLine.hostOwner,
      direction: CoreConsoleDirection.sent,
      details: details,
    ),
  );
}
