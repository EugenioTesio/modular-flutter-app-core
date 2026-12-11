// Feature: An error on the session stream, or its end, never reaches a micro
// app: Core keeps the current state and prints one warning.
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/implementations/session/core_session_context.dart';
import 'package:flutter_test/flutter_test.dart';

const _ana = Authenticated(UserIdentity(userId: 'ana'));

void main() {
  group('Given a session context signed in through a test stream', () {
    late StreamController<SessionState> stream;
    late CoreSessionContext session;
    late List<String> warnings;
    late List<Object> errors;
    late bool done;

    setUp(() async {
      stream = StreamController<SessionState>();
      warnings = [];
      errors = [];
      done = false;
      session = CoreSessionContext(
        sessionChanges: stream.stream,
        onWarning: warnings.add,
      );
      session.changes.listen(
        null,
        onError: errors.add,
        onDone: () => done = true,
      );
      stream.add(_ana);
      await pumpEventQueue();
    });

    tearDown(() => session.dispose());

    test('When the stream sends an error, Then current stays, no listener '
        'gets the error, and one warning names its type only', () async {
      // When
      stream.addError(StateError('token abc expired'));
      await pumpEventQueue();

      // Then
      expect(session.current, _ana);
      expect(errors, isEmpty);
      expect(warnings, ['stream error StateError, keeping signed in']);
    });

    test('When the stream ends, Then current stays, changes stays open, '
        'and one warning prints', () async {
      // When
      await stream.close();
      await pumpEventQueue();

      // Then
      expect(session.current, _ana);
      expect(done, isFalse);
      expect(warnings, ['stream ended, keeping signed in']);
    });
  });
}
