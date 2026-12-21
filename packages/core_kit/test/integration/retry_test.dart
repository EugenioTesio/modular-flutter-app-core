// Feature: Core's startup retry with .withAuth()
import 'package:flutter_test/flutter_test.dart';

import '../support/core_kit_test_host.dart';
import '../support/flaky_micro_app.dart';
import '../support/sample_micro_app.dart';

void main() {
  group('Given a startup that fails after the auth micro app restored', () {
    testWidgets('When the user is signed out and taps "Try again", '
        'Then the sign-in screen shows, and signing in works', (tester) async {
      // Given
      final flaky = FlakyMicroApp();
      final host = await CoreKitTestHost.start(
        tester,
        microApps: [SampleMicroApp(), flaky],
      );
      expect(find.text('Startup failed'), findsOneWidget);
      // When
      await host.retry(tester);
      // Then
      expect(flaky.initializeCount, 2);
      expect(CoreKitTestHost.signInAction, findsOneWidget);
      // When
      await CoreKitTestHost.signIn(tester);
      // Then
      expect(find.text('Ada Demo'), findsOneWidget);
    });

    testWidgets('When a session is stored and the user taps "Try again", '
        'Then the sample screen shows', (tester) async {
      // Given
      final earlier = await CoreKitTestHost.start(
        tester,
        microApps: [SampleMicroApp()],
      );
      await CoreKitTestHost.signIn(tester);
      await earlier.stop(tester);
      final host = await CoreKitTestHost.start(
        tester,
        microApps: [SampleMicroApp(), FlakyMicroApp()],
        secureStore: earlier.secureStore,
      );
      expect(find.text('Startup failed'), findsOneWidget);
      // When
      await host.retry(tester);
      // Then
      expect(find.text('Ada Demo'), findsOneWidget);
      expect(CoreKitTestHost.signInAction, findsNothing);
    });
  });
}
