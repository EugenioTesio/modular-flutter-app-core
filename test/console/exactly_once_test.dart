// Feature: In a sample host run with Core's console implementations, every
// type of call logs its records exactly once, tagged and naming its micro
// app; nothing else reaches the print hook, apart from the framework's own
// report of a framework error; and no call goes to a vendor (FR-085,
// SC-004, SC-005).
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/implementations/telemetry/core_telemetry_log.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/sample_micro_apps/accounts_sample.dart';
import '../support/sample_micro_apps/transfers_sample.dart';

/// A sample host run that collects Core's records, the telemetry defaults'
/// records, printed lines, and the framework's own error reports.
final class _Run {
  final records = <String>[];
  final printed = <String>[];
  final presented = <FlutterErrorDetails>[];
  final flags = CoreFeatureFlags();
  final accounts = AccountsSample();
  final transfers = TransfersSample();
  late Zone coreZone;

  /// Starts the host, clears what startup logged, runs [body], and settles,
  /// all in a zone that collects telemetry records and printed lines.
  Future<void> run(WidgetTester tester, Future<void> Function() body) =>
      runZoned(
        () async {
          PlatformFakes.install();
          final originalPresent = FlutterError.presentError;
          FlutterError.presentError = presented.add;
          addTearDown(() => FlutterError.presentError = originalPresent);
          await CoreTestHost.start(
            tester,
            CoreTestHost.configuration(
              microApps: [accounts, transfers],
              initialLocation: '/accounts',
            ).copyWith(featureFlags: flags),
            printed: records,
            runner: (app) {
              coreZone = Zone.current;
              return tester.pumpWidget(app);
            },
          );
          records.clear();
          printed.clear();
          await body();
          await tester.pumpAndSettle();
        },
        zoneValues: {CoreTelemetryLog.sinkKey: records.add},
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => printed.add(line),
        ),
      );

  /// Records whose tag starts with [tag], such as `[network` for
  /// `[network #1]`.
  List<String> tagged(String tag) => [
    for (final record in records)
      if (record.startsWith(tag)) record,
  ];
}

void main() {
  group('Given a sample host run with the console implementations', () {
    late _Run run;

    setUp(() => run = _Run());

    void expectOnly(String tag, int count, String microAppId) {
      expect(run.records, hasLength(count), reason: '${run.records}');
      expect(run.tagged(tag), hasLength(count));
      for (final record in run.records) {
        expect(record, contains(microAppId));
      }
      expect(run.printed, isEmpty);
    }

    testWidgets('When a micro app logs an event, '
        'Then exactly one analytics record is logged', (tester) async {
      // When
      await run.run(tester, () => run.accounts.logEvent());

      // Then
      expectOnly('[analytics]', 1, 'accounts');
    });

    testWidgets('When a micro app logs a screen view, '
        'Then exactly one analytics record is logged', (tester) async {
      // When
      await run.run(tester, () => run.accounts.logScreenView());

      // Then
      expectOnly('[analytics]', 1, 'accounts');
    });

    testWidgets('When a micro app reports a handled error, '
        'Then exactly one crash record is logged', (tester) async {
      // When
      await run.run(tester, () => run.accounts.reportError(StateError('x')));

      // Then
      expectOnly('[crash]', 1, 'accounts');
    });

    testWidgets('When an asynchronous error escapes in the micro app, '
        'Then exactly one crash record is logged, marked uncaught', (
      tester,
    ) async {
      // When
      await run.run(tester, () async {
        run.coreZone.run(
          () => unawaited(Future<void>.error(StateError('not awaited'))),
        );
        await tester.pump();
      });

      // Then
      expectOnly('[crash]', 1, 'accounts');
      expect(run.records.single, contains('(uncaught)'));
    });

    testWidgets('When a framework error happens, Then the framework reports '
        'it once and exactly one crash record is logged', (tester) async {
      // When
      await run.run(tester, () async {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: StateError('build failed'),
            stack: StackTrace.current,
          ),
        );
      });

      // Then
      expect(run.presented, hasLength(1));
      expectOnly('[crash]', 1, 'accounts');
    });

    testWidgets('When a micro app writes a log entry, '
        'Then exactly one log record is logged', (tester) async {
      // When
      await run.run(tester, () async => run.accounts.logInfo('loaded'));

      // Then
      expectOnly('[log]', 1, 'accounts');
    });

    testWidgets('When a flag changes, '
        'Then exactly one flags record is logged', (tester) async {
      // When
      await run.run(
        tester,
        () async => run.flags.set(AccountsSample.newDashboard.key, true),
      );

      // Then
      expectOnly('[flags]', 1, 'accounts.new_dashboard');
    });

    testWidgets('When a micro app calls the backend, Then one request record '
        'and one outcome record are logged, and the HTTP client prints '
        'nothing', (tester) async {
      // When
      await run.run(
        tester,
        () => tester.runAsync(() => run.accounts.loadAccounts()),
      );

      // Then
      expectOnly('[network', 2, 'accounts');
    });

    testWidgets('When a micro app calls another micro app, '
        'Then one request record and one outcome record are logged', (
      tester,
    ) async {
      // When
      await run.run(tester, () => run.transfers.requestBalance('a1'));

      // Then
      expectOnly('[inter-module', 2, 'transfers');
    });

    testWidgets('When every telemetry call is made, '
        'Then none of them makes a backend or vendor call', (tester) async {
      // When
      await run.run(tester, () async {
        await run.accounts.logEvent();
        await run.accounts.logScreenView();
        await run.accounts.reportError(StateError('x'));
        run.accounts.logInfo('loaded');
        run.flags.set(AccountsSample.newDashboard.key, true);
      });

      // Then
      expect(run.tagged('[network'), isEmpty);
      expect(run.records, hasLength(5));
      expect(run.printed, isEmpty);
    });
  });
}
