// Feature: The two sample startups, with Core's console defaults and with
// the host's own implementations, start the transfers example with the
// stand-ins: a stub for the accounts micro app's balances, a permissions
// stand-in, and a test stream of session states (FR-077).
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/platform_fakes.dart';
import '../support/recording_telemetry.dart';
import '../support/sample_micro_apps/transfers_sample.dart';
import '../support/sample_startup.dart' as console_host;
import '../support/sample_startup_with_implementations.dart' as own_host;
import '../support/stand_ins.dart';

void main() {
  late SampleStandIns standIns;
  late TransfersSample transfers;

  setUp(() {
    PlatformFakes.install();
    standIns = SampleStandIns();
    addTearDown(standIns.close);
    transfers = TransfersSample();
  });

  group('Given the startup with the console defaults', () {
    Future<void> start(WidgetTester tester) async {
      final runtime = await console_host.SampleStartup.run(
        tester.pumpWidget,
        microApp: transfers,
        standIns: standIns,
      );
      addTearDown(runtime.dispose);
      await tester.pumpAndSettle();
    }

    testWidgets('When it runs, '
        'Then the first screen shows and the micro app has a context', (
      tester,
    ) async {
      // When
      await start(tester);

      // Then
      expect(find.text('Transfers'), findsOneWidget);
      expect(transfers.initializedWith, hasLength(1));
    });

    testWidgets('When the micro app asks for a balance, '
        'Then the stub answers in place of the accounts micro app', (
      tester,
    ) async {
      // Given
      await start(tester);

      // When
      final response = await transfers.requestBalance('a1');

      // Then
      expect(response.statusCode, 200);
      expect(response.data, SampleStandIns.balance);
    });

    testWidgets('When the micro app requests the camera, '
        'Then the permissions stand-in answers', (tester) async {
      // Given
      await start(tester);

      // When
      final status = await transfers.context.devicePermissions.request(
        const CameraDevicePermission(),
      );

      // Then
      expect(status, DevicePermissionStatus.permanentlyDenied);
    });

    testWidgets('When the session stream signs the user out, '
        "Then the micro app's session follows", (tester) async {
      // Given
      await start(tester);
      expect(transfers.context.session.current, SampleStandIns.signedIn);

      // When
      standIns.sessions.add(const Unauthenticated());
      await tester.pumpAndSettle();

      // Then
      expect(transfers.context.session.current, const Unauthenticated());
    });
  });

  group("Given the startup with the host's own implementations", () {
    testWidgets('When the micro app sends analytics, an error, a log entry, '
        'and a flag read, Then each reaches the host implementation with '
        'the micro app id', (tester) async {
      // Given
      final telemetry = RecordingTelemetry();
      final runtime = await own_host.SampleStartup.run(
        tester.pumpWidget,
        microApp: transfers,
        standIns: standIns,
        telemetry: telemetry,
      );
      addTearDown(runtime.dispose);
      await tester.pumpAndSettle();
      final context = transfers.context;

      // When
      await transfers.logTransferStarted();
      await context.crashReporter.recordError(StateError('x'), null);
      context.logger.info('loaded');
      context.featureFlags.valueOf(
        const BoolFeatureFlag(key: 'transfers.instant', defaultValue: false),
      );

      // Then
      expect(find.text('Transfers'), findsOneWidget);
      expect(telemetry.analytics.calls.last.arguments['properties'], {
        'amount_bucket': 'low',
        CoreTelemetryKeys.microAppId: 'transfers',
      });
      expect(
        telemetry.crashReporter.calls
            .lastWhere((call) => call.method == 'recordError')
            .arguments['context'],
        {CoreTelemetryKeys.microAppId: 'transfers'},
      );
      expect(telemetry.logger.calls.last.arguments['context'], {
        CoreTelemetryKeys.microAppId: 'transfers',
      });
      expect(
        telemetry.featureFlags.calls.map((call) => call.method),
        contains('valueOf'),
      );
    });
  });
}
