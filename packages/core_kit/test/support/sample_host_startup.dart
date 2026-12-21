import 'package:core_kit/core_kit.dart';
import 'package:switchable_state_riverpod/switchable_state_riverpod.dart';

/// Startup code that a host writes to get sign-in: one import besides its
/// state adapter's, and one call, `.withAuth()`.
///
/// It imports no Flutter library, so its micro apps and its screens' builders
/// are parameters.
abstract final class SampleHostStartup {
  /// Returns the host's configuration, with sign-in.
  ///
  /// Parameters:
  /// * [microApps] - The host's micro apps, without the auth micro app.
  /// * [baseUrl] - Address every environment uses.
  /// * [notFoundBuilder] - The host's "not found" screen.
  /// * [startupExceptionBuilder] - The host's "startup failed" screen.
  /// * [environment] - Environment to start in; defaults to development.
  /// * [apiInterceptors] - The host's own interceptors; defaults to none.
  static CoreConfiguration configuration({
    required List<MicroApp> microApps,
    required Uri baseUrl,
    required CoreNotFoundBuilder notFoundBuilder,
    required CoreStartupExceptionBuilder startupExceptionBuilder,
    AppInfoEnvironment environment = AppInfoEnvironment.development,
    List<ApiCallInterceptor> apiInterceptors = const [],
  }) => CoreConfiguration(
    hostType: CoreHostType.example,
    microApps: microApps,
    environment: environment,
    environmentValues: {
      for (final value in AppInfoEnvironment.values)
        value: CoreEnvironmentValues(baseUrl: baseUrl),
    },
    apiInterceptors: apiInterceptors,
    stateAdapter: const RiverpodStateAdapter(),
    initialLocation: '/sample',
    notFoundBuilder: notFoundBuilder,
    startupExceptionBuilder: startupExceptionBuilder,
  ).withAuth();
}
