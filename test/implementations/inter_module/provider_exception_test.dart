// Feature: A provider that throws gives the caller 500 with no details, and
// its error goes to the crash reporter of the endpoint's owner, with reason
// `endpoint failed`, context `{url, type}`, and no parameter values or data
// (FR-033; US3 scenario 3; data-model.md CrashReport.reportingMicroApp,
// CrashReport.reason, and CrashReport.context).
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/inter_module_fixtures.dart';

void main() {
  group("Given accounts' endpoint whose provider throws", () {
    testWidgets('When transfers calls it, '
        'Then transfers gets 500 with no details', (tester) async {
      // Given
      final host = await InterModuleHost.start(tester);

      // When
      final response = await host.transfers.context.communication.request(
        endpoint: const InterModuleEndpoint(
          url: '/accounts/v1/broken',
          parameters: {'pin': '1234'},
        ),
      );

      // Then
      expect(response.statusCode, InterModuleStatusCode.internalError);
      expect(response.errorCode, isNull);
      expect(response.data, isNull);
    });

    testWidgets('When transfers calls it, '
        "Then the error goes to accounts' crash reporter, with no values", (
      tester,
    ) async {
      // Given
      final host = await InterModuleHost.start(tester);

      // When
      await host.transfers.context.communication.request(
        endpoint: const InterModuleEndpoint(
          url: '/accounts/v1/broken',
          parameters: {'pin': '1234'},
        ),
      );
      await host.settle(tester);

      // Then
      final report = host.errorReports.single;
      expect(report['error'], isA<StateError>());
      expect(report['reason'], 'endpoint failed');
      expect(report['context'], {
        'url': '/accounts/v1/broken',
        'type': 'data',
        CoreTelemetryKeys.microAppId: 'accounts',
      });
      expect('$report', isNot(contains('1234')));
    });
  });

  group('Given a host endpoint whose provider throws', () {
    testWidgets('When accounts calls it, '
        "Then the error goes to the host's crash reporter", (tester) async {
      // Given
      final host = await InterModuleHost.start(tester);

      // When
      final response = await host.accounts.context.communication.request(
        endpoint: const InterModuleEndpoint(url: '/host/v1/broken'),
      );
      await host.settle(tester);

      // Then
      expect(response.statusCode, InterModuleStatusCode.internalError);
      expect(host.errorReports.single['context'], {
        'url': '/host/v1/broken',
        'type': 'data',
      });
    });
  });
}
