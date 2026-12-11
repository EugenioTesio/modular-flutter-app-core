// Feature: A host implementation that throws or fails never fails a micro
// app's call, Core prints one warning per implementation and method, and
// feature flags notify listeners and answer without waiting.
import 'dart:async';

import 'package:core/src/console/core_console.dart';
import 'package:core/src/implementations/telemetry/micro_app_telemetry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foundations/foundations.dart';

const _flag = BoolFeatureFlag(key: 'new_transfer_flow', defaultValue: false);

/// Analytics whose calls throw, then return a failed future.
final class _BrokenAnalytics implements Analytics {
  var _calls = 0;

  @override
  Future<void> logEvent(
    String name, {
    Map<String, Object> properties = const {},
  }) {
    if ((_calls++).isEven) throw StateError('vendor down');
    return Future.error(TimeoutException('vendor slow'));
  }

  @override
  Future<void> logScreenView(
    String screenName, {
    Map<String, Object> properties = const {},
  }) => Future.error(StateError('vendor down'));
}

/// Crash reporter whose reports fail.
final class _BrokenCrashReporter implements CrashReporter {
  @override
  Future<void> recordError(
    Object error,
    StackTrace? stackTrace, {
    String? reason,
    Map<String, Object> context = const {},
  }) => Future.error(StateError('vendor down'));

  @override
  Future<void> setUserIdentifier(String? pseudonymousId) async {}
}

/// Logger that throws.
final class _BrokenLogger implements AppLogger {
  @override
  void log(
    LogLevel level,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object> context = const {},
  }) => throw StateError('vendor down');
}

/// Feature flags whose values change from outside, and whose reads can
/// throw.
final class _HostFlags implements FeatureFlags {
  final controller = StreamController<void>.broadcast();
  Map<String, Object> values = {};
  var throws = false;

  @override
  T valueOf<T extends Object>(FeatureFlag<T> flag) {
    if (throws) throw StateError('not fetched');
    return switch (values[flag.key]) {
      final T value => value,
      _ => flag.defaultValue,
    };
  }

  @override
  Stream<void> get changes => controller.stream;
}

void main() {
  late List<String> records;
  late MicroAppTelemetryWarnings warnings;

  setUp(() {
    records = [];
    warnings = MicroAppTelemetryWarnings(
      console: CoreConsole(
        environment: AppInfoEnvironment.development,
        isReleaseBuild: false,
        sink: records.add,
      ),
    );
  });

  group('Given a host analytics that throws and fails', () {
    test('When a micro app logs events and a screen view, '
        'Then every call completes, '
        'And one warning prints per method', () async {
      // Given
      final analytics = MicroAppAnalytics(
        inner: _BrokenAnalytics(),
        microAppId: 'accounts',
        warnings: warnings,
      );

      // When
      await analytics.logEvent('opened');
      await analytics.logEvent('opened');
      await analytics.logEvent('opened');
      await analytics.logScreenView('Accounts');

      // Then
      expect(records, [
        '[log] host WARNING _BrokenAnalytics.logEvent failed with StateError; '
            'later failures are not printed',
        '[log] host WARNING _BrokenAnalytics.logScreenView failed with '
            'StateError; later failures are not printed',
      ]);
    });
  });

  group('Given a host crash reporter whose reports fail', () {
    test('When a micro app records errors, '
        'Then every call completes, '
        'And one warning prints', () async {
      // Given
      final crashReporter = MicroAppCrashReporter(
        inner: _BrokenCrashReporter(),
        microAppId: 'accounts',
        warnings: warnings,
      );

      // When
      await crashReporter.recordError(StateError('a'), null);
      await crashReporter.recordError(StateError('b'), null);

      // Then
      expect(records, hasLength(1));
      expect(records.single, contains('_BrokenCrashReporter.recordError'));
    });
  });

  group('Given a host logger that throws', () {
    test('When a micro app logs, '
        'Then the call returns, '
        'And one warning prints', () {
      // Given
      final logger = MicroAppLogger(
        inner: _BrokenLogger(),
        microAppId: 'accounts',
        warnings: warnings,
      );

      // When
      logger.info('first');
      logger.error('second');

      // Then
      expect(records, hasLength(1));
      expect(records.single, contains('_BrokenLogger.log failed'));
    });
  });

  group("Given a host's feature flags", () {
    late _HostFlags host;
    late MicroAppFeatureFlags flags;

    setUp(() {
      host = _HostFlags();
      flags = MicroAppFeatureFlags(inner: host, warnings: warnings);
      addTearDown(host.controller.close);
    });

    test('When the implementation reports changed values, '
        'Then listeners are notified, '
        'And a read answers the new value at once', () async {
      // Given
      final notified = <bool>[];
      final subscription = flags.changes.listen(
        (_) => notified.add(flags.valueOf(_flag)),
      );
      addTearDown(subscription.cancel);

      // When
      host.values = {'new_transfer_flow': true};
      host.controller.add(null);
      await pumpEventQueue();

      // Then
      expect(notified, [true]);
    });

    test('When the changes stream reports an error, '
        'Then listeners see no error, '
        'And one warning prints', () async {
      // Given
      final errors = <Object>[];
      final subscription = flags.changes.listen((_) {}, onError: errors.add);
      addTearDown(subscription.cancel);

      // When
      host.controller
        ..addError(StateError('fetch failed'))
        ..addError(StateError('fetch failed'));
      await pumpEventQueue();

      // Then
      expect(errors, isEmpty);
      expect(records, hasLength(1));
      expect(records.single, contains('_HostFlags.changes failed'));
    });

    test('When a read throws, '
        'Then it answers the default at once, '
        'And one warning prints', () {
      // Given
      host
        ..values = {'new_transfer_flow': true}
        ..throws = true;

      // When
      final first = flags.valueOf(_flag);
      final second = flags.valueOf(_flag);

      // Then
      expect(first, isFalse);
      expect(second, isFalse);
      expect(records, hasLength(1));
      expect(records.single, contains('_HostFlags.valueOf failed'));
    });
  });
}
