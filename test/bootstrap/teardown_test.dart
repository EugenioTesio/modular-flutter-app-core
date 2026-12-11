// Feature: dispose tears down the micro apps in reverse order, then Core's
// own resources and its default implementations, leaves the host's
// implementations to the host, and leaves nothing behind.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/recording_telemetry.dart';
import '../support/sample_micro_apps/accounts_sample.dart';
import '../support/sample_micro_apps/transfers_sample.dart';

final class _LoggedAccounts extends AccountsSample {
  _LoggedAccounts(this.log, {this.failing = false});

  final List<String> log;
  final bool failing;

  @override
  Future<void> dispose() async {
    log.add(id);
    await super.dispose();
    if (failing) throw StateError('dispose failed');
  }
}

final class _LoggedTransfers extends TransfersSample {
  _LoggedTransfers(this.log);

  final List<String> log;

  @override
  Future<void> dispose() async {
    log.add(id);
    await super.dispose();
  }
}

void main() {
  setUp(PlatformFakes.install);

  group("Given a running Core with the host's implementations", () {
    testWidgets('When it is disposed, '
        'Then the micro apps go in reverse order and a failing one is '
        'reported with its id', (tester) async {
      // Given
      final disposals = <String>[];
      final telemetry = RecordingTelemetry();
      final runtime = await CoreTestHost.start(
        tester,
        telemetry.applyTo(
          CoreTestHost.configuration(
            microApps: [
              _LoggedAccounts(disposals, failing: true),
              _LoggedTransfers(disposals),
            ],
          ),
        ),
      );

      // When
      await runtime.dispose();

      // Then
      expect(disposals, ['transfers', 'accounts']);
      final report = telemetry.crashReporter.calls.lastWhere(
        (call) => call.method == 'recordError',
      );
      expect(report.arguments['reason'], 'micro app failed to dispose');
      expect(report.arguments['context'], {
        CoreTelemetryKeys.microAppId: 'accounts',
      });
      expect(runtime.state, CoreRuntimeState.disposed);
    });

    testWidgets('When dispose is called twice, '
        'Then the second call does nothing', (tester) async {
      // Given
      final disposals = <String>[];
      final telemetry = RecordingTelemetry();
      final runtime = await CoreTestHost.start(
        tester,
        telemetry.applyTo(
          CoreTestHost.configuration(microApps: [_LoggedTransfers(disposals)]),
        ),
      );
      await runtime.dispose();
      final calls = telemetry.crashReporter.calls.length;

      // When
      await runtime.dispose();

      // Then
      expect(disposals, ['transfers']);
      expect(telemetry.crashReporter.calls, hasLength(calls));
    });

    testWidgets('When it is disposed, '
        "Then the configuration's default flags keep notifying", (
      tester,
    ) async {
      // Given
      final configuration = CoreTestHost.configuration(
        microApps: [TransfersSample()],
      );
      final flags = configuration.featureFlags as CoreFeatureFlags;
      final runtime = await CoreTestHost.start(tester, configuration);
      var notified = 0;
      final subscription = flags.changes.listen((_) => notified++);
      addTearDown(subscription.cancel);

      // When
      await runtime.dispose();
      flags.set('new_transfers', true);
      await tester.pump();

      // Then
      expect(notified, 1);
    });
  });

  group('Given two runs one after the other', () {
    testWidgets('When the second starts after the first is disposed, '
        'Then it shares no session, store, or registry with the first', (
      tester,
    ) async {
      // Given
      final first = AccountsSample();
      final firstRuntime = await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [first]),
      );
      await firstRuntime.dispose();

      // When
      final second = AccountsSample();
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [second]),
      );

      // Then
      final a = first.context;
      final b = second.context;
      expect(identical(a.session, b.session), isFalse);
      expect(identical(a.keyValueStore, b.keyValueStore), isFalse);
      expect(identical(a.communication, b.communication), isFalse);
      expect(
        b.communication.isRegistered(
          url: '/accounts/v1/balances',
          type: EndpointType.data,
        ),
        isTrue,
      );
    });
  });
}
