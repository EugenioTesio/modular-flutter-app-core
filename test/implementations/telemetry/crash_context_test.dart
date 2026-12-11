// Feature: Each crash report names its micro app, an uncaught one also its
// route, a handled one's reason and context belong to it alone, quoted input
// never reaches the crash reporter, and only Core sets the user identifier
// (data-model.md CrashReport.stackTrace, CrashReport.reportingMicroApp,
// CrashReport.reason, CrashReport.context, CrashReport.routePattern, and
// CrashReport.routeMicroApp).
import 'dart:ui';

import 'package:core/core.dart';
import 'package:core/src/exceptions/core_scrubbed_error_exception.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/platform_fakes.dart';
import '../../support/recording_telemetry.dart';
import '../../support/sample_micro_apps/accounts_sample.dart';
import '../../support/sample_micro_apps/transfers_sample.dart';

const _quoted = 'card 4111-1111';

/// Accounts sample whose `initialize` fails on quoted input.
final class _FailingInitializeAccounts extends AccountsSample {
  @override
  Future<void> initialize() async {
    await super.initialize();
    throw const FormatException('Unexpected character', _quoted);
  }
}

/// Accounts sample whose `dispose` fails on quoted input.
final class _FailingDisposeAccounts extends AccountsSample {
  @override
  Future<void> dispose() async {
    await super.dispose();
    throw ArgumentError.value(_quoted, 'cardNumber', 'Not a card');
  }
}

/// A running Core over the given micro apps, with recording telemetry.
final class _Run {
  final telemetry = RecordingTelemetry();
  final records = <String>[];
  late CoreRuntime runtime;

  List<Map<String, Object?>> get reports => [
    for (final call in telemetry.crashReporter.calls)
      if (call.method == 'recordError') call.arguments,
  ];

  List<String?> get userIdentifiers => [
    for (final call in telemetry.crashReporter.calls)
      if (call.method == 'setUserIdentifier')
        call.arguments['pseudonymousId'] as String?,
  ];

  Future<void> start(
    WidgetTester tester, {
    required List<MicroApp> microApps,
    String initialLocation = '/home',
  }) async {
    PlatformFakes.install();
    runtime = await CoreTestHost.start(
      tester,
      telemetry.applyTo(
        CoreTestHost.configuration(
          microApps: microApps,
          initialLocation: initialLocation,
        ),
      ),
      printed: records,
    );
  }
}

void main() {
  group('Given an uncaught error', () {
    testWidgets('When it happens on an Accounts screen, '
        'Then its context holds the route and accounts', (tester) async {
      // Given
      final run = _Run();
      await run.start(
        tester,
        microApps: [AccountsSample(), TransfersSample()],
        initialLocation: '/accounts',
      );

      // When
      PlatformDispatcher.instance.onError!(StateError('x'), StackTrace.current);

      // Then
      expect(run.reports.single['context'], {
        CoreTelemetryKeys.route: '/accounts',
        CoreTelemetryKeys.microAppId: 'accounts',
      });
    });

    testWidgets('When it happens on a host route, '
        'Then its context holds the route and no micro app', (tester) async {
      // Given
      final run = _Run();
      await run.start(tester, microApps: [AccountsSample(), TransfersSample()]);

      // When
      PlatformDispatcher.instance.onError!(StateError('x'), StackTrace.current);

      // Then
      expect(run.reports.single['context'], {CoreTelemetryKeys.route: '/home'});
    });

    testWidgets('When it quotes its input, '
        'Then the crash reporter receives it scrubbed', (tester) async {
      // Given
      final run = _Run();
      await run.start(tester, microApps: [AccountsSample(), TransfersSample()]);

      // When
      PlatformDispatcher.instance.onError!(
        const FormatException('Unexpected character', _quoted),
        StackTrace.current,
      );

      // Then
      final error = run.reports.single['error'];
      expect(error, isA<CoreScrubbedErrorException>());
      expect('$error', isNot(contains(_quoted)));
    });
  });

  group('Given Transfers records handled errors', () {
    late _Run run;
    late TransfersSample transfers;

    setUp(() {
      run = _Run();
      transfers = TransfersSample();
    });

    testWidgets('When one has a reason and context and the next has none, '
        'Then each report carries only its own, and transfers', (tester) async {
      // Given
      await run.start(tester, microApps: [AccountsSample(), transfers]);
      final crashReporter = Injector.I
          .get<MicroAppContext>(instanceName: transfers.id)!
          .crashReporter;

      // When
      await crashReporter.recordError(
        StateError('first'),
        StackTrace.current,
        reason: 'transfer failed',
        context: {'step': 'confirm'},
      );
      await crashReporter.recordError(StateError('second'), null);

      // Then
      final [first, second] = run.reports;
      expect(first['reason'], 'transfer failed');
      expect(first['context'], {
        'step': 'confirm',
        CoreTelemetryKeys.microAppId: 'transfers',
      });
      expect(second['reason'], isNull);
      expect(second['context'], {CoreTelemetryKeys.microAppId: 'transfers'});
      expect(second['stackTrace'], isNull);
    });

    testWidgets('When one quotes its input, '
        'Then the crash reporter receives it scrubbed', (tester) async {
      // Given
      await run.start(tester, microApps: [AccountsSample(), transfers]);
      final crashReporter = Injector.I
          .get<MicroAppContext>(instanceName: transfers.id)!
          .crashReporter;

      // When
      await crashReporter.recordError(
        const FormatException('Unexpected character', _quoted),
        StackTrace.current,
      );

      // Then
      final error = run.reports.single['error'];
      expect(error, isA<CoreScrubbedErrorException>());
      expect('$error', 'FormatException: Unexpected character');
    });

    testWidgets('When it sets the user identifier, '
        'Then the call is ignored with one warning', (tester) async {
      // Given
      await run.start(tester, microApps: [AccountsSample(), transfers]);
      final crashReporter = Injector.I
          .get<MicroAppContext>(instanceName: transfers.id)!
          .crashReporter;
      final setByCore = run.userIdentifiers.length;

      // When
      await crashReporter.setUserIdentifier('someone-else');
      await crashReporter.setUserIdentifier('someone-else');

      // Then
      expect(run.userIdentifiers, hasLength(setByCore));
      expect(
        run.records.where((r) => r.contains('setUserIdentifier ignored')),
        [
          '[crash] transfers WARNING setUserIdentifier ignored: only Core '
              'sets the user identifier',
        ],
      );
    });
  });

  group('Given a micro app whose lifecycle step fails on quoted input', () {
    testWidgets('When its initialize fails, '
        'Then the crash reporter receives the error scrubbed', (tester) async {
      // Given
      final run = _Run();

      // When
      await run.start(
        tester,
        microApps: [_FailingInitializeAccounts(), TransfersSample()],
      );

      // Then
      final fromAccounts = run.reports.where(
        (report) =>
            (report['context']! as Map)[CoreTelemetryKeys.microAppId] ==
            'accounts',
      );
      expect(fromAccounts, isNotEmpty);
      for (final report in fromAccounts) {
        expect(report['error'], isA<CoreScrubbedErrorException>());
        expect('${report['error']}', isNot(contains(_quoted)));
      }
    });

    testWidgets('When its dispose fails, '
        'Then the crash reporter receives the error scrubbed', (tester) async {
      // Given
      final run = _Run();
      await run.start(
        tester,
        microApps: [_FailingDisposeAccounts(), TransfersSample()],
      );

      // When
      await run.runtime.dispose();

      // Then
      final fromAccounts = run.reports.where(
        (report) =>
            (report['context']! as Map)[CoreTelemetryKeys.microAppId] ==
            'accounts',
      );
      expect(fromAccounts, isNotEmpty);
      for (final report in fromAccounts) {
        expect(report['error'], isA<CoreScrubbedErrorException>());
        expect('${report['error']}', isNot(contains(_quoted)));
      }
    });
  });
}
