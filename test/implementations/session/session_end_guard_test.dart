// Feature: The sign-in guard follows the stream: a sign-in returns the user
// to what they asked for, and a sign-out or another user drops it.
import 'package:core/core.dart';
import 'package:core/src/implementations/routing/core_navigator.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/session_host.dart';

const _ana = Authenticated(UserIdentity(userId: 'ana'));
const _ben = Authenticated(UserIdentity(userId: 'ben'));

List<String> get _stack => Injector.I.get<CoreRouterNavigation>()!.locations;

void main() {
  group('Given a signed-out user', () {
    testWidgets('When a guarded route is opened and the stream signs in, '
        'Then the user reaches the requested location', (tester) async {
      // Given
      final host = await SessionHost.start(tester);
      host.accounts.context.navigator.go('/accounts/details/42');
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget);

      // When
      await host.publish(tester, _ana);

      // Then
      expect(_stack, ['/accounts', '/accounts/details/42']);
    });

    testWidgets('When the user asked for a guarded route, left sign-in, and '
        'signs in elsewhere, Then a switch to another user drops the request', (
      tester,
    ) async {
      // Given
      final host = await SessionHost.start(tester);
      final navigator = host.accounts.context.navigator;
      navigator.go('/accounts/settings');
      await tester.pumpAndSettle();
      navigator.go('/transfers');
      await tester.pumpAndSettle();
      await host.publish(tester, _ana);

      // When
      await host.publish(tester, _ben);
      navigator.go('/sign-in');
      await tester.pumpAndSettle();

      // Then
      expect(_stack, ['/home']);
    });
  });

  group('Given a signed-in user on a guarded route', () {
    testWidgets('When the stream ends the session, Then the user goes to '
        'sign-in, and the next sign-in lands on the initial location', (
      tester,
    ) async {
      // Given
      final host = await SessionHost.start(tester, first: _ana);
      host.accounts.context.navigator.go('/accounts/settings');
      await tester.pumpAndSettle();

      // When
      await host.publish(tester, const Unauthenticated());

      // Then
      expect(_stack, ['/sign-in']);
      await host.publish(tester, _ben);
      expect(_stack, ['/home']);
    });

    testWidgets('When the app runs without a new state, '
        'Then Core never signs the user out itself', (tester) async {
      // Given
      final host = await SessionHost.start(tester, first: _ana);

      // When
      await tester.pump(const Duration(hours: 2));

      // Then
      expect(host.accounts.context.session.current, _ana);
      expect(host.sessionRecords, ['[session] host received signed in as ana']);
    });
  });
}
