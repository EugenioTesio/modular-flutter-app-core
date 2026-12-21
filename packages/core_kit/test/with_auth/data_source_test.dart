// Feature: Data source behind .withAuth()
import 'package:core_kit/core_kit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_kit_test_host.dart';
import '../support/sample_micro_app.dart';

void main() {
  AuthRemoteDataSource registered() => Injector.I.get<AuthRemoteDataSource>(
    instanceName: AuthMicroApp.microAppId,
  )!;

  group('Given a host that calls .withAuth()', () {
    testWidgets('When nothing registers a data source, '
        'Then the auth micro app uses its own demo', (tester) async {
      // When
      await CoreKitTestHost.start(
        tester,
        microApps: [SampleMicroApp()],
        keepsDefaultDataSource: true,
      );
      // Then
      expect(
        registered(),
        isA<AuthDemoRemoteDataSource>().having(
          (it) => it.accessTokenLifetime,
          'accessTokenLifetime',
          const Duration(seconds: 60),
        ),
      );
    });

    testWidgets('When a test registers one first, '
        'Then the auth micro app uses that one', (tester) async {
      // Given
      final dataSource = AuthDemoRemoteDataSource(delay: Duration.zero);
      // When
      await CoreKitTestHost.start(
        tester,
        microApps: [SampleMicroApp()],
        dataSource: dataSource,
      );
      // Then
      expect(registered(), same(dataSource));
    });
  });
}
