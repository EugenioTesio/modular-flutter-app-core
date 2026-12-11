// Feature: An example without the auth micro app connects its own session
// stream, and micro apps follow it exactly as with the auth micro app.
import 'package:core/core.dart';
import 'package:core/src/implementations/routing/core_navigator.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/session_host.dart';

void main() {
  group('Given a sample host that connects its own session stream', () {
    testWidgets('When it publishes signed out, signed in, another user, and '
        'an expiry, Then micro apps are notified and guarded routes are '
        'guarded again', (tester) async {
      // Given
      final host = await SessionHost.start(tester);
      final seen = <SessionState>[];
      host.transfers.context.session.changes.listen(seen.add);
      final navigator = host.accounts.context.navigator;

      // When
      await host.publish(
        tester,
        const Authenticated(UserIdentity(userId: 'u1')),
      );
      navigator.go('/accounts/settings');
      await tester.pumpAndSettle();
      await host.publish(
        tester,
        const Authenticated(UserIdentity(userId: 'u2')),
      );
      await host.publish(tester, const Unauthenticated());

      // Then
      expect(seen, const [
        Authenticated(UserIdentity(userId: 'u1')),
        Authenticated(UserIdentity(userId: 'u2')),
        Unauthenticated(),
      ]);
      expect(Injector.I.get<CoreRouterNavigation>()!.locations, ['/sign-in']);
    });
  });
}
