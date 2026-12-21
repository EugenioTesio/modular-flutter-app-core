// Feature: Demo data source refused in production with .withAuth()
import 'package:core_kit/core_kit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_kit_test_host.dart';
import '../support/sample_micro_app.dart';

void main() {
  group('Given a host that calls .withAuth() and registers no data source', () {
    testWidgets('When it starts in production, '
        'Then startup stops before the first screen', (tester) async {
      // When
      final host = await CoreKitTestHost.start(
        tester,
        microApps: [SampleMicroApp()],
        environment: AppInfoEnvironment.production,
        keepsDefaultDataSource: true,
      );
      // Then
      expect(
        host.startupExceptions.single,
        isA<AuthDemoDataSourceInProductionException>(),
      );
      expect(find.text('Startup failed'), findsOneWidget);
      expect(CoreKitTestHost.signInAction, findsNothing);
      expect(find.text('Sample'), findsNothing);
    });
  });
}
