// Feature: The two sample startups, with Core's console defaults and with
// the host's own implementations, both reach the first screen.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/platform_fakes.dart';
import '../support/recording_telemetry.dart';
import '../support/sample_micro_apps/accounts_sample.dart';
import '../support/sample_micro_apps/transfers_sample.dart';
import '../support/sample_startup.dart' as console_host;
import '../support/sample_startup_with_implementations.dart' as own_host;

void main() {
  setUp(PlatformFakes.install);

  group('Given the startup with the console defaults', () {
    testWidgets('When it runs, '
        'Then the first screen shows and every micro app has a context', (
      tester,
    ) async {
      // Given
      final accounts = AccountsSample();
      final transfers = TransfersSample();

      // When
      final runtime = await console_host.SampleStartup.run(
        tester.pumpWidget,
        microApps: [accounts, transfers],
      );
      addTearDown(runtime.dispose);
      await tester.pumpAndSettle();

      // Then
      expect(find.text('Accounts'), findsOneWidget);
      expect(accounts.initializedWith, hasLength(1));
      expect(transfers.initializedWith, hasLength(1));
    });
  });

  group("Given the startup with the host's own implementations", () {
    testWidgets('When a micro app sends analytics, an error, a log entry, '
        'and a flag read, Then each reaches the host implementation with '
        'the micro app id', (tester) async {
      // Given
      final telemetry = RecordingTelemetry();
      final accounts = AccountsSample();
      final runtime = await own_host.SampleStartup.run(
        tester.pumpWidget,
        microApps: [accounts, TransfersSample()],
        telemetry: telemetry,
      );
      addTearDown(runtime.dispose);
      await tester.pumpAndSettle();
      final context = accounts.context;

      // When
      await context.analytics.logEvent('opened');
      await context.crashReporter.recordError(StateError('x'), null);
      context.logger.info('loaded');
      context.featureFlags.valueOf(AccountsSample.newDashboard);

      // Then
      expect(find.text('Accounts'), findsOneWidget);
      expect(telemetry.analytics.calls.last.arguments['properties'], {
        CoreTelemetryKeys.microAppId: 'accounts',
      });
      expect(
        telemetry.crashReporter.calls
            .lastWhere((call) => call.method == 'recordError')
            .arguments['context'],
        {CoreTelemetryKeys.microAppId: 'accounts'},
      );
      expect(telemetry.logger.calls.last.arguments['context'], {
        CoreTelemetryKeys.microAppId: 'accounts',
      });
      expect(
        telemetry.featureFlags.calls.map((call) => call.method),
        contains('valueOf'),
      );
    });
  });
}
