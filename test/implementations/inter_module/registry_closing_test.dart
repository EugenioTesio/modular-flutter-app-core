// Feature: Once startup returns, the registries are closed: a late
// registration through any facade throws, and the registries don't change
// (FR-037, SC-011; US3 scenario 2).
import 'package:core/core.dart';
import 'package:core/src/implementations/inter_module/core_inter_module_facade.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/inter_module_fixtures.dart';

void main() {
  group('Given a running Core', () {
    testWidgets('When a micro app registers a data endpoint late, '
        'Then it throws and the endpoint stays unregistered', (tester) async {
      // Given
      final host = await InterModuleHost.start(tester);
      final communication = host.transfers.context.communication;

      // When
      void register() => communication.register(
        endpoint: const InterModuleEndpoint(url: '/transfers/v1/late'),
        handler: (parameters) async =>
            const InterModuleCommunicationResponse.success({}),
      );

      // Then
      expect(
        register,
        throwsA(
          isA<CoreEndpointRegistrationClosedException>()
              .having((e) => e.url, 'url', '/transfers/v1/late')
              .having((e) => e.type, 'type', EndpointType.data),
        ),
      );
      expect(
        communication.isRegistered(
          url: '/transfers/v1/late',
          type: EndpointType.data,
        ),
        isFalse,
      );
    });

    testWidgets("When the host's facade registers a widget endpoint late, "
        'Then it throws and the endpoint stays unregistered', (tester) async {
      // Given
      await InterModuleHost.start(tester);
      final communication = CoreInterModuleFacade();

      // When
      void register() => communication.registerWidget(
        endpoint: const InterModuleEndpoint(url: '/host/v1/card'),
        factory: (parameters) =>
            const InterModuleCommunicationResponse.success(SizedBox()),
      );

      // Then
      expect(
        register,
        throwsA(
          isA<CoreEndpointRegistrationClosedException>().having(
            (e) => e.type,
            'type',
            EndpointType.widget,
          ),
        ),
      );
      expect(
        communication.isRegistered(
          url: '/host/v1/card',
          type: EndpointType.widget,
        ),
        isFalse,
      );
    });
  });
}
