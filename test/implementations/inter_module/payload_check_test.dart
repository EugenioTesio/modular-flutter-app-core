// Feature: In debug builds, data outside the payload rule is reported to the
// owner's crash reporter, and the caller still gets it, unchanged (FR-039;
// US3 scenario 7).
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/inter_module_fixtures.dart';

void main() {
  group('Given an accounts endpoint that answers a DateTime', () {
    testWidgets('When transfers calls it in a debug build, '
        "Then accounts' crash reporter gets the payload exception and "
        'transfers gets the data unchanged', (tester) async {
      // Given
      final host = await InterModuleHost.start(tester);

      // When
      final response = await host.transfers.context.communication.request(
        endpoint: const InterModuleEndpoint(url: '/accounts/v1/odd'),
      );
      await host.settle(tester);

      // Then
      expect(response.statusCode, InterModuleStatusCode.ok);
      expect(response.data, same(InterModuleAccounts.oddData));
      final report = host.errorReports.single;
      expect(
        report['error'],
        isA<CoreInvalidEndpointPayloadException>().having(
          (e) => e.url,
          'url',
          '/accounts/v1/odd',
        ),
      );
      expect(
        (report['context']! as Map)[CoreTelemetryKeys.microAppId],
        'accounts',
      );
    });

    testWidgets('When a provider answers within the rule, '
        'Then nothing is reported', (tester) async {
      // Given
      final host = await InterModuleHost.start(tester);

      // When
      await host.transfers.requestBalance('a1');
      await host.settle(tester);

      // Then
      expect(host.errorReports, isEmpty);
    });
  });
}
