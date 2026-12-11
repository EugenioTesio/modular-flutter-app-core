// Host implementations of the four Foundations contracts that record every
// call, the way the App Shell passes its vendor implementations.
import 'dart:async';

import 'package:core/core.dart';

final class RecordedCall {
  const RecordedCall(this.method, this.arguments);

  final String method;
  final Map<String, Object?> arguments;

  @override
  String toString() => '$method $arguments';
}

final class RecordingAnalytics implements Analytics {
  final List<RecordedCall> calls = [];

  @override
  Future<void> logEvent(
    String name, {
    Map<String, Object> properties = const {},
  }) async => calls.add(
    RecordedCall('logEvent', {'name': name, 'properties': properties}),
  );

  @override
  Future<void> logScreenView(
    String screenName, {
    Map<String, Object> properties = const {},
  }) async => calls.add(
    RecordedCall('logScreenView', {
      'screenName': screenName,
      'properties': properties,
    }),
  );
}

final class RecordingCrashReporter implements CrashReporter {
  final List<RecordedCall> calls = [];

  @override
  Future<void> recordError(
    Object error,
    StackTrace? stackTrace, {
    String? reason,
    Map<String, Object> context = const {},
  }) async => calls.add(
    RecordedCall('recordError', {
      'error': error,
      'stackTrace': stackTrace,
      'reason': reason,
      'context': context,
    }),
  );

  @override
  Future<void> setUserIdentifier(String? pseudonymousId) async => calls.add(
    RecordedCall('setUserIdentifier', {'pseudonymousId': pseudonymousId}),
  );
}

final class RecordingAppLogger implements AppLogger {
  final List<RecordedCall> calls = [];

  @override
  void log(
    LogLevel level,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object> context = const {},
  }) => calls.add(
    RecordedCall('log', {
      'level': level,
      'message': message,
      'context': context,
    }),
  );
}

final class RecordingFeatureFlags implements FeatureFlags {
  RecordingFeatureFlags([this.values = const {}]);

  final Map<String, Object> values;
  final List<RecordedCall> calls = [];
  final StreamController<void> _changes = StreamController.broadcast();

  @override
  T valueOf<T extends Object>(FeatureFlag<T> flag) {
    calls.add(RecordedCall('valueOf', {'key': flag.key}));
    return switch (values[flag.key]) {
      final T value => value,
      _ => flag.defaultValue,
    };
  }

  @override
  Stream<void> get changes => _changes.stream;
}

/// The four recording implementations together.
final class RecordingTelemetry {
  final RecordingAnalytics analytics = RecordingAnalytics();
  final RecordingCrashReporter crashReporter = RecordingCrashReporter();
  final RecordingAppLogger logger = RecordingAppLogger();
  final RecordingFeatureFlags featureFlags = RecordingFeatureFlags();

  CoreConfiguration applyTo(CoreConfiguration configuration) =>
      configuration.copyWith(
        analytics: analytics,
        crashReporter: crashReporter,
        logger: logger,
        featureFlags: featureFlags,
      );
}
