import 'package:flutter/foundation.dart';
import 'package:foundations/foundations.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// App information read once from the platform, with the environment from
/// the host's configuration.
///
/// Built-in: Core reads it in startup step 3, before the host's
/// cross-cutting implementations start, and shares it between every micro
/// app, unless the host replaces it.
///
/// When the platform can't answer, the name, version, and build number are
/// empty strings, and the warning goes to the function startup passes.
@immutable
final class CorePlatformAppInfo implements AppInfo {
  /// Creates app information from values already read.
  ///
  /// Parameters:
  /// * [appName] - The app's display name.
  /// * [version] - The app's version, such as `1.4.0`.
  /// * [buildNumber] - The app's build number, such as `42`.
  /// * [environment] - The environment the host runs in.
  const CorePlatformAppInfo({
    required this.appName,
    required this.version,
    required this.buildNumber,
    required this.environment,
  });

  @override
  final String appName;

  @override
  final String version;

  @override
  final String buildNumber;

  @override
  final AppInfoEnvironment environment;

  /// Reads the app information from the platform.
  ///
  /// Parameters:
  /// * [environment] - The environment the host runs in.
  /// * [onWarning] - Function that receives the warning when the platform
  ///   can't answer; never given anything but the error's type.
  /// * [load] - Optional function that reads the platform's values; defaults
  ///   to [PackageInfo.fromPlatform]. Tests pass one that fails.
  ///
  /// Returns the information. Never throws: when the platform fails, the
  /// three platform fields are empty strings.
  static Future<CorePlatformAppInfo> read({
    required AppInfoEnvironment environment,
    required void Function(String message) onWarning,
    Future<PackageInfo> Function() load = PackageInfo.fromPlatform,
  }) async {
    try {
      final info = await load();
      return CorePlatformAppInfo(
        appName: info.appName,
        version: info.version,
        buildNumber: info.buildNumber,
        environment: environment,
      );
    } on Object catch (error) {
      onWarning(
        'app information unavailable (${error.runtimeType}), using empty '
        'values',
      );
      return CorePlatformAppInfo(
        appName: '',
        version: '',
        buildNumber: '',
        environment: environment,
      );
    }
  }
}
