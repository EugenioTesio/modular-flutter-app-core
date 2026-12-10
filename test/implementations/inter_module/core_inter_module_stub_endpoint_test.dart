// Feature: Stub endpoints that stand in for other micro apps' endpoints in
// an example (FR-030, FR-081; contracts/inter-module.md "Stub endpoints";
// data-model.md CoreInterModuleStubEndpoint.url, CoreInterModuleStubEndpoint.type,
// CoreInterModuleStubEndpoint.requiredParameters, CoreInterModuleStubEndpoint.answer).
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Matches every stub type without a default branch.
abstract final class StubTypes {
  /// Returns the registry that [stub] belongs in.
  static EndpointType of(CoreInterModuleStubEndpoint stub) => switch (stub) {
    CoreInterModuleStubDataEndpoint() => EndpointType.data,
    CoreInterModuleStubWidgetEndpoint() => EndpointType.widget,
  };
}

void main() {
  group('Given a fixed data stub', () {
    const stub = CoreInterModuleStubDataEndpoint.fixed(
      url: '/accounts/v1/balances',
      requiredParameters: {'accountId'},
      response: InterModuleCommunicationResponse.success({'balance': 120.5}),
    );

    test('When its endpoint is read, '
        'Then it declares the address and the required parameters', () {
      // When
      final endpoint = stub.endpoint;

      // Then
      expect(endpoint.url, '/accounts/v1/balances');
      expect(endpoint.requiredParameters, {'accountId'});
      expect(stub.type, EndpointType.data);
      expect(StubTypes.of(stub), EndpointType.data);
    });

    test('When it is asked twice through its provider interface, '
        'Then it gives the same answer each time', () async {
      // Given
      const DataEndpointProvider provider = stub;

      // When
      final first = await provider.handle({'accountId': 'a1'});
      final second = await provider.handle({'accountId': 'a2'});

      // Then
      expect(first.data, {'balance': 120.5});
      expect(second.data, {'balance': 120.5});
      expect(first.statusCode, InterModuleStatusCode.ok);
    });
  });

  group('Given a computed data stub', () {
    final stub = CoreInterModuleStubDataEndpoint.computed(
      url: '/accounts/v1/balances',
      requiredParameters: {'accountId'},
      answer: (parameters) async => parameters['accountId'] == 'missing'
          ? const InterModuleCommunicationResponse.error(
              statusCode: InterModuleStatusCode.notFound,
              errorCode: 'account_not_found',
            )
          : InterModuleCommunicationResponse.success({
              'accountId': parameters['accountId'],
              'balance': 10,
            }),
    );

    test('When it is asked, '
        'Then the answer is computed from the parameters', () async {
      // When
      final found = await stub.handle({'accountId': 'a1'});
      final missing = await stub.handle({'accountId': 'missing'});

      // Then
      expect(found.data, {'accountId': 'a1', 'balance': 10});
      expect(missing.statusCode, InterModuleStatusCode.notFound);
      expect(missing.errorCode, 'account_not_found');
      expect(stub.endpoint.requiredParameters, {'accountId'});
    });
  });

  group('Given widget stubs', () {
    const banner = Text('Banner');
    const fixed = CoreInterModuleStubWidgetEndpoint.fixed(
      url: '/cards/v1/home-banner',
      response: InterModuleCommunicationResponse.success(banner),
    );
    final computed = CoreInterModuleStubWidgetEndpoint.computed(
      url: '/cards/v1/card-tile',
      requiredParameters: {'cardId'},
      answer: (parameters) => InterModuleCommunicationResponse.success(
        Text('${parameters['cardId']}'),
      ),
    );

    test('When a fixed widget stub is built, '
        'Then it returns its widget and has no required parameters', () {
      // Given
      const WidgetEndpointProvider provider = fixed;

      // When
      final response = provider.build(const {});

      // Then
      expect(response.data, same(banner));
      expect(provider.endpoint.requiredParameters, isEmpty);
      expect(fixed.type, EndpointType.widget);
      expect(StubTypes.of(fixed), EndpointType.widget);
    });

    test('When a computed widget stub is built, '
        'Then the widget is computed from the parameters', () {
      // When
      final response = computed.build({'cardId': 'c9'});

      // Then
      expect((response.data! as Text).data, 'c9');
      expect(computed.endpoint.url, '/cards/v1/card-tile');
      expect(computed.endpoint.requiredParameters, {'cardId'});
    });
  });
}
