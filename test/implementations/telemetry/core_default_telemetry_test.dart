// Feature: Core's default analytics, crash reporter, and logger implement the
// Foundations contracts, log one masked record per call through
// dart:developer, publish each call on a stream, and send nothing anywhere
// (FR-021–FR-024, FR-096; contracts/console-lines.md "Records by tag").
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/implementations/telemetry/core_telemetry_log.dart';
import 'package:core/src/implementations/telemetry/micro_app_telemetry.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/platform_fakes.dart';
import '../../support/recording_telemetry.dart';
import '../../support/sample_micro_apps/accounts_sample.dart';
import '../../support/sample_micro_apps/transfers_sample.dart';

const _jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ1MSJ9.c2lnbmF0dXJlLXNlY3JldA';

/// Tags of the records that only the telemetry defaults log.
const _telemetryTags = ['[analytics]', '[crash]', '[log]', '[flags]'];

/// A full bootstrap over the sample micro apps, with the telemetry records
/// collected through [CoreTelemetryLog.sinkKey].
final class _Run {
  final List<String> telemetry = [];
  final List<String> console = [];
  late AccountsSample accounts;

  /// Starts Core with [configure] applied to the test host's
  /// configuration, then runs [body], all inside the zone that holds the
  /// telemetry sink. Records logged during startup, such as the container's
  /// own log entries, are dropped before [body] runs.
  Future<void> start(
    WidgetTester tester, {
    required CoreConfiguration Function(CoreConfiguration) configure,
    required Future<void> Function() body,
  }) => runZoned(() async {
    PlatformFakes.install();
    accounts = AccountsSample();
    await CoreTestHost.start(
      tester,
      configure(
        CoreTestHost.configuration(microApps: [accounts, TransfersSample()]),
      ),
      printed: console,
    );
    telemetry.clear();
    await body();
    await tester.pumpAndSettle();
  }, zoneValues: {CoreTelemetryLog.sinkKey: telemetry.add});

  List<String> tagged(String tag) => [
    for (final record in telemetry)
      if (record.startsWith(tag)) record,
  ];
}

void main() {
  group("Given a running Core with the telemetry defaults", () {
    late _Run run;
    late CoreAnalytics analytics;
    late CoreCrashReporter crashReporter;
    late CoreAppLogger logger;
    late CoreFeatureFlags flags;

    setUp(() {
      run = _Run();
      analytics = CoreAnalytics();
      crashReporter = CoreCrashReporter();
      logger = CoreAppLogger();
      flags = CoreFeatureFlags();
    });

    CoreConfiguration withDefaults(CoreConfiguration configuration) =>
        configuration.copyWith(
          analytics: analytics,
          crashReporter: crashReporter,
          logger: logger,
          featureFlags: flags,
        );

    testWidgets('When a micro app sends an event and a screen view, '
        'Then each logs one analytics record and one events item, with '
        'every property', (tester) async {
      // Given
      final events = <CoreAnalyticsEvent>[];
      analytics.events.listen(events.add);

      // When
      await run.start(
        tester,
        configure: withDefaults,
        body: () async {
          await run.accounts.logEvent();
          await run.accounts.logScreenView();
        },
      );

      // Then
      expect(run.tagged('[analytics]'), [
        '[analytics] accounts sent event accounts_opened {source: home}',
        '[analytics] accounts sent screen accounts_list',
      ]);
      expect(
        [for (final event in events) event.name],
        ['accounts_opened', 'accounts_list'],
      );
      expect(
        [for (final event in events) event.properties],
        [
          {'source': 'home', CoreTelemetryKeys.microAppId: 'accounts'},
          {CoreTelemetryKeys.microAppId: 'accounts'},
        ],
      );
    });

    testWidgets('When a micro app reports a handled error, '
        'Then one crash record shows the type, the message, the reason, '
        'the context, and up to five frames', (tester) async {
      // Given
      final reports = <CoreCrashReport>[];
      crashReporter.reports.listen(reports.add);

      // When
      await run.start(
        tester,
        configure: withDefaults,
        body: () => run.accounts.reportError(StateError('balance missing')),
      );

      // Then
      final lines = run.tagged('[crash]').single.split('\n');
      expect(
        lines.first,
        '[crash] accounts sent Bad state: balance missing | reason: balance '
        'refresh failed | context: {accountCount: 2}',
      );
      expect(lines.skip(1).length, inInclusiveRange(1, 5));
      expect(reports, hasLength(1));
    });

    testWidgets('When a micro app logs at every level, '
        'Then each entry logs one record', (tester) async {
      // When
      await run.start(
        tester,
        configure: withDefaults,
        body: () async {
          run.accounts.context.logger
            ..debug('starting')
            ..info('loaded')
            ..warning('slow')
            ..error('failed');
        },
      );

      // Then
      expect(run.tagged('[log]'), [
        '[log] accounts sent debug starting',
        '[log] accounts sent info loaded',
        '[log] accounts sent warning slow',
        '[log] accounts sent error failed',
      ]);
    });

    testWidgets('When a flag is read twice without a value, then set, '
        'Then one fallback record and one change record are logged', (
      tester,
    ) async {
      // When
      await run.start(
        tester,
        configure: withDefaults,
        body: () async {
          run.accounts
            ..readFlag()
            ..readFlag();
          flags.set(AccountsSample.newDashboard.key, true);
        },
      );

      // Then
      expect(run.tagged('[flags]'), [
        '[flags] host received accounts.new_dashboard fell back to default '
            'false',
        '[flags] host received accounts.new_dashboard: unset -> true',
      ]);
    });

    testWidgets('When the micro apps make telemetry calls, '
        "Then Core's console logs none of them, so each is logged once", (
      tester,
    ) async {
      // When
      await run.start(
        tester,
        configure: withDefaults,
        body: () async {
          await run.accounts.logEvent();
          await run.accounts.reportError(StateError('x'));
          run.accounts.logInfo('opened');
        },
      );

      // Then
      expect(run.telemetry, hasLength(3));
      expect(
        run.console.where((record) => _telemetryTags.any(record.startsWith)),
        isEmpty,
      );
    });
  });

  group("Given a running Core with the host's recording implementations", () {
    testWidgets('When the micro apps make telemetry calls, '
        'Then the implementations get them and Core logs no telemetry '
        'record', (tester) async {
      // Given
      final run = _Run();
      final recording = RecordingTelemetry();

      // When
      await run.start(
        tester,
        configure: recording.applyTo,
        body: () async {
          await run.accounts.logEvent();
          await run.accounts.reportError(StateError('x'));
          run.accounts
            ..logInfo('opened')
            ..readFlag();
        },
      );

      // Then
      expect(run.telemetry, isEmpty);
      expect(
        run.console.where((record) => _telemetryTags.any(record.startsWith)),
        isEmpty,
      );
      expect(recording.analytics.calls, hasLength(1));
      expect([
        for (final call in recording.crashReporter.calls)
          if (call.method == 'recordError') call,
      ], hasLength(1));
      expect([
        for (final call in recording.logger.calls)
          if (call.arguments['message'] == 'opened') call,
      ], hasLength(1));
    });
  });

  group("Given Core's analytics behind a micro app's analytics", () {
    late CoreAnalytics inner;
    late Analytics analytics;
    late List<CoreAnalyticsEvent> events;

    setUp(() {
      inner = CoreAnalytics();
      analytics = MicroAppAnalytics(inner: inner, microAppId: 'transfers');
      events = [];
      inner.events.listen(events.add);
    });

    test('When an event and a screen view are sent, '
        'Then the stream carries both with the micro app id', () async {
      // When
      await analytics.logEvent(
        'transfer_started',
        properties: {'amount_bucket': 'low'},
      );
      await analytics.logScreenView('transfer_review');
      await pumpEventQueue();

      // Then
      expect(
        [for (final event in events) (event.name, event.isScreenView)],
        [('transfer_started', false), ('transfer_review', true)],
      );
      expect(
        [for (final event in events) event.properties],
        [
          {'amount_bucket': 'low', CoreTelemetryKeys.microAppId: 'transfers'},
          {CoreTelemetryKeys.microAppId: 'transfers'},
        ],
      );
    });

    test('When the events are logged, '
        'Then each record is named after the micro app', () async {
      // When
      await analytics.logEvent(
        'transfer_started',
        properties: {'amount_bucket': 'low'},
      );
      await analytics.logScreenView('transfer_review');
      await pumpEventQueue();

      // Then
      expect(
        [
          for (final event in events)
            CoreTelemetryLog.recordOf(
              CoreTelemetryLog.analytics(
                isScreenView: event.isScreenView,
                name: event.name,
                properties: event.properties,
              ),
            ),
        ],
        [
          '[analytics] transfers sent event transfer_started '
              '{amount_bucket: low}',
          '[analytics] transfers sent screen transfer_review',
        ],
      );
    });

    test('When a property holds a credential, '
        'Then the record masks it and the stream keeps it', () async {
      // When
      await analytics.logEvent(
        'signed_in',
        properties: {'token': 'abc', 'note': _jwt},
      );
      await pumpEventQueue();

      // Then
      final event = events.single;
      expect(
        CoreTelemetryLog.recordOf(
          CoreTelemetryLog.analytics(
            isScreenView: false,
            name: event.name,
            properties: event.properties,
          ),
        ),
        '[analytics] transfers sent event signed_in {token: ***, note: ***}',
      );
      expect(event.properties['token'], 'abc');
    });

    test('When it is disposed, '
        'Then later calls still complete and reach no listener', () async {
      // Given
      await inner.dispose();

      // When
      final call = analytics.logEvent('opened');

      // Then
      await expectLater(call, completes);
      expect(events, isEmpty);
    });
  });

  group("Given Core's crash reporter", () {
    late CoreCrashReporter reporter;
    late List<CoreCrashReport> reports;

    setUp(() {
      reporter = CoreCrashReporter();
      reports = [];
      reporter.reports.listen(reports.add);
    });

    String recordOf(CoreCrashReport report) => CoreTelemetryLog.recordOf(
      CoreTelemetryLog.crash(
        error: report.error,
        stackTrace: report.stackTrace,
        reason: report.reason,
        context: report.context,
      ),
    );

    test('When a micro app reports a handled error, '
        'Then one record shows its type, message, reason, context, and up '
        'to five frames', () async {
      // Given
      final wrapped = MicroAppCrashReporter(
        inner: reporter,
        microAppId: 'accounts',
      );

      // When
      await wrapped.recordError(
        StateError('balance missing'),
        StackTrace.current,
        reason: 'refresh failed',
        context: {'attempt': 2},
      );
      await pumpEventQueue();

      // Then
      final lines = recordOf(reports.single).split('\n');
      expect(
        lines.first,
        '[crash] accounts sent Bad state: balance missing | reason: refresh '
        'failed | context: {attempt: 2}',
      );
      expect(lines.skip(1), hasLength(CoreTelemetryLog.stackFrameCount));
    });

    test('When an uncaught error is reported with its route, '
        'Then the record shows the route and the uncaught mark', () async {
      // When
      await reporter.recordError(
        FlutterError('layout failed'),
        StackTrace.current,
        reason: CoreTelemetryKeys.uncaughtReason,
        context: {
          CoreTelemetryKeys.route: '/accounts/details/:accountId',
          CoreTelemetryKeys.microAppId: 'accounts',
        },
      );
      await pumpEventQueue();

      // Then
      expect(reports.single.reason, CoreTelemetryKeys.uncaughtReason);
      expect(
        recordOf(reports.single),
        '[crash] accounts sent FlutterError | route: '
        '/accounts/details/:accountId (accounts) (uncaught)',
      );
    });

    test('When an error quotes its input, '
        'Then the record leaves the input out', () async {
      // When
      await reporter.recordError(
        const FormatException('bad pin', '1234'),
        null,
      );
      await pumpEventQueue();

      // Then
      expect(
        recordOf(reports.single),
        '[crash] host sent FormatException: bad pin',
      );
    });

    test('When a user identifier is set, '
        'Then it is kept and nothing is reported', () async {
      // When
      await reporter.setUserIdentifier('user-8f3a');
      await pumpEventQueue();

      // Then
      expect(reporter.userIdentifier, 'user-8f3a');
      expect(reports, isEmpty);
    });
  });

  group("Given Core's logger behind a micro app's logger", () {
    test('When entries of every level are logged, '
        'Then the stream carries all of them, and an error record shows the '
        'error on its own line', () async {
      // Given
      final inner = CoreAppLogger();
      final entries = <CoreLogEntry>[];
      inner.entries.listen(entries.add);
      final logger = MicroAppLogger(inner: inner, microAppId: 'accounts');

      // When
      logger
        ..debug('starting')
        ..info('loaded', context: {'count': 3})
        ..warning('slow', context: {'ms': 900})
        ..error('failed', error: StateError('x'));
      await pumpEventQueue();

      // Then
      expect(
        [for (final entry in entries) entry.level],
        [LogLevel.debug, LogLevel.info, LogLevel.warning, LogLevel.error],
      );
      expect(
        [
          for (final entry in entries)
            CoreTelemetryLog.recordOf(
              CoreTelemetryLog.log(
                level: entry.level,
                message: entry.message,
                error: entry.error,
                context: entry.context,
              ),
            ),
        ],
        [
          '[log] accounts sent debug starting',
          '[log] accounts sent info loaded {count: 3}',
          '[log] accounts sent warning slow {ms: 900}',
          '[log] accounts sent error failed\n    error: Bad state: x',
        ],
      );
    });
  });

  group('Given a host implementation that throws', () {
    test("When a micro app calls it, Then the micro app's call completes", () {
      // Given
      final analytics = MicroAppAnalytics(
        inner: _ThrowingAnalytics(),
        microAppId: 'accounts',
      );

      // When / Then
      expect(analytics.logEvent('opened'), completes);
    });
  });
}

final class _ThrowingAnalytics implements Analytics {
  @override
  Future<void> logEvent(
    String name, {
    Map<String, Object> properties = const {},
  }) async => throw StateError('vendor down');

  @override
  Future<void> logScreenView(
    String screenName, {
    Map<String, Object> properties = const {},
  }) async => throw StateError('vendor down');
}
