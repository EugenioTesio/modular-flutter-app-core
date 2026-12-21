// Feature: Core's guard with .withAuth()
import 'package:flutter_test/flutter_test.dart';

import '../support/core_kit_test_host.dart';
import '../support/sample_micro_app.dart';

void main() {
  group('Given a host whose first screen needs sign-in', () {
    testWidgets('When it starts signed out and ada signs in, '
        'Then the sign-in screen shows first, and the sample screen after', (
      tester,
    ) async {
      // Given
      await CoreKitTestHost.start(tester, microApps: [SampleMicroApp()]);
      expect(CoreKitTestHost.signInAction, findsOneWidget);
      expect(find.text('Sample'), findsNothing);
      // When
      await CoreKitTestHost.signIn(tester);
      // Then
      expect(find.text('Sample'), findsOneWidget);
      expect(find.text('Ada Demo'), findsOneWidget);
      expect(CoreKitTestHost.signInAction, findsNothing);
    });

    testWidgets('When a signed-in user opens the sign-in path, '
        'Then the guard leaves it', (tester) async {
      // Given
      final sample = SampleMicroApp();
      await CoreKitTestHost.start(tester, microApps: [sample]);
      await CoreKitTestHost.signIn(tester);
      // When
      sample.context.navigator.go('/auth/sign-in');
      await tester.pumpAndSettle();
      // Then
      expect(CoreKitTestHost.signInAction, findsNothing);
      expect(find.text('Sample'), findsOneWidget);
    });
  });
}
