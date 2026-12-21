import 'package:core_kit/core_kit.dart';

/// Host interceptor that sets one header on every call.
final class HeaderInterceptor implements ApiCallInterceptor {
  /// Creates the interceptor.
  ///
  /// Parameters:
  /// * [name] - Header to set.
  /// * [value] - Its value.
  HeaderInterceptor({required this.name, required this.value});

  /// Header it sets.
  final String name;

  /// Value it sets.
  final String value;

  @override
  Future<void> onRequest(ApiCall call, ApiCallRequestHandler handler) async {
    call.headers[name] = value;
    handler.next(call);
  }

  @override
  Future<void> onError(
    ApiCall call,
    ApiException exception,
    ApiCallErrorHandler handler,
  ) async => handler.next(exception);
}
