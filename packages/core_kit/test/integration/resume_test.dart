// Feature: Expired session on return to the foreground with .withAuth()
import 'package:core_kit/core_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_kit_test_host.dart';
import '../support/sample_micro_app.dart';

void main() {
  group('Given ada signed in with a refresh token that lasts 1 s', () {
    testWidgets('When the app returns to the foreground after 2 s, '
        'Then the sign-in screen shows, and signing in again works', (
      tester,
    ) async {
      // Given
      await CoreKitTestHost.start(
        tester,
        microApps: [SampleMicroApp()],
        dataSource: AuthDemoRemoteDataSource(
          delay: Duration.zero,
          refreshTokenLifetime: const Duration(seconds: 1),
        ),
      );
      await CoreKitTestHost.signIn(tester);
      expect(find.text('Ada Demo'), findsOneWidget);
      // When
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 2)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ada Demo'), findsOneWidget);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      // Then
      expect(CoreKitTestHost.signInAction, findsOneWidget);
      // When
      await CoreKitTestHost.signIn(tester);
      // Then
      expect(find.text('Ada Demo'), findsOneWidget);
    });
  });
}
