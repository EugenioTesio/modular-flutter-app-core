import 'package:foundations/foundations.dart';

import '../exceptions/core_startup_exception.dart';
import 'core_configuration.dart';

/// Checks of a host's configuration that need no I/O, run before anything
/// starts.
///
/// Rules:
/// * Every problem found is collected, so one [CoreStartupException] names
///   every culprit.
/// * The environment must have settings, and every environment's base
///   address must be an absolute `http` or `https` address.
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

  /// Returns whether [baseUrl] is an absolute `http` or `https` address
  /// with a host.
  ///
  /// Parameters:
  /// * [baseUrl] - The address to check.
  static bool isValidBaseUrl(Uri baseUrl) =>
      (baseUrl.scheme == 'http' || baseUrl.scheme == 'https') &&
      baseUrl.host.isNotEmpty;
}
