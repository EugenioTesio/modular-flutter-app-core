// Feature: Each applied session state prints one session record with only
// the user id, and sets the crash reporter's user identifier.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/session_host.dart';

const _ana = Authenticated(
  UserIdentity(
    userId: 'ana',
    displayName: 'Ana Pérez',
    email: 'ana@example.com',
  ),
);
const _ben = Authenticated(UserIdentity(userId: 'ben'));

void main() {
  group('Given a host stream that starts signed out', () {
    testWidgets('When states are published, Then each prints one record and '
        'sets the user identifier', (tester) async {
      // Given
      final host = await SessionHost.start(tester);

      // When
      await host.publish(tester, _ana);
      await host.publish(tester, _ben);
      await host.publish(tester, const Unauthenticated());

      // Then
      expect(host.sessionRecords, [
        '[session] host received signed out',
        '[session] host received signed in as ana',
        '[session] host received switched to ben',
        '[session] host received signed out',
      ]);
      expect(host.userIdentifiers, [null, 'ana', 'ben', null]);
    });

    testWidgets('When a state equal to current is published, '
        'Then nothing prints and nothing is set', (tester) async {
      // Given
      final host = await SessionHost.start(tester, first: _ana);
      final records = host.sessionRecords.length;
      final identifiers = host.userIdentifiers.length;

      // When
      await host.publish(
        tester,
        const Authenticated(
          UserIdentity(
            userId: 'ana',
            displayName: 'Ana Pérez',
            email: 'ana@example.com',
          ),
        ),
      );

      // Then
      expect(host.sessionRecords, hasLength(records));
      expect(host.userIdentifiers, hasLength(identifiers));
    });

    testWidgets('When a signed-in state is recorded, '
        'Then no name or email appears', (tester) async {
      // When
      final host = await SessionHost.start(tester, first: _ana);

      // Then
      final text = host.records.join('\n');
      expect(text, isNot(contains('Ana Pérez')));
      expect(text, isNot(contains('ana@example.com')));
    });
  });
}
