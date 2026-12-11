// Feature: Each inter-module call logs an `inter-module` request record and
// an answer record that share a call id: the address, the endpoint type,
// the caller, the parameters, the status and error code, the data or
// `widget returned`, and the duration (FR-026; US2 scenario 7).
import 'package:core/core.dart';
import 'package:core/src/console/core_console.dart';
import 'package:core/src/implementations/inter_module/core_inter_module_facade.dart';
import 'package:core/src/implementations/inter_module/core_inter_module_registry.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';

void main() {
  late List<String> records;
  late CoreInterModuleFacade transfers;

  setUp(() {
    records = [];
    CoreTestHost.initInjector()
      ..registerCoreService(CoreInterModuleRegistry())
      ..registerCoreService(
        CoreConsole(
          environment: AppInfoEnvironment.development,
          sink: records.add,
        ),
      );
    CoreInterModuleFacade(callerId: 'accounts')
      ..register(
        endpoint: const InterModuleEndpoint(
          url: '/accounts/v1/balances',
          requiredParameters: {'accountId'},
        ),
        handler: (parameters) async =>
            const InterModuleCommunicationResponse.success({'balance': 120.5}),
      )
      ..registerWidget(
        endpoint: const InterModuleEndpoint(url: '/accounts/v1/summary-card'),
        factory: (parameters) =>
            const InterModuleCommunicationResponse.success(SizedBox()),
      );
    transfers = CoreInterModuleFacade(callerId: 'transfers');
  });

  group('Given a data endpoint and a widget endpoint of accounts', () {
    test('When transfers requests data, '
        'Then the request and answer records share a call id', () async {
      // When
      await transfers.request(
        endpoint: const InterModuleEndpoint(
          url: '/accounts/v1/balances',
          parameters: {'accountId': 42},
        ),
      );

      // Then
      expect(
        records.first,
        '[inter-module #1] transfers sent data /accounts/v1/balances '
        'params: {accountId: 42}',
      );
      expect(
        records.last,
        matches(
          RegExp(
            r'^\[inter-module #1\] transfers received 200 in \d+ ms '
            r'data: \{balance: 120\.5\}$',
          ),
        ),
      );
    });

    test('When a required parameter is missing, '
        'Then the answer record shows the status and the error code', () async {
      // When
      await transfers.request(
        endpoint: const InterModuleEndpoint(url: '/accounts/v1/balances'),
      );

      // Then
      expect(
        records.last,
        matches(
          RegExp(
            r'^\[inter-module #1\] transfers received 400 '
            r'missing_required_parameters in \d+ ms$',
          ),
        ),
      );
    });

    test('When transfers asks for the widget, '
        'Then the answer record says the widget was returned', () {
      // When
      transfers.getWidget(
        endpoint: const InterModuleEndpoint(url: '/accounts/v1/summary-card'),
      );

      // Then
      expect(
        records.first,
        '[inter-module #1] transfers sent widget /accounts/v1/summary-card',
      );
      expect(
        records.last,
        matches(
          RegExp(
            r'^\[inter-module #1\] transfers received 200 in \d+ ms '
            r'widget returned$',
          ),
        ),
      );
    });

    test('When the host calls an address nobody registered, '
        'Then the records name the host and show 404', () async {
      // Given
      final host = CoreInterModuleFacade();

      // When
      await host.request(
        endpoint: const InterModuleEndpoint(
          url: '/cards/v1/list',
          parameters: {'pin': '1234'},
        ),
      );

      // Then
      expect(
        records.first,
        '[inter-module #1] host sent data /cards/v1/list params: {pin: ***}',
      );
      expect(records.last, contains('host received 404'));
    });
  });
}
