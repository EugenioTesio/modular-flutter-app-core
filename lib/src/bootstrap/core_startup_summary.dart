import 'package:foundations/foundations.dart';

import '../implementations/permissions/device_permissions_stand_in.dart';
import '../console/core_console.dart';
import '../console/core_console_line.dart';
import 'core_configuration.dart';
import 'core_environment_values.dart';

/// Startup summary that Core logs once, outside release builds, after the
/// router is built.
///
/// Rules:
/// * It is logged under the `startup` tag, as the host, with no direction.
/// * Each concern shows the type of its implementation, such as
///   `CoreAnalytics` for Core's default, so a forgotten implementation is
///   visible.
/// * A warning follows when the production environment runs analytics or
///   crash reporting on Core's defaults.
/// * Nothing is logged in a release build.
abstract final class CoreStartupSummary {
  /// Prints the summary.
  ///
  /// Parameters:
  /// * [console] - The bootstrap's console.
  /// * [configuration] - The host's configuration.
  /// * [staged] - The injector that holds the host's overrides.
  /// * [values] - The environment's settings.
  /// * [descriptions] - Description of each cross-cutting concern, keyed by
  ///   `analytics`, `crash reporting`, `logging`, and `feature flags`.
  /// * [notCollected] - The concerns that run on Core's defaults:
  ///   `analytics`, `crash reporting`, both, or none.
  /// * [microAppIds] - Ids of the micro apps, in initialization order.
  /// * [isReleaseBuild] - Whether this is a release build.
  static void print({
    required CoreConsole console,
    required CoreConfiguration configuration,
    required InjectorAbstraction staged,
    required CoreEnvironmentValues values,
    required Map<String, String> descriptions,
    required List<String> notCollected,
    required List<String> microAppIds,
    required bool isReleaseBuild,
  }) {
    if (isReleaseBuild) return;
    String replaced(Object? override, String own) =>
        override == null ? own : '${override.runtimeType} (override)';
    final timeout = values.callTimeout.inSeconds;
    final session = configuration.sessionChanges == null
        ? 'none (signed out)'
        : 'stream${configuration.signInPath == null ? '' : ' (sign-in ${configuration.signInPath})'}';
    final apiClient = replaced(
      staged.get<ApiClient>(),
      'Core (${values.baseUrl}, timeout $timeout s)',
    );
    final storage =
        staged.isRegistered<KeyValueStore>() ||
            staged.isRegistered<SecureKeyValueStore>()
        ? 'custom (override)'
        : 'platform';
    console.emit(
      CoreConsoleLine(
        tag: CoreConsoleTag.startup,
        owner: CoreConsoleLine.hostOwner,
        details:
            'environment: ${configuration.environment.name} | '
            'host type: ${configuration.hostType.name}',
        continuation: [
          descriptions.entries
              .map((entry) => '${entry.key}: ${entry.value}')
              .join(' | '),
          [
            'api client: $apiClient',
            'session: $session',
            'storage: $storage',
            'device permissions: '
                '${staged.get<DevicePermissions>() is DevicePermissionsStandIn ? 'stand-in' : replaced(staged.get<DevicePermissions>(), 'platform')}',
            'app info: ${replaced(staged.get<AppInfo>(), 'platform')}',
          ].join(' | '),
          'micro apps: ${microAppIds.join(', ')}',
          if (configuration.stubs.isNotEmpty)
            'stubs: ${configuration.stubs.map((stub) => '${stub.type.name} ${stub.url}').join(', ')}',
        ],
      ),
    );
    if (configuration.environment == AppInfoEnvironment.production &&
        notCollected.isNotEmpty) {
      console.emit(
        CoreConsoleLine(
          tag: CoreConsoleTag.startup,
          owner: CoreConsoleLine.hostOwner,
          details:
              "WARNING the production environment runs without the host's "
              '${notCollected.join(' and ')}: nothing is collected',
        ),
      );
    }
  }
}
