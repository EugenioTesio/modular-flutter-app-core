// A micro app example's startup (quickstart V3).
// It passes its own implementations, the way the App Shell passes its vendor
// ones.
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:switchable_state_bloc/switchable_state_bloc.dart';

import 'core_test_host.dart';
import 'recording_telemetry.dart';
import 'sample_micro_apps/accounts_sample.dart';
import 'stand_ins.dart';

abstract final class SampleStartup {
  static Future<CoreRuntime> run(
    Future<void> Function(Widget app) runner, {
    required MicroApp microApp,
    required SampleStandIns standIns,
    required RecordingTelemetry telemetry,
  }) => CoreBootstrap.run(
    runner,
    configuration: CoreConfiguration(
      hostType: CoreHostType.example,
      microApps: [microApp],
      stubs: const [SampleStandIns.balancesStub],
      overrides: SampleStandIns.overrides,
      analytics: telemetry.analytics,
      crashReporter: telemetry.crashReporter,
      logger: telemetry.logger,
      featureFlags: telemetry.featureFlags,
      environment: AppInfoEnvironment.development,
      environmentValues: {
        AppInfoEnvironment.development: CoreEnvironmentValues(
          baseUrl: Uri.parse('https://dev.api.example.com'),
        ),
      },
      stateAdapter: const CubitStateAdapter(),
      host: ModularAppHost(routes: [CoreTestHost.signIn]),
      sessionChanges: standIns.sessions.stream,
      signInPath: CoreTestHost.signIn.path,
      initialLocation: '/transfers',
      notFoundBuilder: SampleNotFoundScreen.new,
      startupExceptionBuilder: SampleStartupExceptionScreen.new,
    ),
  );
}
