// Feature: Conflicts of .withAuth()
import 'package:core_kit/core_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:switchable_state_riverpod/switchable_state_riverpod.dart';

import '../support/sample_host_screens.dart';
import '../support/sample_micro_app.dart';

void main() {
  const names = {
    CoreKitAuthConflictType.sessionChanges: 'a session stream (sessionChanges)',
    CoreKitAuthConflictType.signInPath: 'a sign-in path (signInPath)',
    CoreKitAuthConflictType.authMicroApp:
        'the auth micro app (a micro app with the id auth)',
  };

  CoreConfiguration configurationWith(Set<CoreKitAuthConflictType> conflicts) =>
      CoreConfiguration(
        hostType: CoreHostType.example,
        microApps: [
          SampleMicroApp(),
          if (conflicts.contains(CoreKitAuthConflictType.authMicroApp))
            AuthMicroApp(),
        ],
        environment: AppInfoEnvironment.development,
        environmentValues: {
          AppInfoEnvironment.development: CoreEnvironmentValues(
            baseUrl: Uri.parse('https://api.core-kit.invalid'),
          ),
        },
        sessionChanges:
            conflicts.contains(CoreKitAuthConflictType.sessionChanges)
            ? const Stream.empty()
            : null,
        signInPath: conflicts.contains(CoreKitAuthConflictType.signInPath)
            ? '/login'
            : null,
        stateAdapter: const RiverpodStateAdapter(),
        initialLocation: SampleMicroApp.homePath,
        notFoundBuilder: SampleHostScreens.notFound,
        startupExceptionBuilder: SampleHostScreens.startupFailed,
      );

  Matcher throwsConflicts(Set<CoreKitAuthConflictType> conflicts) => throwsA(
    isA<CoreKitAuthConflictException>()
        .having((it) => it.conflicts, 'conflicts', conflicts)
        .having(
          (it) => it.toString(),
          'toString',
          'CoreKitAuthConflictException: the configuration already has '
              '${conflicts.map((type) => names[type]).join(', ')}',
        ),
  );

  group('Given a configuration that already has part of the wiring', () {
    for (final type in CoreKitAuthConflictType.values) {
      test('When only ${type.name} conflicts, '
          'Then .withAuth() throws and names it', () {
        // Given
        final configuration = configurationWith({type});
        // When
        // Then
        expect(configuration.withAuth, throwsConflicts({type}));
      });
    }

    test('When all three conflict, '
        'Then .withAuth() throws and names each one', () {
      // Given
      final all = CoreKitAuthConflictType.values.toSet();
      final configuration = configurationWith(all);
      // When
      // Then
      expect(configuration.withAuth, throwsConflicts(all));
    });

    test('When .withAuth() was called already, '
        'Then a second call throws and names all three', () {
      // Given
      final configuration = configurationWith({}).withAuth();
      // When
      // Then
      expect(
        configuration.withAuth,
        throwsConflicts(CoreKitAuthConflictType.values.toSet()),
      );
    });
  });

  group('Given two conflict exceptions', () {
    test('When they hold the same conflicts, '
        'Then they are equal, and different ones are not', () {
      // Given
      CoreKitAuthConflictException exception(
        List<CoreKitAuthConflictType> types,
      ) => CoreKitAuthConflictException(conflicts: types.toSet());
      final one = exception(CoreKitAuthConflictType.values);
      // When
      final same = exception(CoreKitAuthConflictType.values.reversed.toList());
      final other = exception([CoreKitAuthConflictType.signInPath]);
      // Then
      expect(same, one);
      expect(same.hashCode, one.hashCode);
      expect(other, isNot(one));
    });
  });
}
