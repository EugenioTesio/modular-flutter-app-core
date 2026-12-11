// A micro app example's startup, with Core's default telemetry (quickstart V3).
import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:switchable_state_bloc/switchable_state_bloc.dart';

import 'core_test_host.dart';
import 'sample_micro_apps/accounts_sample.dart';
import 'sample_micro_apps/transfers_sample.dart';

abstract final class SampleStartup {
  static Future<CoreRuntime> run(
    FutureOr<void> Function(Widget app) runner, {
    List<MicroApp>? microApps,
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
