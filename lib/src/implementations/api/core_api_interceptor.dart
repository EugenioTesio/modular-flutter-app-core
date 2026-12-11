/// @docImport '../../bootstrap/core_configuration.dart';
/// @docImport 'core_api_header.dart';
library;

import 'dart:collection';

import 'package:foundations/foundations.dart';

/// Contract for code that runs before each backend call made through Core's
/// API client.
///
/// Use this to add headers that depend on state, such as an access token, or
/// to stop a call that can't succeed, such as one made after the session
/// expired.
///
/// This is **not** a [CoreApiHeader]: an API header is static configuration and
/// can't be `Authorization`; an interceptor can set it.
///
/// Built-in: Core runs the host's interceptors, from
/// [CoreConfiguration.apiInterceptors], in list order, after the API headers
/// and before sending. Core doesn't know what they do. `core_kit` adds the
/// auth micro app's, which checks the session and attaches the access token.
///
/// Rules:
/// * Later interceptors see the headers earlier ones set. A header an
///   interceptor sets replaces a same-named request or API header.
/// * An `Err` stops the call: no later interceptor runs, nothing is sent, and
///   the caller gets that exception.
/// * An interceptor that throws stops the call with
///   [ApiExceptionType.unknown], and Core logs a warning that names the
///   interceptor, never the error's message.
/// * There is no time limit of its own: the call's timeout counts from the
///   first interceptor.
/// * Core masks every header an interceptor sets in its console lines, and it
///   never reaches logs, analytics, crash reports, or traces.
///
/// Usage from a host:
/// ```dart
/// final class DeviceIdInterceptor implements CoreApiInterceptor {
///   const DeviceIdInterceptor(this.deviceId);
///
///   final String deviceId;
///
///   @override
///   Future<Result<void, ApiException>> onRequest(CoreApiCall call) async {
///     call.headers['X-Device-Id'] = deviceId;
///     return const Ok(null);
///   }
/// }
/// ```
abstract interface class CoreApiInterceptor {
  /// Decides what happens to one call before it is sent.
  ///
  /// Parameters:
  /// * [call] - The method, the resolved address, the caller, and the
  ///   headers set so far, which the interceptor can add to or replace.
  ///
  /// Returns `Ok` to let the call go on, or `Err` with an [ApiException] to
  /// stop it.
  Future<Result<void, ApiException>> onRequest(CoreApiCall call);
}

/// Value that describes one backend call, as a [CoreApiInterceptor] sees it.
///
/// Use this inside [CoreApiInterceptor.onRequest] to read where the call
/// goes, and to add or replace its headers.
///
/// This is **not** the request a micro app sent: it carries no body, so an
/// interceptor can't read or change the payload.
///
/// Built-in: Core builds one per call, after resolving the address and
/// setting the API headers.
///
/// Usage from a host:
/// ```dart
/// if (call.uri.path.startsWith('/payments/')) {
///   call.headers['X-Payment-Flow'] = 'v2';
/// }
/// ```
final class CoreApiCall {
  /// Creates a call description.
  ///
  /// Parameters:
  /// * [method] - The call's HTTP method.
  /// * [uri] - The resolved address, query included.
  /// * [owner] - Optional id of the calling micro app; `null` for the host.
  /// * [headers] - The headers set so far; copied into a case-insensitive
  ///   map.
  CoreApiCall({
    required this.method,
    required this.uri,
    this.owner,
    Map<String, String> headers = const {},
  }) : headers = caseInsensitiveHeaders(headers);

  /// HTTP method of the call.
  final ApiMethod method;

  /// Resolved address of the call, query included.
  final Uri uri;

  /// Optional id of the calling micro app; `null` for the host.
  final String? owner;

  /// Headers the call will send, compared without case. An interceptor can
  /// add to it or replace a value.
  final Map<String, String> headers;

  /// Returns a mutable copy of [headers] whose keys compare without case,
  /// keeping the first spelling of each name.
  ///
  /// Parameters:
  /// * [headers] - The headers to copy.
  static Map<String, String> caseInsensitiveHeaders(
    Map<String, String> headers,
  ) => LinkedHashMap<String, String>(
    equals: (a, b) => a.toLowerCase() == b.toLowerCase(),
    hashCode: (key) => key.toLowerCase().hashCode,
  )..addAll(headers);

  @override
  String toString() =>
      'CoreApiCall(${method.name} $uri, owner: ${owner ?? 'host'}, '
      'headers: ${headers.keys.toList()})';
}
