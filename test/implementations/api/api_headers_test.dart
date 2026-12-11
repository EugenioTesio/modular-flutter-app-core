// Feature: The host's API headers go on every call, are skipped when they
// fail, and never show their values.
import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/api_sender_harness.dart';
import '../../support/loopback_server.dart';

CoreApiHeader _header(String name, Future<String?> Function() value) =>
    CoreApiHeader(
      name: name,
      value: (method, address) => value(),
      timeLimit: const Duration(milliseconds: 200),
    );

void main() {
  group('Given API headers from the host', () {
    test(
      "When a call is made, Then each provider's value goes on it",
      () async {
        // Given
        final harness = await ApiSenderHarness.start(
          apiHeaders: [
            _header('X-Device-Id', () async => 'device-7'),
            _header('X-App-Build', () async => '42'),
          ],
        );
        harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

        // When
        await harness.get('/accounts');
        await harness.get('/accounts');

        // Then
        for (final request in harness.server.requestsTo('/accounts')) {
          expect(request.headers['x-device-id'], 'device-7');
          expect(request.headers['x-app-build'], '42');
        }
      },
    );

    test('When a provider answers null, Then the header is left out', () async {
      // Given
      final harness = await ApiSenderHarness.start(
        apiHeaders: [_header('X-Device-Id', () async => null)],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

      // When
      await harness.get('/accounts');

      // Then
      expect(harness.lastHeader('X-Device-Id'), isNull);
      expect(harness.warnings, isEmpty);
    });

    test(
      'When a provider throws or passes its time limit, '
      'Then the header is skipped with a warning that names it only',
      () async {
        // Given
        final harness = await ApiSenderHarness.start(
          apiHeaders: [
            _header('X-Failing', () async => throw StateError('secret-reason')),
            _header('X-Slow', () => Completer<String?>().future),
            _header('X-Device-Id', () async => 'device-7'),
          ],
        );
        harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

        // When
        final result = await harness.get('/accounts');

        // Then
        expect(result, isA<Ok<ApiResponse, ApiException>>());
        expect(harness.lastHeader('X-Failing'), isNull);
        expect(harness.lastHeader('X-Slow'), isNull);
        expect(harness.lastHeader('X-Device-Id'), 'device-7');
        expect(harness.warnings, [
          'API header X-Failing skipped',
          'API header X-Slow skipped',
        ]);
        expect(harness.warnings.join(), isNot(contains('secret-reason')));
      },
    );

    test('When the request has a header of the same name, '
        'Then the API header replaces it', () async {
      // Given
      final harness = await ApiSenderHarness.start(
        apiHeaders: [_header('X-Device-Id', () async => 'device-7')],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

      // When
      await harness.sender.send(
        const ApiRequest(
          method: ApiMethod.get,
          path: '/accounts',
          headers: {'x-device-id': 'from-the-micro-app'},
        ),
        owner: 'accounts',
      );

      // Then
      expect(harness.lastHeader('X-Device-Id'), 'device-7');
    });

    test('When a call is recorded, '
        "Then the header's name shows with *** and never its value", () async {
      // Given
      final harness = await ApiSenderHarness.start(
        apiHeaders: [_header('X-Device-Id', () async => 'device-7')],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

      // When
      await harness.get('/accounts');

      // Then
      expect(harness.records.first, contains('X-Device-Id: ***'));
      expect(harness.records.join('\n'), isNot(contains('device-7')));
    });
  });
}
