// Feature: Core's sign-in guard keeps signed-out users away from routes that
// need sign-in, and brings them back to what they asked for after sign-in.
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/implementations/routing/core_navigator.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/platform_fakes.dart';
import '../../support/sample_micro_apps/accounts_sample.dart';
import '../../support/sample_micro_apps/transfers_sample.dart';

const _cancelled = Ok<NavigationResult, NavigationException>(RouteCancelled());

const _ana = Authenticated(UserIdentity(userId: 'ana'));
const _ben = Authenticated(UserIdentity(userId: 'ben'));

/// Host route where the user signs in.
final _signIn = MicroAppRoute(
  path: '/sign-in',
  requiresAuthentication: false,
  builder: (context, parameters, body) => const SampleScreen(title: 'Sign in'),
);

/// Host route that needs sign-in, with a child that opts out but still
/// needs sign-in through it.
final _vault = MicroAppRoute(
  path: '/vault',
  builder: (context, parameters, body) => const SampleScreen(title: 'Vault'),
  routes: [
    MicroAppRoute(
      path: 'open',
      requiresAuthentication: false,
      builder: (context, parameters, body) =>
          const SampleScreen(title: 'Vault open'),
    ),
  ],
);

/// Started host, the session stream it follows, and its navigator.
final class _Host {
  _Host(this.sessions, this.navigator);

  final StreamController<SessionState> sessions;
  final AppNavigator navigator;

  List<String> get stack => Injector.I.get<CoreRouterNavigation>()!.locations;

  Future<void> signIn(WidgetTester tester, [SessionState user = _ana]) async {
    sessions.add(user);
    await tester.pumpAndSettle();
  }

  Future<void> signOut(WidgetTester tester) async {
    sessions.add(const Unauthenticated());
    await tester.pumpAndSettle();
  }

  static Future<_Host> start(
    WidgetTester tester, {
    String initialLocation = '/home',
    SessionState session = const Unauthenticated(),
    bool returnToRequestedLocation = true,
  }) async {
    PlatformFakes.install();
    final sessions = StreamController<SessionState>();
    addTearDown(sessions.close);
    final accounts = AccountsSample();
    await CoreTestHost.start(
      tester,
      CoreTestHost.configuration(
        microApps: [accounts, TransfersSample()],
        initialLocation: initialLocation,
      ).copyWith(
        host: ModularAppHost(routes: [CoreTestHost.home, _signIn, _vault]),
        signInPath: '/sign-in',
        sessionChanges: sessions.stream,
        returnToRequestedLocation: returnToRequestedLocation,
      ),
    );
    final host = _Host(sessions, accounts.context.navigator);
    if (session is Authenticated) await host.signIn(tester, session);
    return host;
  }
}

void main() {
  group('Given a signed-out user', () {
    testWidgets('When a route that needs sign-in by its own flag is opened, '
        'Then the user goes to sign-in, and to that route after sign-in', (
      tester,
    ) async {
      // Given
      final host = await _Host.start(tester);

      // When
      host.navigator.go('/accounts/settings');
      await tester.pumpAndSettle();

      // Then
      expect(find.text('Sign in'), findsOneWidget);
      await host.signIn(tester);
      expect(find.text('Account settings'), findsOneWidget);
      expect(host.stack, ['/accounts/settings']);
    });

    testWidgets('When a route that requires sign-in through its parent is '
        'opened, Then the host redirects to sign-in', (tester) async {
      // Given: /vault/open opts out, but /vault requires sign-in.
      final host = await _Host.start(tester);

      // When
      host.navigator.go('/vault/open');
      await tester.pumpAndSettle();

      // Then
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Vault open'), findsNothing);
      await host.signIn(tester);
      expect(find.text('Vault open'), findsOneWidget);
    });

    testWidgets('When a deep link needs sign-in, '
        'Then the app opens on sign-in, and on the link after sign-in', (
      tester,
    ) async {
      // When
      final host = await _Host.start(
        tester,
        initialLocation: '/accounts/details/42?tab=movements',
      );

      // Then
      expect(find.text('Sign in'), findsOneWidget);
      await host.signIn(tester);
      expect(
        find.text('Account details {accountId: 42, tab: movements}'),
        findsOneWidget,
      );
    });

    testWidgets('When a route with requiresAuthentication: false is opened, '
        'Then it opens', (tester) async {
      // Given
      final host = await _Host.start(tester, initialLocation: '/sign-in');

      // When
      host.navigator.go('/accounts');
      await tester.pumpAndSettle();

      // Then
      expect(find.text('Accounts'), findsOneWidget);
    });

    testWidgets('When the host turns off returnToRequestedLocation, '
        'Then sign-in lands on the initial location', (tester) async {
      // Given
      final host = await _Host.start(tester, returnToRequestedLocation: false);
      host.navigator.go('/accounts/settings');
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget);

      // When
      await host.signIn(tester);

      // Then
      expect(find.text('Home'), findsOneWidget);
      expect(host.stack, ['/home']);
    });

    testWidgets('When a guarded route is pushed and sign-in is abandoned, '
        'Then push completes with Ok(RouteCancelled())', (tester) async {
      // Given
      final host = await _Host.start(tester);
      final opened = host.navigator.push('/accounts/settings');
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget);

      // When
      host.navigator.pop();
      await tester.pumpAndSettle();

      // Then
      expect(await opened, _cancelled);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('When a guarded route is pushed and the user signs in, '
        'Then the push completes with Ok(RouteCancelled()) and the route '
        'opens', (tester) async {
      // Given
      final host = await _Host.start(tester);
      final opened = host.navigator.push('/accounts/settings');
      await tester.pumpAndSettle();

      // When
      await host.signIn(tester);

      // Then
      expect(await opened, _cancelled);
      expect(find.text('Account settings'), findsOneWidget);
    });
  });

  group('Given a signed-in user', () {
    testWidgets('When sign-in is opened with nothing remembered, '
        'Then the user goes to the initial location', (tester) async {
      // Given
      final host = await _Host.start(tester, session: _ana);
      host.navigator.go('/transfers');
      await tester.pumpAndSettle();

      // When
      host.navigator.go('/sign-in');
      await tester.pumpAndSettle();

      // Then
      expect(find.text('Home'), findsOneWidget);
      expect(host.stack, ['/home']);
    });

    testWidgets('When the session ends on a pushed guarded route, '
        'Then the user goes to sign-in, and the next sign-in lands on the '
        'initial location', (tester) async {
      // Given
      final host = await _Host.start(tester, session: _ana);
      final opened = host.navigator.push('/accounts/settings');
      await tester.pumpAndSettle();
      expect(find.text('Account settings'), findsOneWidget);

      // When
      await host.signOut(tester);

      // Then
      expect(find.text('Sign in'), findsOneWidget);
      expect(await opened, _cancelled);
      await host.signIn(tester);
      expect(find.text('Home'), findsOneWidget);
      expect(host.stack, ['/home']);
    });

    testWidgets('When the session ends on a guarded route and another user '
        'signs in, Then that user lands on the initial location', (
      tester,
    ) async {
      // Given
      final host = await _Host.start(tester, session: _ana);
      host.navigator.go('/vault');
      await tester.pumpAndSettle();
      expect(find.text('Vault'), findsOneWidget);

      // When
      await host.signOut(tester);
      expect(find.text('Sign in'), findsOneWidget);
      await host.signIn(tester, _ben);

      // Then
      expect(find.text('Home'), findsOneWidget);
      expect(host.stack, ['/home']);
    });

    testWidgets('When the session ends on a route that needs no sign-in, '
        'Then the user stays there', (tester) async {
      // Given
      final host = await _Host.start(tester, session: _ana);
      host.navigator.go('/transfers');
      await tester.pumpAndSettle();

      // When
      await host.signOut(tester);

      // Then
      expect(find.text('Transfers'), findsOneWidget);
      expect(host.stack, ['/transfers']);
    });
  });
}
