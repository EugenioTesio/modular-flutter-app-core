import 'package:foundations/foundations.dart';

import '../exceptions/core_startup_exception.dart';
import '../implementations/api/core_api_header.dart';
import 'core_configuration.dart';

/// Checks of a host's configuration that need no I/O, run before anything
/// starts.
///
/// Rules:
/// * Every problem found is collected, so one [CoreStartupException] names
///   every culprit.
/// * The environment must have settings, and every environment's base
///   address must be an absolute `http` or `https` address.
/// * API headers must have valid, distinct names, and none may be
///   `Authorization`.
/// * Once the routes are gathered, the sign-in path must lead to a declared
///   route that needs no sign-in, and must be given when any route needs
///   sign-in.
abstract final class CoreStartupChecks {
  /// Returns every problem in [configuration], or an empty list.
  ///
  /// Parameters:
  /// * [configuration] - The host's configuration.
  static List<CoreStartupProblem> problemsOf(CoreConfiguration configuration) {
    final environment = configuration.environment;
    return [
      if (!configuration.environmentValues.containsKey(environment))
        CoreStartupProblem(
          type: CoreStartupProblemType.missingEnvironmentValues,
          message: 'no environment values for ${environment.name}',
        ),
      if (environment == AppInfoEnvironment.production &&
          configuration.stubs.isNotEmpty)
        CoreStartupProblem(
          type: CoreStartupProblemType.stubInProduction,
          message:
              'the production environment has stub endpoints: '
              '${configuration.stubs.map((stub) => stub.url).join(', ')}',
        ),
      ...apiHeaderProblemsOf(configuration.apiHeaders),
      for (final MapEntry(key: name, value: values)
          in configuration.environmentValues.entries)
        if (!isValidBaseUrl(values.baseUrl))
          CoreStartupProblem(
            type: CoreStartupProblemType.invalidBaseUrl,
            message:
                'the base address of ${name.name} is not an absolute http '
                'or https address',
          ),
    ];
  }

  /// Returns the problems in the host's API headers: one named
  /// `Authorization`, a name given twice (case ignored), or a name that
  /// isn't a valid header name.
  ///
  /// Parameters:
  /// * [headers] - The host's API headers.
  static List<CoreStartupProblem> apiHeaderProblemsOf(
    List<CoreApiHeader> headers,
  ) {
    final seen = <String>{};
    return [
      for (final header in headers) ...[
        if (!_isHeaderName(header.name))
          CoreStartupProblem(
            type: CoreStartupProblemType.invalidApiHeaderName,
            message: 'the API header "${header.name}" is not a valid name',
          )
        else if (header.name.toLowerCase() == 'authorization')
          const CoreStartupProblem(
            type: CoreStartupProblemType.authorizationApiHeader,
            message:
                'an API header is named Authorization; attach tokens with an '
                'API interceptor',
          )
        else if (!seen.add(header.name.toLowerCase()))
          CoreStartupProblem(
            type: CoreStartupProblemType.duplicateApiHeader,
            message: 'the API header ${header.name} is given twice',
          ),
      ],
    ];
  }

  // A header name is a token: visible characters other than separators.
  static bool _isHeaderName(String name) =>
      RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$").hasMatch(name);

  /// Returns the problems with the sign-in path, once [container] has
  /// gathered every route.
  ///
  /// Parameters:
  /// * [container] - The bootstrapped container.
  /// * [signInPath] - Optional location of the sign-in route.
  ///
  /// The route at [signInPath] must be declared and must not need sign-in.
  /// Without [signInPath], no route may need sign-in.
  static List<CoreStartupProblem> signInProblemsOf(
    ModularAppContainer container, {
    required String? signInPath,
  }) {
    if (signInPath == null) {
      final guarded = [
        for (final pattern in routePatternsOf(container.routes))
          if (container.requiresAuthentication(pattern) ?? false) pattern,
      ];
      return [
        if (guarded.isNotEmpty)
          CoreStartupProblem(
            type: CoreStartupProblemType.signInPathMissing,
            message:
                'routes require sign-in but no signInPath is given: '
                '${guarded.join(', ')}',
          ),
      ];
    }
    final path = Uri.parse(signInPath).path;
    return switch (container.requiresAuthentication(path)) {
      null => [
        CoreStartupProblem(
          type: CoreStartupProblemType.signInRouteNotDeclared,
          message: 'no route is declared at the sign-in path $path',
        ),
      ],
      true => [
        CoreStartupProblem(
          type: CoreStartupProblemType.signInRouteRequiresSignIn,
          message: 'the sign-in route $path requires sign-in',
        ),
      ],
      false => const [],
    };
  }

  /// Returns the full path pattern of every route in [nodes] and their
  /// children, such as `/accounts/details/:accountId`.
  ///
  /// Parameters:
  /// * [nodes] - The route nodes.
  /// * [parent] - The pattern of the route the nodes sit under; defaults to
  ///   none.
  static List<String> routePatternsOf(
    Iterable<MicroAppRouteNode> nodes, {
    String parent = '',
  }) => [
    for (final node in nodes)
      ...switch (node) {
        MicroAppRoute() => () {
          final pattern = node.path.startsWith('/')
              ? node.path
              : '${parent == '/' ? '' : parent}/${node.path}';
          return [pattern, ...routePatternsOf(node.routes, parent: pattern)];
        }(),
        MicroAppRouteGroup() => routePatternsOf(node.routes, parent: parent),
      },
  ];

  /// Returns whether [baseUrl] is an absolute `http` or `https` address
  /// with a host.
  ///
  /// Parameters:
  /// * [baseUrl] - The address to check.
  static bool isValidBaseUrl(Uri baseUrl) =>
      (baseUrl.scheme == 'http' || baseUrl.scheme == 'https') &&
      baseUrl.host.isNotEmpty;
}
