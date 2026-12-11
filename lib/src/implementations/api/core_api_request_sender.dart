import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:foundations/foundations.dart';

import '../../console/core_console.dart';
import '../../console/core_console_line.dart';
import 'core_api_exception_classifier.dart';
import 'core_api_interceptor.dart';
import 'core_api_transport.dart';
import 'core_api_header.dart';

/// Sender that every call of Core's API client goes through, in order:
/// validate, resolve, API headers, interceptors, send, classify, the 401
/// rule, and the console records.
///
/// Built-in: Core creates one per bootstrap and shares it between the
/// per-caller clients. It never throws: every outcome is an [ApiResponse] or
/// an [ApiException].
///
/// Each call logs a `network` request record and an outcome record that
/// share a call id. Credential headers, API headers, headers an interceptor
/// set, and credential body fields are masked, and long bodies are cut.
final class CoreApiRequestSender {
  /// Creates a request sender.
  ///
  /// Parameters:
  /// * [transport] - The transport that carries the calls.
  /// * [baseUrl] - The environment's base address.
  /// * [callTimeout] - Time a whole call may take.
  /// * [apiHeaders] - Optional headers the host adds to every call.
  /// * [interceptors] - Optional interceptors the host runs before each call.
  /// * [onWarning] - Optional function that receives each warning, such as a
  ///   skipped API header; never given a header's value.
  /// * [console] - Optional console that receives the `network` records;
  ///   `null` logs nothing.
  CoreApiRequestSender({
    required this.transport,
    required this.baseUrl,
    required this.callTimeout,
    this.apiHeaders = const [],
    this.interceptors = const [],
    this.onWarning,
    this.console,
  });

  /// Transport that carries the calls.
  final CoreApiTransport transport;

  /// Environment's base address; its path prefixes every call's path.
  final Uri baseUrl;

  /// Time a whole call may take, from the first API header to the decoded
  /// answer.
  final Duration callTimeout;

  /// Headers the host adds to every call.
  final List<CoreApiHeader> apiHeaders;

  /// Interceptors the host runs before each call, in list order.
  final List<CoreApiInterceptor> interceptors;

  /// Optional function that receives each warning.
  final void Function(String message)? onWarning;

  /// Optional console that receives the `network` records.
  final CoreConsole? console;

  static const _formContentType = 'application/x-www-form-urlencoded';

  static RegExp get _headerName => RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$");
  static RegExp get _headerValue => RegExp(r'^[\t\x20-\x7E\x80-\xFF]*$');

  /// Sends one request.
  ///
  /// Parameters:
  /// * [request] - The micro app's request.
  /// * [owner] - Optional id of the calling micro app; `null` for the host.
  ///
  /// Returns `Ok` with the decoded response for a status from 200 to 399, or
  /// `Err` with exactly one [ApiExceptionType]. Never throws.
  Future<Result<ApiResponse, ApiException>> send(
    ApiRequest request, {
    String? owner,
  }) async {
    final records = _CoreNetworkRecords(
      console: console,
      request: request,
      owner: owner,
      apiHeaderNames: {for (final header in apiHeaders) header.name},
    );
    final result = await _send(request, owner, records);
    records.outcome(result);
    return result;
  }

  Future<Result<ApiResponse, ApiException>> _send(
    ApiRequest request,
    String? owner,
    _CoreNetworkRecords records,
  ) async {
    try {
      final body = validate(request);
      if (body == null) {
        return const Err(ApiException(type: ApiExceptionType.invalidRequest));
      }
      final uri = resolve(baseUrl, request);
      final cancelToken = CancelToken();
      return await _exchange(
        request,
        uri,
        body.value,
        owner,
        cancelToken,
        records,
      ).timeout(
        callTimeout,
        onTimeout: () {
          cancelToken.cancel();
          return const Err(ApiException(type: ApiExceptionType.timeout));
        },
      );
    } on Object {
      return const Err(ApiException(type: ApiExceptionType.unknown));
    }
  }

  Future<Result<ApiResponse, ApiException>> _exchange(
    ApiRequest request,
    Uri uri,
    Object? body,
    String? owner,
    CancelToken cancelToken,
    _CoreNetworkRecords records,
  ) async {
    final call = CoreApiCall(
      method: request.method,
      uri: uri,
      owner: owner,
      headers: request.headers,
    );
    if (body is String && !call.headers.containsKey('content-type')) {
      call.headers['Content-Type'] = 'application/json';
    }
    await _applyApiHeaders(call);
    final beforeInterceptors = Map.of(call.headers);
    for (final interceptor in interceptors) {
      final Result<void, ApiException> outcome;
      try {
        outcome = await interceptor.onRequest(call);
      } on Object {
        onWarning?.call(
          'API interceptor ${interceptor.runtimeType} failed, call stopped',
        );
        return const Err(ApiException(type: ApiExceptionType.unknown));
      }
      if (outcome case Err(:final exception)) return Err(exception);
    }
    records.sent(
      call.headers,
      maskedNames: {
        for (final MapEntry(:key, :value) in call.headers.entries)
          if (beforeInterceptors[key] != value) key,
      },
    );
    final CoreApiTransportAnswer answer;
    try {
      answer = await transport.send(
        method: request.method,
        uri: uri,
        headers: Map.of(call.headers),
        body: body,
        cancelToken: cancelToken,
      );
    } on Object catch (error) {
      return Err(ApiException(type: CoreApiExceptionClassifier.ofError(error)));
    }
    return classify(answer);
  }

  Future<void> _applyApiHeaders(CoreApiCall call) async {
    for (final header in apiHeaders) {
      String? value;
      try {
        value = await header
            .value(call.method, call.uri)
            .timeout(header.timeLimit);
      } on Object {
        onWarning?.call('API header ${header.name} skipped');
        continue;
      }
      if (value == null) continue;
      call.headers.remove(header.name);
      call.headers[header.name] = value;
    }
  }

  /// Checks a request before anything is sent, and prepares its body.
  ///
  /// Parameters:
  /// * [request] - The micro app's request.
  ///
  /// Returns the body to send, wrapped in a record so that a valid `null`
  /// body differs from a failed check, or `null` when the request is invalid:
  /// a path that doesn't start with `/`, a header name or value that isn't a
  /// valid HTTP token, or a body that isn't JSON-encodable (or a string map
  /// under a form-encoded content type).
  static ({Object? value})? validate(ApiRequest request) {
    if (!request.path.startsWith('/')) return null;
    for (final MapEntry(:key, :value) in request.headers.entries) {
      if (!_headerName.hasMatch(key) || !_headerValue.hasMatch(value)) {
        return null;
      }
    }
    final body = request.body;
    if (body == null) return (value: null);
    if (isFormEncoded(request.headers)) {
      return body is Map<String, String> ? (value: body) : null;
    }
    try {
      return (value: jsonEncode(body));
    } on Object {
      return null;
    }
  }

  /// Whether the headers declare a form-encoded body.
  ///
  /// Parameters:
  /// * [headers] - The request's headers.
  static bool isFormEncoded(Map<String, String> headers) => headers.entries.any(
    (entry) =>
        entry.key.toLowerCase() == 'content-type' &&
        entry.value.toLowerCase().startsWith(_formContentType),
  );

  /// Returns the address of a call: the base address's path, then the
  /// request's path, then its query parameters, encoded.
  ///
  /// Parameters:
  /// * [baseUrl] - The environment's base address.
  /// * [request] - The micro app's request.
  static Uri resolve(Uri baseUrl, ApiRequest request) {
    final basePath = baseUrl.path.endsWith('/')
        ? baseUrl.path.substring(0, baseUrl.path.length - 1)
        : baseUrl.path;
    return baseUrl.replace(
      path: '$basePath${request.path}',
      queryParameters: request.queryParams.isEmpty ? null : request.queryParams,
    );
  }

  /// Decodes and classifies a raw answer.
  ///
  /// Parameters:
  /// * [answer] - The transport's answer.
  ///
  /// Returns `Ok` for a status from 200 to 399, `Err` with the status type
  /// otherwise, and `invalidResponse` when a JSON body doesn't decode.
  static Result<ApiResponse, ApiException> classify(
    CoreApiTransportAnswer answer,
  ) {
    final Object? body;
    try {
      body = decode(answer.contentType, answer.bytes);
    } on FormatException {
      return Err(
        ApiException(
          type: ApiExceptionType.invalidResponse,
          statusCode: answer.statusCode,
        ),
      );
    }
    final exceptionType = CoreApiExceptionClassifier.ofStatus(
      answer.statusCode,
    );
    if (exceptionType != null) {
      return Err(
        ApiException(
          type: exceptionType,
          statusCode: answer.statusCode,
          body: body,
        ),
      );
    }
    return Ok(
      ApiResponse(
        statusCode: answer.statusCode,
        body: body,
        headers: answer.headers,
      ),
    );
  }

  /// Decodes a body by its content type: JSON to a map, list, or primitive,
  /// text to a `String`, an empty body to `null`, and anything else to its
  /// bytes.
  ///
  /// Parameters:
  /// * [contentType] - Optional content type of the response.
  /// * [bytes] - The body's bytes.
  ///
  /// Throws [FormatException] when a JSON body doesn't decode.
  static Object? decode(String? contentType, Uint8List bytes) {
    if (bytes.isEmpty) return null;
    final type = contentType?.toLowerCase() ?? '';
    final mediaType = type.split(';').first.trim();
    if (mediaType == 'application/json' || mediaType.endsWith('+json')) {
      return jsonDecode(utf8.decode(bytes));
    }
    if (mediaType.startsWith('text/')) {
      return utf8.decode(bytes, allowMalformed: true);
    }
    return bytes;
  }
}

/// The `network` records of one call: the request, logged once, and the
/// outcome.
final class _CoreNetworkRecords {
  _CoreNetworkRecords({
    required this.console,
    required this.request,
    required this.owner,
    required this.apiHeaderNames,
  }) : callId = console?.nextCallId();

  final CoreConsole? console;
  final ApiRequest request;
  final String? owner;
  final Set<String> apiHeaderNames;
  final int? callId;
  final Stopwatch _stopwatch = Stopwatch()..start();
  bool _sent = false;

  /// Logs the request record, once, with [headers] as they are sent.
  void sent(Map<String, String> headers, {Set<String> maskedNames = const {}}) {
    if (_sent) return;
    _sent = true;
    final details = StringBuffer(
      '${request.method.name.toUpperCase()} '
      '${request.path}',
    );
    if (request.queryParams.isNotEmpty) {
      details.write(' query: ${CoreConsole.describeBody(request.queryParams)}');
    }
    if (headers.isNotEmpty) {
      final described = CoreConsole.describeHeaders(
        headers,
        apiHeaderNames: {...apiHeaderNames, ...maskedNames},
      );
      details.write(' headers: $described');
    }
    if (request.body != null) {
      details.write(' body: ${CoreConsole.describeBody(request.body)}');
    }
    _emit(CoreConsoleDirection.sent, details.toString());
  }

  /// Logs the outcome record, after the request record when the call
  /// stopped before it was sent.
  void outcome(Result<ApiResponse, ApiException> result) {
    sent(request.headers);
    final ms = _stopwatch.elapsedMilliseconds;
    final (label, body) = switch (result) {
      Ok(value: final response) => ('${response.statusCode}', response.body),
      Err(:final exception) => (
        exception.statusCode != null &&
                exception.type != ApiExceptionType.invalidResponse
            ? '${exception.statusCode}'
            : exception.type.name,
        exception.body,
      ),
    };
    final details = StringBuffer('$label in $ms ms');
    if (body != null) details.write(' body: ${_describeBody(body)}');
    _emit(CoreConsoleDirection.received, details.toString());
  }

  static String _describeBody(Object body) => body is Uint8List
      ? '<${body.length} bytes>'
      : CoreConsole.describeBody(body);

  void _emit(CoreConsoleDirection direction, String details) => console?.emit(
    CoreConsoleLine(
      tag: CoreConsoleTag.network,
      owner: owner ?? CoreConsoleLine.hostOwner,
      callId: callId,
      direction: direction,
      details: details,
    ),
  );
}
