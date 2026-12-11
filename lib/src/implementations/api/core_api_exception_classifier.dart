import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:foundations/foundations.dart';

/// Classification of every outcome of a backend call into exactly one
/// [ApiExceptionType].
abstract final class CoreApiExceptionClassifier {
  /// Returns the exception type of a status, or `null` when the status is a
  /// success (200–399).
  ///
  /// Parameters:
  /// * [statusCode] - The response's status.
  static ApiExceptionType? ofStatus(int statusCode) => switch (statusCode) {
    >= 200 && < 400 => null,
    401 => ApiExceptionType.unauthorized,
    >= 400 && < 500 => ApiExceptionType.clientError,
    >= 500 && < 600 => ApiExceptionType.serverError,
    _ => ApiExceptionType.unknown,
  };

  /// Returns the exception type of an error thrown while sending.
  ///
  /// Parameters:
  /// * [error] - What the transport or the timer threw.
  static ApiExceptionType ofError(Object error) => switch (error) {
    TimeoutException() => ApiExceptionType.timeout,
    DioException(:final type, error: final cause) => switch (type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.transformTimeout ||
      DioExceptionType.cancel => ApiExceptionType.timeout,
      DioExceptionType.badCertificate => ApiExceptionType.badCertificate,
      DioExceptionType.connectionError =>
        _isTls(cause)
            ? ApiExceptionType.badCertificate
            : ApiExceptionType.noConnectivity,
      DioExceptionType.badResponse => ApiExceptionType.unknown,
      DioExceptionType.unknown =>
        cause == null ? ApiExceptionType.unknown : ofError(cause),
    },
    HandshakeException() || TlsException() => ApiExceptionType.badCertificate,
    SocketException() => ApiExceptionType.noConnectivity,
    _ => ApiExceptionType.unknown,
  };

  static bool _isTls(Object? cause) =>
      cause is HandshakeException || cause is TlsException;
}
