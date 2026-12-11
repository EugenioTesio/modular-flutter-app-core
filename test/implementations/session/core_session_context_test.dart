// Feature: Core's session context follows the host's stream of session
// states (data-model.md Session state; contracts/session.md S1, S2, S4, S6;
// SC-023).
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/implementations/session/core_session_context.dart';
import 'package:flutter_test/flutter_test.dart';

const _alice = Authenticated(UserIdentity(userId: 'user-alice'));
const _bob = Authenticated(UserIdentity(userId: 'user-bob'));

void main() {
  group('Given a session context listening to a test stream', () {
    late StreamController<SessionState> stream;
    late CoreSessionContext session;

    setUp(() {
      stream = StreamController<SessionState>();
      session = CoreSessionContext(sessionChanges: stream.stream);
    });

    tearDown(() async {
      await session.dispose();
      await stream.close();
    });

    test('When nothing was published yet, Then current is signed out', () {
      // Then
      expect(session.current, const Unauthenticated());
    });

    test('When states differ from current, '
        'Then each replaces it and goes out once, in order', () async {
      // Given
      final seen = <SessionState>[];
      session.changes.listen(seen.add);

      // When
      stream
        ..add(_alice)
        ..add(_bob)
        ..add(const Unauthenticated());
      await pumpEventQueue();

      // Then
      expect(seen, [_alice, _bob, const Unauthenticated()]);
      expect(session.current, const Unauthenticated());
    });

    test('When a state equals current, Then it is skipped', () async {
      // Given
      final seen = <SessionState>[];
      session.changes.listen(seen.add);

      // When
      stream
        ..add(const Unauthenticated())
        ..add(_alice)
        ..add(const Authenticated(UserIdentity(userId: 'user-alice')));
      await pumpEventQueue();

      // Then
      expect(seen, [_alice]);
    });

    test(
      'When a listener subscribes late, '
      'Then it gets no earlier states, and both listeners get new ones',
      () async {
        // Given
        final first = <SessionState>[];
        session.changes.listen(first.add);
        stream.add(_alice);
        await pumpEventQueue();

        // When
        final late = <SessionState>[];
        session.changes.listen(late.add);
        stream.add(_bob);
        await pumpEventQueue();

        // Then
        expect(session.changes.isBroadcast, isTrue);
        expect(first, [_alice, _bob]);
        expect(late, [_bob]);
      },
    );

    test('When it is disposed, '
        'Then it cancels its subscription and closes changes', () async {
      // Given
      final done = Completer<void>();
      session.changes.listen(null, onDone: done.complete);

      // When
      await session.dispose();

      // Then
      await done.future;
      expect(stream.hasListener, isFalse);
    });
  });

  group('Given a session context without a stream', () {
    test('When it is created, Then the user stays signed out', () async {
      // Given
      final session = CoreSessionContext();
      addTearDown(session.dispose);

      // Then
      expect(session.current, const Unauthenticated());
    });
  });
}
