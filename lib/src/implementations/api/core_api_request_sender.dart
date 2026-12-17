import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:foundations/foundations.dart';

import '../../console/core_console.dart';
import '../../console/core_console_line.dart';
import 'core_api_call_handlers.dart';
import 'core_api_exception_classifier.dart';
import 'core_api_transport.dart';
import 'core_api_header.dart';

/// Sender that every call of Core's API client goes through, in order:
/// validate, resolve, API headers, the interceptors' `onRequest`, send,
/// classify, the interceptors' `onError` with at most one retry, and the
/// console records.
///
/// Built-in: Core creates one per bootstrap and shares it between the
/// per-caller clients. It never throws: every outcome is an [ApiResponse] or
/// an [ApiException].
///
/// Each call logs a `network` request record for each time it is sent, and
/// one outcome record, all with the same call id. Credential headers, API
/// headers, headers an interceptor set, and credential body fields are
/// masked, and long bodies are cut.
final class CoreApiRequestSender {
  /// Creates a request sender.
  ///
  /// Parameters:
  /// * [transport] - The transport that carries the calls.
  /// * [baseUrl] - The environment's base address.
  /// * [callTimeout] - Time each sending of a call may take, and the time
  ///   the interceptors' `onError` may take after it.
  /// * [apiHeaders] - Optional headers the host adds to every call.
  /// * [interceptors] - Optional interceptors the host runs around each
  ///   call.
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

  /// Time each sending of a call may take, from the first API header to the
  /// decoded answer. The interceptors' `onError` gets the same time again
  /// after a failure, and a retry starts a new sending.
  final Duration callTimeout;

  /// Headers the host adds to every call.
  final List<CoreApiHeader> apiHeaders;

  /// Interceptors the host runs around each call, in list order.
  final List<ApiCallInterceptor> interceptors;

  /// Optional function that receives each warning.
  final void Function(String message)? onWarning;

  /// Optional console that receives the `network` records.
  final CoreConsole? console;

  static const _formContentType = 'application/x-www-form-urlencoded';

  static const _unknown = Err<ApiResponse, ApiException>(
    ApiException(type: ApiExceptionType.unknown),
  );

  static const _timeout = Err<ApiResponse, ApiException>(
    ApiException(type: ApiExceptionType.timeout),
  );

  static RegExp get _headerName => RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$");
  static RegExp get _headerValue => RegExp(r'^[\t\x20-\x7E\x80-\xFF]*$');

  /// Sends one request.
  ///
  /// Parameters:
  /// * [request] - The micro app's request.
  /// * [owner] - Optional id of the calling micro app; `null` for the host.
  ///
  /// Returns `Ok` with the decoded response for a status from 200 to 399, or
  /// with the response an interceptor resolved it with, or `Err` with
  /// exactly one [ApiExceptionType]. Never throws.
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
      var isRetry = false;
      while (true) {
        final attempt = _CoreApiAttempt(
          ApiCall(
            method: request.method,
            uri: uri,
            owner: owner,
            isRetry: isRetry,
            headers: request.headers,
          ),
        );
        final result = await _timedAttempt(attempt, body.value, records);
        if (result case Ok()) return result;
        if (!attempt.sent) return result;
        final exception = (result as Err<ApiResponse, ApiException>).exception;
        final decision = await _onErrorChain(attempt.call, exception).timeout(
          callTimeout,
          onTimeout: () => const CoreApiCallErrorReject(
            ApiException(type: ApiExceptionType.timeout),
          ),
        );
        switch (decision) {
          case CoreApiCallErrorRetry():
            isRetry = true;
          case CoreApiCallErrorResolve(:final response):
            return Ok(response);
          case CoreApiCallErrorNext(:final exception) ||
              CoreApiCallErrorReject(:final exception):
            return Err(exception);
        }
      }
    } on Object {
      return _unknown;
    }
  }

  Future<Result<ApiResponse, ApiException>> _timedAttempt(
    _CoreApiAttempt attempt,
    Object? body,
    _CoreNetworkRecords records,
  ) {
    final cancelToken = CancelToken();
    return _exchange(attempt, body, cancelToken, records).timeout(
      callTimeout,
      onTimeout: () {
        attempt.abandoned = true;
        cancelToken.cancel();
        return _timeout;
      },
    );
  }

  Future<Result<ApiResponse, ApiException>> _exchange(
    _CoreApiAttempt attempt,
    Object? body,
    CancelToken cancelToken,
    _CoreNetworkRecords records,
  ) async {
    var call = attempt.call;
    if (body is String && !call.headers.containsKey('content-type')) {
      call.headers['Content-Type'] = 'application/json';
    }
    await _applyApiHeaders(call);
    final beforeInterceptors = Map.of(call.headers);
    for (final interceptor in interceptors) {
      final slot = CoreApiCallDecisionSlot<CoreApiCallRequestDecision>(
        onIgnored: () => _warnIgnored(interceptor),
      );
      try {
        await interceptor.onRequest(call, CoreApiCallRequestHandler(slot));
      } on Object {
        onWarning?.call(
          'API interceptor ${interceptor.runtimeType} failed, call stopped',
        );
        return _unknown;
      }
      switch (slot.close()) {
        case null:
          onWarning?.call(
            'API interceptor ${interceptor.runtimeType} gave no decision, '
            'call stopped',
          );
          return _unknown;
        case CoreApiCallRequestNext(call: final next):
          call = next;
          attempt.call = next;
        case CoreApiCallRequestResolve(:final response):
          return Ok(response);
        case CoreApiCallRequestReject(:final exception):
          return Err(exception);
      }
    }
    if (attempt.abandoned) return _timeout;
    records.sent(
      call.headers,
      maskedNames: {
        for (final MapEntry(:key, :value) in call.headers.entries)
          if (beforeInterceptors[key] != value) key,
      },
      isRetry: call.isRetry,
    );
    attempt.sent = true;
    final CoreApiTransportAnswer answer;
    try {
      answer = await transport.send(
        method: call.method,
        uri: call.uri,
        headers: Map.of(call.headers),
        body: body,
        cancelToken: cancelToken,
      );
    } on Object catch (error) {
      return Err(ApiException(type: CoreApiExceptionClassifier.ofError(error)));
    }
    return classify(answer);
  }

  /// Runs every interceptor's `onError`, in list order, and returns the
  /// decision that ends the chain: a retry, a response, or an exception.
  Future<CoreApiCallErrorDecision> _onErrorChain(
    ApiCall call,
    ApiException exception,
  ) async {
    var current = exception;
    for (final interceptor in interceptors) {
      final slot = CoreApiCallDecisionSlot<CoreApiCallErrorDecision>(
        onIgnored: () => _warnIgnored(interceptor),
      );
      try {
        await interceptor.onError(call, current, CoreApiCallErrorHandler(slot));
      } on Object {
        onWarning?.call(
          'API interceptor ${interceptor.runtimeType} failed, call stopped',
        );
        return const CoreApiCallErrorReject(
          ApiException(type: ApiExceptionType.unknown),
        );
      }
      final decision = slot.close();
      switch (decision) {
        case null:
          onWarning?.call(
            'API interceptor ${interceptor.runtimeType} gave no decision, '
            'call stopped',
          );
          return const CoreApiCallErrorReject(
            ApiException(type: ApiExceptionType.unknown),
          );
        case CoreApiCallErrorNext(:final exception):
          current = exception;
        case CoreApiCallErrorRetry() when call.isRetry:
          onWarning?.call(
            'API interceptor ${interceptor.runtimeType} asked for a second '
            'retry, exception passed on',
          );
        case CoreApiCallErrorRetry() ||
            CoreApiCallErrorResolve() ||
            CoreApiCallErrorReject():
          return decision;
      }
    }
    return CoreApiCallErrorNext(current);
  }

  void _warnIgnored(ApiCallInterceptor interceptor) => onWarning?.call(
    'API interceptor ${interceptor.runtimeType} gave a decision that was '
    'ignored',
  );

  Future<void> _applyApiHeaders(ApiCall call) async {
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

/// One sending of a call: the call as the interceptors left it, and whether
/// it went out.
final class _CoreApiAttempt {
  _CoreApiAttempt(this.call);

  /// The call, replaced by each interceptor's `next`.
  ApiCall call;

  /// Whether the call went to the transport, so a failure goes through the
  /// interceptors' `onError`.
  bool sent = false;

  /// Whether the call timed out before it was sent; it is then never sent.
  bool abandoned = false;
}

/// The `network` records of one call: a request record for each time it is
/// sent, and the outcome.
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
  bool _retrySent = false;

  /// Logs the request record, once per sending, with [headers] as they are
  /// sent. A retry's record carries the `retry` mark.
  void sent(
    Map<String, String> headers, {
    Set<String> maskedNames = const {},
    bool isRetry = false,
  }) {
    if (isRetry ? _retrySent : _sent) return;
    if (isRetry) {
      _retrySent = true;
    } else {
      _sent = true;
    }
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
    _emit(
      CoreConsoleDirection.sent,
      details.toString(),
      marks: [if (isRetry) CoreConsoleMark.retry],
    );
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

  void _emit(
    CoreConsoleDirection direction,
    String details, {
    List<CoreConsoleMark> marks = const [],
  }) => console?.emit(
    CoreConsoleLine(
      tag: CoreConsoleTag.network,
      owner: owner ?? CoreConsoleLine.hostOwner,
      callId: callId,
      direction: direction,
      details: details,
      marks: marks,
    ),
  );
}
