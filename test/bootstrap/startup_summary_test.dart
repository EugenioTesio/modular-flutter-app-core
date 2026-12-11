// Feature: Outside release builds, Core prints one startup summary that
// names every implementation and warns when production collects nothing.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/recording_telemetry.dart';
import '../support/sample_micro_apps/accounts_sample.dart';
import '../support/sample_micro_apps/transfers_sample.dart';

void main() {
  setUp(PlatformFakes.install);

  group('Given a host that passes no implementation', () {
    testWidgets('When Core starts outside a release build, '
        "Then the summary prints once with Core's defaults", (tester) async {
      // Given
      final printed = <String>[];

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(
          microApps: [AccountsSample(), TransfersSample()],
        ),
        printed: printed,
      );

      // Then
      final summary = printed.where(
        (record) => record.startsWith('[startup] host environment:'),
      );
      expect(summary.single, '''
[startup] host environment: development | host type: example
    analytics: CoreAnalytics | crash reporting: CoreCrashReporter | logging: CoreAppLogger | feature flags: CoreFeatureFlags (0 set)
    api client: Core (https://dev.api.example.com, timeout 30 s) | session: stream (sign-in /sign-in) | storage: platform | device permissions: platform | app info: platform
    micro apps: accounts, transfers''');
    });

    testWidgets('When production starts without analytics or crash '
        'reporting, Then a warning prints', (tester) async {
      // Given
      final printed = <String>[];

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(
          microApps: [TransfersSample()],
          environment: AppInfoEnvironment.production,
        ),
        printed: printed,
      );

      // Then
      expect(
        printed,
        contains(
          "[startup] host WARNING the production environment runs without "
          "the host's analytics and crash reporting: nothing is collected",
        ),
      );
    });

    testWidgets('When Core starts in a release build, Then nothing prints', (
      tester,
    ) async {
      // Given
      final printed = <String>[];

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [TransfersSample()]),
        isReleaseBuild: true,
        printed: printed,
      );

      // Then
      expect(
        printed.where((record) => record.startsWith('[startup]')),
        isEmpty,
      );
    });
  });

  group('Given a host that passes all four implementations', () {
    testWidgets('When Core starts, '
        "Then the summary shows each implementation's type", (tester) async {
      // Given
      final printed = <String>[];
      final telemetry = RecordingTelemetry();

      // When
      await CoreTestHost.start(
        tester,
        telemetry.applyTo(
          CoreTestHost.configuration(microApps: [TransfersSample()]),
        ),
        printed: printed,
      );

      // Then
      expect(
        printed
            .firstWhere(
              (record) => record.startsWith('[startup] host environment:'),
            )
            .split('\n')[1],
        '    analytics: RecordingAnalytics | crash reporting: '
        'RecordingCrashReporter | logging: RecordingAppLogger | '
        'feature flags: RecordingFeatureFlags',
      );
    });
  });
}
