// Feature: Core's default analytics, crash reporter, and logger implement the
// Foundations contracts, log one masked record per call through
// dart:developer, publish each call on a stream, and send nothing anywhere.
import 'package:core/core.dart';
import 'package:core/src/implementations/telemetry/core_telemetry_log.dart';
import 'package:core/src/implementations/telemetry/micro_app_telemetry.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const _jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ1MSJ9.c2lnbmF0dXJlLXNlY3JldA';

void main() {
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
