// Feature: Stub endpoints stand in for micro apps an example doesn't
// include. They answer under the same dispatch rules, print once marked
// `(stub)`, can't take an included micro app's address, and are refused in
// production (FR-030, FR-081, SC-019; US3 scenarios 5 and 6; data-model.md
// CoreInterModuleStubEndpoint.url and
// CoreInterModuleStubEndpoint.requiredParameters).
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/inter_module_fixtures.dart';
import '../../support/platform_fakes.dart';
import '../../support/sample_micro_apps/transfers_sample.dart';

final _fixedBalance = CoreInterModuleStubDataEndpoint.fixed(
  url: '/accounts/v1/balances',
  requiredParameters: {'accountId'},
  response: InterModuleCommunicationResponse.success({'balance': 120.5}),
);

void main() {
  group('Given an example with transfers only and stubs for accounts', () {
    late List<Map<String, Object?>> computedWith;

    Future<InterModuleHost> start(WidgetTester tester) {
      computedWith = [];
      return InterModuleHost.start(
        tester,
        withAccounts: false,
        stubs: [
          _fixedBalance,
          CoreInterModuleStubDataEndpoint.computed(
            url: '/accounts/v1/owner',
            answer: (parameters) {
              computedWith.add(parameters);
              return InterModuleCommunicationResponse.success({
                'owner': 'Ana',
                'accountId': parameters['accountId'],
              });
            },
          ),
          const CoreInterModuleStubWidgetEndpoint.fixed(
            url: '/accounts/v1/summary-card',
            response: InterModuleCommunicationResponse.success(SizedBox()),
          ),
        ],
      );
    }

    testWidgets('When transfers calls the fixed and computed stubs, '
        'Then each answers', (tester) async {
      // Given
      final host = await start(tester);
      final communication = host.transfers.context.communication;

      // When
      final fixed = await host.transfers.requestBalance('a1');
      final computed = await communication.request(
        endpoint: const InterModuleEndpoint(
          url: '/accounts/v1/owner',
          parameters: {'accountId': 'a1'},
        ),
      );
      final card = host.transfers.summaryCard();

      // Then
      expect(fixed.data, {'balance': 120.5});
      expect(computed.data, {'owner': 'Ana', 'accountId': 'a1'});
      expect(computedWith, [
        {'accountId': 'a1'},
      ]);
      expect(card.data, isA<SizedBox>());
    });

    testWidgets('When a required parameter is missing, '
        'Then the caller gets 400 and the stub is not asked', (tester) async {
      // Given
      final host = await start(tester);

      // When
      final response = await host.transfers.requestBalance(null);

      // Then
      expect(response.statusCode, InterModuleStatusCode.badRequest);
      expect(
        response.errorCode,
        InterModuleErrorCode.missingRequiredParameters,
      );
    });

    testWidgets('When transfers calls a stub, '
        'Then the call prints once, marked (stub), with the parameters and '
        'the answer', (tester) async {
      // Given
      final host = await start(tester);

      // When
      await host.transfers.requestBalance('a1');

      // Then
      final calls = [
        for (final record in host.interModule)
          if (record.contains('/accounts/v1/balances') ||
              record.contains('received'))
            record,
      ];
      expect(calls, hasLength(2));
      expect(
        calls.first,
        '[inter-module #1] transfers sent data /accounts/v1/balances '
        'params: {accountId: a1} (stub)',
      );
      expect(
        calls.last,
        matches(
          RegExp(
            r'^\[inter-module #1\] transfers received 200 in \d+ ms '
            r'data: \{balance: 120\.5\} \(stub\)$',
          ),
        ),
      );
    });

    testWidgets('When Core starts, Then the startup summary lists the stubs', (
      tester,
    ) async {
      // When
      final host = await start(tester);

      // Then
      expect(
        host.records.firstWhere(
          (record) => record.startsWith('[startup] host environment:'),
        ),
        contains(
          'stubs: data /accounts/v1/balances, data /accounts/v1/owner, '
          'widget /accounts/v1/summary-card',
        ),
      );
    });
  });

  group("Given a stub at an included micro app's address", () {
    testWidgets('When Core starts, '
        'Then startup stops with a DuplicateEndpointException', (tester) async {
      // Given
      final exceptions = <Object>[];

      // When
      await InterModuleHost.start(
        tester,
        stubs: [_fixedBalance],
        onStartupException: (error, _) => exceptions.add(error),
      );

      // Then
      expect(
        exceptions.single,
        isA<DuplicateEndpointException>().having(
          (e) => e.url,
          'url',
          '/accounts/v1/balances',
        ),
      );
    });
  });

  group('Given a stub in the production environment', () {
    testWidgets('When Core starts, '
        'Then startup stops with a stubInProduction problem', (tester) async {
      // Given
      PlatformFakes.install();
      final exceptions = <Object>[];

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(
          microApps: [TransfersSample()],
          environment: AppInfoEnvironment.production,
        ).copyWith(stubs: [_fixedBalance]),
        onStartupException: (error, _) => exceptions.add(error),
      );

      // Then
      expect(
        exceptions.single,
        isA<CoreStartupException>().having(
          (e) => [for (final problem in e.problems) problem.type],
          'problem types',
          [CoreStartupProblemType.stubInProduction],
        ),
      );
    });
  });
}
