import 'package:flutter/material.dart';
import 'package:foundations/foundations.dart';
import 'package:go_router/go_router.dart';

import '../../bootstrap/core_builders.dart';

/// Builder of Core's [GoRouter] from Foundations' router-neutral route
/// trees.
///
/// Rules:
/// * Each [MicroAppRoute] becomes a [GoRoute] whose page is a
///   [MaterialPage], a full-screen dialog when the route says so. Its
///   builder gets path and query parameters merged into one map, and the
///   body that a `push` carried as `extra`, or an empty body for a deep
///   link.
/// * Each [MicroAppRouteGroup] becomes a [ShellRoute], so the group's
///   layout and state live as long as the user stays inside it.
/// * Routes keep the order they are given in: the host's first.
/// * A location that matches no route shows the host's not-found screen.
/// * go_router's own diagnostics are off.
abstract final class CoreRouterBuilder {
  /// Maps [nodes] and their children to go_router routes.
  ///
  /// Parameters:
  /// * [nodes] - The route nodes to map, in order.
  static List<RouteBase> routesFrom(Iterable<MicroAppRouteNode> nodes) => [
    for (final node in nodes) _routeFrom(node),
  ];

  /// Builds the router.
  ///
  /// Parameters:
  /// * [routes] - Every top-level route node, the host's first.
  /// * [initialLocation] - Where the app opens.
  /// * [notFoundBuilder] - The host's screen for a location that matches
  ///   no route.
  /// * [redirect] - Optional redirect that runs on every navigation, such
  ///   as the sign-in guard.
  /// * [refreshListenable] - Optional listenable that runs [redirect]
  ///   again when it notifies.
  static GoRouter build({
    required List<MicroAppRouteNode> routes,
    required String initialLocation,
    required CoreNotFoundBuilder notFoundBuilder,
    GoRouterRedirect? redirect,
    Listenable? refreshListenable,
  }) => GoRouter(
    routes: routesFrom(routes),
    initialLocation: initialLocation,
    debugLogDiagnostics: false,
    redirect: redirect,
    refreshListenable: refreshListenable,
    errorBuilder: (context, state) => notFoundBuilder(context, state.uri),
  );

  static RouteBase _routeFrom(MicroAppRouteNode node) => switch (node) {
    MicroAppRoute() => GoRoute(
      path: node.path,
      pageBuilder: (context, state) => MaterialPage<Object?>(
        key: state.pageKey,
        fullscreenDialog:
            node.presentation == RoutePresentation.fullscreenDialog,
        child: node.builder(context, {
          ...state.pathParameters,
          ...state.uri.queryParameters,
        }, bodyOf(state.extra)),
      ),
      routes: routesFrom(node.routes),
    ),
    MicroAppRouteGroup() => ShellRoute(
      builder: (context, state, child) => node.builder(context, child),
      routes: routesFrom(node.routes),
    ),
  };

  /// Returns the body a caller passed as go_router's `extra`, or an empty
  /// body when there is none, as for a deep link.
  ///
  /// Parameters:
  /// * [extra] - What go_router carried.
  static Map<String, Object> bodyOf(Object? extra) =>
      extra is Map<String, Object> ? extra : const {};
}
