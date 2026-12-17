import 'package:flutter/foundation.dart';
import 'package:foundations/foundations.dart';

/// Value that holds one environment's settings: the backend's base address
/// and the time limit of each call.
///
/// Use this in a host's configuration, once per [AppInfoEnvironment] the
/// host can start in, keyed by that environment.
///
/// This is **not** where a host's own implementations get their settings,
/// such as a Firebase project for each environment: Core has no vendor
/// types, so those settings go to the implementations themselves.
///
/// Built-in: Core picks the entry for the environment it was started in, and
/// stops startup when there is none. It resolves every relative call path
/// against [baseUrl].
///
/// Rules:
/// * [baseUrl] must be an absolute `http` or `https` address, or startup
///   stops. Its path is a prefix for every relative call path.
/// * [callTimeout] applies to each network exchange separately: each sending
///   of a call, from the first API header to the decoded answer, and the API
///   interceptors' `onError` after a failure. A retried call gets it again.
///
/// Usage from a host:
/// ```dart
/// environmentValues: {
///   AppInfoEnvironment.development: CoreEnvironmentValues(
///     baseUrl: Uri.parse('https://dev.api.example.com'),
///   ),
///   AppInfoEnvironment.production: CoreEnvironmentValues(
///     baseUrl: Uri.parse('https://api.example.com/v2'),
///     callTimeout: const Duration(seconds: 20),
///   ),
/// },
/// ```
@immutable
final class CoreEnvironmentValues {
  /// Creates one environment's settings.
  ///
  /// Parameters:
  /// * [baseUrl] - The backend's absolute `http` or `https` address.
  /// * [callTimeout] - Optional time limit of each network exchange;
  ///   defaults to 30 seconds.
  const CoreEnvironmentValues({
    required this.baseUrl,
    this.callTimeout = const Duration(seconds: 30),
  });

  /// Backend's absolute `http` or `https` address, such as
  /// `https://api.example.com/v2`.
  final Uri baseUrl;

  /// Time limit of each network exchange. When it passes, the call returns an
  /// [ApiException] of type [ApiExceptionType.timeout].
  final Duration callTimeout;

  @override
  bool operator ==(Object other) =>
      other is CoreEnvironmentValues &&
      other.baseUrl == baseUrl &&
      other.callTimeout == callTimeout;

  @override
  int get hashCode => Object.hash(baseUrl, callTimeout);

  @override
  String toString() =>
      'CoreEnvironmentValues($baseUrl, callTimeout: $callTimeout)';
}
