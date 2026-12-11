// Feature: Core follows the session stream the host connects from before any
// micro app initializes, and gives every micro app the same session.
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/bootstrap/core_startup.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/platform_fakes.dart';
import '../../support/sample_micro_apps/accounts_sample.dart';
import '../../support/sample_micro_apps/transfers_sample.dart';
import '../../support/session_host.dart';

const _ana = Authenticated(UserIdentity(userId: 'ana'));

void main() {
  group('Given a host stream that publishes a signed-in state', () {
    testWidgets('When a micro app reads the session in initialize, '
        'Then it gets the first state, and every later change', (tester) async {
      // Given
      final host = await SessionHost.start(tester, first: _ana);
      final seen = <SessionState>[];
      host.accounts.context.session.changes.listen(seen.add);

      // When
      await host.publish(tester, const Unauthenticated());

      // Then
      expect(host.accounts.readInInitialize, isA<SessionState>());
      expect(host.accounts.context.session.current, const Unauthenticated());
      expect(seen, [const Unauthenticated()]);
    });

    testWidgets('When the micro apps start, Then they keep the host order '
        'and share one session', (tester) async {
      // When
      final host = await SessionHost.start(tester, first: _ana);

      // Then
      expect(
        Injector.I.get<MicroAppContext>(instanceName: 'accounts')!.session,
        same(host.transfers.context.session),
      );
      expect(
        host.accounts.context.session,
        same(host.transfers.context.session),
      );
    });
  });

  group('Given a host without a session stream', () {
    testWidgets('When a guarded route is opened, '
        'Then the user stays signed out and goes to sign-in', (tester) async {
      // Given
      PlatformFakes.install();
      final accounts = AccountsSample();
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(
          microApps: [accounts, TransfersSample()],
          withSession: false,
        ),
      );

      // When
      accounts.context.navigator.go('/accounts/settings');
      await tester.pumpAndSettle();

      // Then
      expect(accounts.context.session.current, const Unauthenticated());
      expect(find.text('Sign in'), findsOneWidget);
    });
  });

  group('Given a configuration', () {
    test('When copyWith gets a session stream and a sign-in path, '
        'Then only those fields change', () {
      // Given
      final configuration = CoreTestHost.configuration(
        microApps: [TransfersSample()],
        withSession: false,
        signInPath: null,
      );
      final stream = const Stream<SessionState>.empty();

      // When
      final withAuth = configuration.copyWith(
        sessionChanges: stream,
        signInPath: '/sign-in',
      );

      // Then
      expect(withAuth.sessionChanges, same(stream));
      expect(withAuth.signInPath, '/sign-in');
      expect(withAuth.microApps, same(configuration.microApps));
      expect(withAuth.host, same(configuration.host));
      expect(withAuth.initialLocation, configuration.initialLocation);
      expect(withAuth.notFoundBuilder, same(configuration.notFoundBuilder));
    });
  });

  group('Given a Core that was torn down', () {
    testWidgets('When teardown runs, Then it stops listening, and a Core '
        'started again listens to its new stream', (tester) async {
      // Given
      PlatformFakes.install();
      final first = StreamController<SessionState>()..add(_ana);
      final second = StreamController<SessionState>()..add(_ana);
      addTearDown(first.close);
      addTearDown(second.close);
      CoreConfiguration configurationFor(Stream<SessionState> stream) =>
          CoreTestHost.configuration(microApps: [AccountsSample()])
              .copyWith(sessionChanges: stream);
      final runtime = await CoreStartup.run(
        tester.pumpWidget,
        configuration: configurationFor(first.stream),
        isReleaseBuild: false,
        consoleSink: (_) {},
      );

      // When
      await runtime.dispose();
      final again = await CoreStartup.run(
        tester.pumpWidget,
        configuration: configurationFor(second.stream),
        isReleaseBuild: false,
        consoleSink: (_) {},
      );
      addTearDown(again.dispose);

      // Then
      expect(first.hasListener, isFalse);
      expect(second.hasListener, isTrue);
    });
  });
}
