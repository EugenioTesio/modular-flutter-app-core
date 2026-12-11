// Feature: Core attaches no token of its own, and a 401 is returned as
// unauthorized with no refresh and no resend.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/api_sender_harness.dart';
import '../../support/loopback_server.dart';

void main() {
  group('Given a sender with no API interceptor', () {
    test(
      'When a call is made, Then it carries no Authorization header',
      () async {
        // Given
        final harness = await ApiSenderHarness.start();
        harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

        // When
        await harness.get('/accounts');

        // Then
        expect(harness.lastHeader('Authorization'), isNull);
      },
    );

    test('When the server answers 401, Then the call returns unauthorized, '
        'and the server sees exactly one request', () async {
      // Given
      final harness = await ApiSenderHarness.start();
      harness.server.answer('/accounts', const LoopbackAnswer(status: 401));

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(result, isA<Err<ApiResponse, ApiException>>());
      final exception = (result as Err<ApiResponse, ApiException>).exception;
      expect(exception.type, ApiExceptionType.unauthorized);
      expect(exception.statusCode, 401);
      expect(harness.server.requestsTo('/accounts'), hasLength(1));
    });
  });
}
