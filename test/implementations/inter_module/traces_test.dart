// Feature: A call to an endpoint with a trace name is timed, and the trace
// (its name, and the status and duration on the same record) appears in
// the call's record, holding no values (FR-036; US3 scenario 4;
// data-model.md Trace.traceName, Trace.duration, and Trace.status).
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/inter_module_fixtures.dart';

void main() {
  group('Given a running host and a caller that names a trace', () {
    final cases = <int, InterModuleEndpoint>{
      200: const InterModuleEndpoint(
        url: '/accounts/v1/balances',
        parameters: {'accountId': 'a1'},
        traceName: 'transfers.balance',
      ),
      400: const InterModuleEndpoint(
        url: '/accounts/v1/balances',
        traceName: 'transfers.balance',
      ),
      404: const InterModuleEndpoint(
        url: '/cards/v1/list',
        traceName: 'transfers.balance',
      ),
      500: const InterModuleEndpoint(
        url: '/accounts/v1/broken',
        parameters: {'pin': '1234'},
        traceName: 'transfers.balance',
      ),
    };
    for (final MapEntry(key: status, value: endpoint) in cases.entries) {
      testWidgets('When the call answers $status, '
          'Then its record ends with the trace name, after the status and '
          'the duration', (tester) async {
        // Given
        final host = await InterModuleHost.start(tester);

        // When
        await host.transfers.context.communication.request(endpoint: endpoint);

        // Then
        final answer = host.interModule.last;
        expect(
          answer,
          matches(
            RegExp(
              '^\\[inter-module #\\d+\\] transfers received $status\\b.* '
              'in \\d+ ms.* trace: transfers\\.balance\$',
            ),
          ),
        );
        expect(answer, isNot(contains('1234')));
      });
    }

    testWidgets('When a call names no trace, Then its record has none', (
      tester,
    ) async {
      // Given
      final host = await InterModuleHost.start(tester);

      // When
      await host.transfers.requestBalance('a1');

      // Then
      expect(host.interModule.last, isNot(contains('trace:')));
    });
  });
}
