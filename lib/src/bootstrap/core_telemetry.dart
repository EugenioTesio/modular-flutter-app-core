import 'package:foundations/foundations.dart';

import '../implementations/telemetry/core_analytics.dart';
import '../implementations/telemetry/core_crash_reporter.dart';
import '../implementations/telemetry/core_feature_flags.dart';
import 'core_configuration.dart';

/// Analytics, crash reporting, logging, and feature flags that one Core
/// uses: the configuration's, which are the host's implementations or
/// Core's defaults.
///
/// Built-in: startup builds one per bootstrap, before its first step, so an
/// uncaught error or a startup exception always has a crash reporter.
///
/// This is **not** an owner: Core never disposes these implementations.
final class CoreTelemetry {
  /// Creates the telemetry of one bootstrap.
  ///
  /// Parameters:
  /// * [configuration] - The host's configuration.
  CoreTelemetry(CoreConfiguration configuration)
    : analytics = configuration.analytics,
      crashReporter = configuration.crashReporter,
      logger = configuration.logger,
      featureFlags = configuration.featureFlags;

  /// Analytics implementation in use.
  final Analytics analytics;

  /// Crash reporter in use.
  final CrashReporter crashReporter;

  /// Logger in use.
  final AppLogger logger;

  /// Feature flags implementation in use.
  final FeatureFlags featureFlags;

  /// Concerns that run on Core's defaults and so collect nothing:
  /// `analytics`, `crash reporting`, both, or none.
  List<String> get notCollected => [
    if (analytics is CoreAnalytics) 'analytics',
    if (crashReporter is CoreCrashReporter) 'crash reporting',
  ];

  /// Type of each implementation, which the startup summary shows, with
  /// the number of values a [CoreFeatureFlags] holds.
  Map<String, String> get descriptions => {
    'analytics': '${analytics.runtimeType}',
    'crash reporting': '${crashReporter.runtimeType}',
    'logging': '${logger.runtimeType}',
    'feature flags': switch (featureFlags) {
      CoreFeatureFlags(:final valueCount) =>
        'CoreFeatureFlags ($valueCount set)',
      final other => '${other.runtimeType}',
    },
  };
}
