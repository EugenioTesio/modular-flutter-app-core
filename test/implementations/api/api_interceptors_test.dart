// Feature: The host's API interceptors run in order before each call, can
// set headers such as Authorization, and stop the call when they fail.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/api_sender_harness.dart';
import '../../support/loopback_server.dart';

/// Interceptor that runs [body] and logs its name in [journal].
final class _Interceptor implements CoreApiInterceptor {
  _Interceptor(this.name, this.journal, this.body);

  final String name;
  final List<String> journal;
  final Future<Result<void, ApiException>> Function(CoreApiCall call) body;

  @override
  Future<Result<void, ApiException>> onRequest(CoreApiCall call) {
    journal.add(name);
    return body(call);
  }
}

const _ok = Ok<void, ApiException>(null);

void main() {
  group('Given two interceptors after an API header', () {
    test('When a call is made, Then they run in order, after the headers, '
        'and the second sees what the first set', () async {
      // Given
      final journal = <String>[];
      String? seenBySecond;
      String? headerSeen;
      final harness = await ApiSenderHarness.start(
        apiHeaders: [
          CoreApiHeader(
            name: 'X-Device-Id',
            value: (method, address) async => 'device-7',
          ),
        ],
        interceptors: [
          _Interceptor('first', journal, (call) async {
            headerSeen = call.headers['x-device-id'];
            call.headers['Authorization'] = 'Bearer token-1';
            return _ok;
          }),
          _Interceptor('second', journal, (call) async {
            seenBySecond = call.headers['authorization'];
            return _ok;
          }),
        ],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

      // When
      await harness.get('/accounts');

      // Then
      expect(journal, ['first', 'second']);
      expect(headerSeen, 'device-7');
      expect(seenBySecond, 'Bearer token-1');
      expect(harness.lastHeader('Authorization'), 'Bearer token-1');
    });
  });

  group('Given an interceptor that returns an Err', () {
    test('When a call is made, Then nothing is sent, no later interceptor '
        'runs, and the caller gets that exception', () async {
      // Given
      final journal = <String>[];
      const refused = ApiException(type: ApiExceptionType.unauthorized);
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor('refusing', journal, (call) async => const Err(refused)),
          _Interceptor('later', journal, (call) async => _ok),
        ],
      );

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(result, const Err<ApiResponse, ApiException>(refused));
      expect(journal, ['refusing']);
      expect(harness.server.requests, isEmpty);
    });
  });

  group('Given an interceptor that throws', () {
    test('When a call is made, Then it stops with unknown, and the warning '
        "names the interceptor, never the error's message", () async {
      // Given
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'throwing',
            [],
            (call) async => throw StateError('pin 1234'),
          ),
        ],
      );

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(
        (result as Err<ApiResponse, ApiException>).exception.type,
        ApiExceptionType.unknown,
      );
      expect(harness.server.requests, isEmpty);
      expect(harness.warnings.single, contains('_Interceptor'));
      expect(harness.warnings.single, isNot(contains('1234')));
    });
  });

  group('Given an interceptor that sets a header', () {
    test('When the call is recorded, Then the header shows as ***', () async {
      // Given
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor('signing', [], (call) async {
            call.headers['X-Signature'] = 'sig-value';
            return _ok;
          }),
        ],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

      // When
      await harness.get('/accounts');

      // Then
      expect(harness.records.first, contains('X-Signature: ***'));
      expect(harness.records.join('\n'), isNot(contains('sig-value')));
    });
  });
}
