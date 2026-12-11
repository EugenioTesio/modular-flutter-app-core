// Feature: Startup stops when the sign-in path or the API headers break the
// rules, naming each problem.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/sample_micro_apps/accounts_sample.dart';
import '../support/sample_micro_apps/transfers_sample.dart';

Future<List<CoreStartupProblemType>> _problemsOf(
  WidgetTester tester,
  CoreConfiguration configuration,
) async {
  Object? exception;
  await CoreTestHost.start(
    tester,
    configuration,
    onStartupException: (error, _) => exception = error,
  );
  return [
    for (final problem in (exception! as CoreStartupException).problems)
      problem.type,
  ];
}

CoreApiHeader _header(String name) =>
    CoreApiHeader(name: name, value: (method, address) async => 'value');

void main() {
  setUp(PlatformFakes.install);

  group('Given a sign-in path that breaks the rules', () {
    testWidgets('When no route is declared at it, '
        'Then startup stops with signInRouteNotDeclared', (tester) async {
      // When
      final problems = await _problemsOf(
        tester,
        CoreTestHost.configuration(
          microApps: [AccountsSample()],
          signInPath: '/login',
        ),
      );

      // Then
      expect(problems, [CoreStartupProblemType.signInRouteNotDeclared]);
    });

    testWidgets('When the route at it needs sign-in, '
        'Then startup stops with signInRouteRequiresSignIn', (tester) async {
      // When
      final problems = await _problemsOf(
        tester,
        CoreTestHost.configuration(
          microApps: [AccountsSample()],
          signInPath: '/accounts/settings',
        ),
      );

      // Then
      expect(problems, [CoreStartupProblemType.signInRouteRequiresSignIn]);
    });

    testWidgets('When routes need sign-in and no sign-in path is given, '
        'Then startup stops with signInPathMissing', (tester) async {
      // When
      final problems = await _problemsOf(
        tester,
        CoreTestHost.configuration(
          microApps: [AccountsSample()],
          signInPath: null,
        ),
      );

      // Then
      expect(problems, [CoreStartupProblemType.signInPathMissing]);
    });
  });

  group('Given API headers that break the rules', () {
    for (final (name, headers, type) in [
      (
        'an Authorization header',
        [_header('authorization')],
        CoreStartupProblemType.authorizationApiHeader,
      ),
      (
        'two headers with one name',
        [_header('X-Device-Id'), _header('x-device-id')],
        CoreStartupProblemType.duplicateApiHeader,
      ),
      (
        'a header name with a space',
        [_header('X Device')],
        CoreStartupProblemType.invalidApiHeaderName,
      ),
    ]) {
      testWidgets('When the host gives $name, '
          'Then startup stops with ${type.name}', (tester) async {
        // When
        final problems = await _problemsOf(
          tester,
          CoreTestHost.configuration(microApps: [TransfersSample()])
              .copyWith(apiHeaders: headers),
        );

        // Then
        expect(problems, [type]);
      });
    }
  });
}
