import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:foundations/foundations.dart';

/// Raw answer of one exchange, before Core decodes and classifies it.
typedef CoreApiTransportAnswer = ({
  int statusCode,
  Map<String, String> headers,
  String? contentType,
  Uint8List bytes,
});

/// Transport that carries Core's backend calls, over one bare [Dio].
///
/// Built-in: Core creates one per bootstrap and closes it at teardown. It
/// adds no interceptors, so `LogInterceptor` never prints a call: Core's own
/// request sender logs each one, masked.
final class CoreApiTransport {
  /// Creates a transport with its own [Dio].
  CoreApiTransport()
    : _dio = Dio(
        BaseOptions(
          responseType: ResponseType.bytes,
          validateStatus: (_) => true,
          followRedirects: false,
        ),
      );

  final Dio _dio;

  /// Sends one request, and returns the status, headers, and body bytes.
  ///
  /// Parameters:
  /// * [method] - The HTTP method.
  /// * [uri] - The resolved address.
  /// * [headers] - The headers to send.
  /// * [body] - Optional body: a `String`, or a form map.
  /// * [cancelToken] - Token that aborts the exchange.
  ///
  /// Returns the answer for any status. Throws what dio throws for a
  /// transport exception.
  Future<CoreApiTransportAnswer> send({
    required ApiMethod method,
    required Uri uri,
    required Map<String, String> headers,
    Object? body,
    required CancelToken cancelToken,
  }) async {
    final response = await _dio.requestUri<List<int>>(
      uri,
      data: body,
      cancelToken: cancelToken,
      options: Options(method: method.name.toUpperCase(), headers: headers),
    );
    final bytes = response.data;
    return (
      statusCode: response.statusCode ?? 0,
      headers: {
        for (final MapEntry(:key, :value) in response.headers.map.entries)
          key: value.join(', '),
      },
      contentType: response.headers.value(Headers.contentTypeHeader),
      bytes: bytes == null
          ? Uint8List(0)
          : (bytes is Uint8List ? bytes : Uint8List.fromList(bytes)),
    );
  }

  /// Closes the transport and aborts the exchanges in flight.
  void close() => _dio.close(force: true);
}
