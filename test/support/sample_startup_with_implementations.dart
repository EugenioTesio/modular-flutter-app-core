// A micro app example's startup that passes its own implementations, the
// way the App Shell passes its vendor ones (quickstart V3).
import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:switchable_state_bloc/switchable_state_bloc.dart';

import 'recording_telemetry.dart';
import 'core_test_host.dart';
import 'sample_micro_apps/accounts_sample.dart';
import 'sample_micro_apps/transfers_sample.dart';

abstract final class SampleStartup {
  static Future<CoreRuntime> run(
    FutureOr<void> Function(Widget app) runner, {
    List<MicroApp>? microApps,
    required RecordingTelemetry telemetry,
  }) => CoreBootstrap.run(
    runner,
    configuration: CoreConfiguration(
      hostType: CoreHostType.example,
      microApps: microApps ?? [AccountsSample(), TransfersSample()],
      environment: AppInfoEnvironment.development,
      environmentValues: {
        AppInfoEnvironment.development: CoreEnvironmentValues(
          baseUrl: Uri.parse('https://dev.api.example.com'),
        ),
      },
      analytics: telemetry.analytics,
      crashReporter: telemetry.crashReporter,
      logger: telemetry.logger,
      featureFlags: telemetry.featureFlags,
      stateAdapter: const CubitStateAdapter(),
      host: ModularAppHost(routes: [CoreTestHost.signIn]),
      sessionChanges: CoreTestHost.sessionOf(),
      signInPath: CoreTestHost.signIn.path,
      initialLocation: '/accounts',
      notFoundBuilder: (context, location) =>
          SampleScreen(title: 'No screen at $location'),
      startupExceptionBuilder: (context, details, retry) =>
          SampleScreen(title: 'Startup failed: $details'),
    ),
  );
}
