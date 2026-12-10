import 'package:foundations/foundations.dart';
import 'package:go_router/go_router.dart';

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
final class CoreRouterNavigation {
  /// Creates the navigation over [router].
  ///
  /// Parameters:
  /// * [router] - Core's router.
  CoreRouterNavigation(this.router);

  /// Core's router.
  final GoRouter router;

  /// Paths of the screens on the stack, bottom first, without query
  /// strings. A route group adds no entry of its own.
  List<String> get locations => [
    for (final screen in _screens) screen.matchedLocation,
  ];

  /// Full path pattern of the top screen, such as
  /// `/accounts/details/:accountId`, or `null` when nothing is shown.
  String? get topRoutePattern {
    final screens = _screens;
    return screens.isEmpty ? null : screens.last.route.path;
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
  void pop({Map<String, Object>? result}) {
    if (router.canPop()) router.pop(result);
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
/// Built-in: Core builds one per micro app. The id is for diagnostics only:
/// every micro app moves through the same stack.
final class CoreNavigator implements AppNavigator {
  /// Creates a micro app's navigator.
  ///
  /// Parameters:
  /// * [microAppId] - The micro app's id, or `null` for the host.
  ///
  /// Core builds the router after the micro apps initialize, so a micro app
  /// that navigates during `initialize` fails with a [StateError].
  const CoreNavigator({this.microAppId});

  /// Optional id of the micro app this navigator belongs to.
  final String? microAppId;

  // The shared navigation, read on every call because it exists only once
  // the router is built.
  CoreRouterNavigation get _navigation =>
      Injector.I.get<CoreRouterNavigation>() ??
      (throw StateError('Navigation is ready after initialize.'));

  @override
  Future<Result<NavigationResult, NavigationException>> push(
    String path, {
    Map<String, Object> body = const {},
  }) => _navigation.push(path, body: body);

  @override
  Result<void, NavigationException> go(
    String path, {
    Map<String, Object> body = const {},
  }) => _navigation.go(path, body: body);

  @override
  Future<Result<NavigationResult, NavigationException>> replace(
    String path, {
    Map<String, Object> body = const {},
  }) => _navigation.replace(path, body: body);

  @override
  void pop({Map<String, Object>? result}) => _navigation.pop(result: result);

  @override
  Result<void, NavigationException> popUntil(String path) =>
      _navigation.popUntil(path);
}
