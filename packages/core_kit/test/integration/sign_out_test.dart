// Feature: Sign out from another micro app with .withAuth()
import 'package:flutter_test/flutter_test.dart';

import '../support/core_kit_test_host.dart';
import '../support/sample_micro_app.dart';
import '../support/sample_screen.dart';

void main() {
  group('Given ada signed in on the sample screen', () {
    testWidgets('When the sample micro app signs out and grace signs in, '
        'Then the sign-in screen shows, and then Grace', (tester) async {
      // Given
      final host = await CoreKitTestHost.start(
        tester,
        microApps: [SampleMicroApp()],
      );
      await CoreKitTestHost.signIn(tester);
      expect(host.secureStore.values, isNotEmpty);
      // When
      await tester.tap(find.text(SampleScreen.signOutLabel));
      await tester.pumpAndSettle();
      // Then
      expect(CoreKitTestHost.signInAction, findsOneWidget);
      expect(host.secureStore.values, isEmpty);
      // When
      await CoreKitTestHost.signIn(
        tester,
        username: 'grace',
        password: 'demo-pass-2',
      );
      // Then
      expect(find.text('Grace Demo'), findsOneWidget);
      expect(find.text('Ada Demo'), findsNothing);
    });
  });
}
