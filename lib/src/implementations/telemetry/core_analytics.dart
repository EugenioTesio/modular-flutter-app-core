/// @docImport '../../bootstrap/core_configuration.dart';
library;

import 'dart:async';

import 'package:foundations/foundations.dart';

import 'core_telemetry_keys.dart';
import 'core_telemetry_log.dart';

/// Analytics implementation that logs each event and screen view, and sends
/// nothing anywhere.
///
/// Use this to see in a micro app's example which analytics a screen sends:
/// in the IDE's debug console or DevTools, or by listening to [events], for
/// example from a debug screen or a test.
///
/// This is **not** a vendor: nothing is stored or collected. The App Shell
/// passes its own implementation, such as one over Firebase Analytics, to
/// collect events.
///
/// Built-in: [CoreConfiguration.analytics] defaults to one, so an example
/// passes nothing.
///
/// Rules:
/// * Each call logs one `analytics` record through `dart:developer`'s
///   `log`, named after the calling micro app, or `host` for calls with no
///   micro app id. Nothing is logged in a release build.
/// * Credential fields in the logged properties are masked. [events] carries
///   the properties as given, so keep it inside the app.
///
/// Usage from a micro app:
/// ```dart
/// await context.analytics.logEvent(
///   'transfer_started',
///   properties: {'amount_bucket': 'low'},
/// );
/// // Logs: [analytics] transfers sent event transfer_started {amount_bucket: low}
/// ```
final class CoreAnalytics implements Analytics {
  /// Creates a logging analytics implementation.
  CoreAnalytics();

  final StreamController<CoreAnalyticsEvent> _events =
      StreamController.broadcast();

  /// Stream of every event and screen view this implementation receives,
  /// in order. Each listener gets only what comes after it subscribes.
  Stream<CoreAnalyticsEvent> get events => _events.stream;

  @override
  Future<void> logEvent(
    String name, {
    Map<String, Object> properties = const {},
  }) async => _record(
    CoreAnalyticsEvent(name: name, isScreenView: false, properties: properties),
  );

  @override
  Future<void> logScreenView(
    String screenName, {
    Map<String, Object> properties = const {},
  }) async => _record(
    CoreAnalyticsEvent(
      name: screenName,
      isScreenView: true,
      properties: properties,
    ),
  );

  /// Closes [events], without waiting for its listeners.
  ///
  /// Core never calls it: the instance belongs to the configuration. Later
  /// calls are still logged.
  Future<void> dispose() async => unawaited(_events.close());

  void _record(CoreAnalyticsEvent event) {
    CoreTelemetryLog.write(
      CoreTelemetryLog.analytics(
        isScreenView: event.isScreenView,
        name: event.name,
        properties: event.properties,
      ),
    );
    if (!_events.isClosed) _events.add(event);
  }
}

/// Value that describes one event or screen view that [CoreAnalytics]
/// received.
///
/// Use this to check in a test or a debug screen what a micro app sent.
///
/// This is **not** sent anywhere: it exists only in [CoreAnalytics.events].
///
/// Usage from a micro app example's test:
/// ```dart
/// final events = <CoreAnalyticsEvent>[];
/// analytics.events.listen(events.add);
/// ```
final class CoreAnalyticsEvent {
  /// Creates an analytics event.
  ///
  /// Parameters:
  /// * [name] - The event or screen name.
  /// * [isScreenView] - Whether it was a screen view.
  /// * [properties] - Optional properties; defaults to empty.
  const CoreAnalyticsEvent({
    required this.name,
    required this.isScreenView,
    this.properties = const {},
  });

  /// Name of the event, or of the screen for a screen view.
  final String name;

  /// Whether it was a screen view rather than an event.
  final bool isScreenView;

  /// Properties as given, with Core's [CoreTelemetryKeys.microAppId] for a
  /// call from a micro app.
  final Map<String, Object> properties;
}
