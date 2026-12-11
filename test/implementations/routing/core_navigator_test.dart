// Feature: Core's router and navigator behave as Foundations' reference
// router: parameters, outcomes, cancelled openers, not-found, presentation,
// groups, route order, and the initial location.
import 'package:core/core.dart';
import 'package:core/src/implementations/routing/core_navigator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/core_test_host.dart';
import '../../support/platform_fakes.dart';
import '../../support/sample_micro_apps/accounts_sample.dart';
import '../../support/sample_micro_apps/transfers_sample.dart';

const _cancelled = Ok<NavigationResult, NavigationException>(RouteCancelled());

/// Started host and what a test reads from it.
typedef _Host = ({AccountsSample accounts, AppNavigator navigator});

Future<_Host> _pumpApp(
  WidgetTester tester, {
  String initialLocation = '/home',
}) async {
  PlatformFakes.install();
  final accounts = AccountsSample();
  await CoreTestHost.start(
    tester,
    CoreTestHost.configuration(
      microApps: [accounts, TransfersSample()],
      initialLocation: initialLocation,
    ),
  );
  return (accounts: accounts, navigator: accounts.context.navigator);
}

List<String> _stack(_Host host) =>
    Injector.I.get<CoreRouterNavigation>()!.locations;

SampleScreen _screen(WidgetTester tester, String title) => tester
    .widgetList<SampleScreen>(find.byType(SampleScreen))
    .firstWhere((screen) => screen.title == title);

void main() {
  group('Given the Accounts details route at /accounts/details/:accountId', () {
    testWidgets('When the app opens from a deep link with a query, '
        'Then the screen gets the merged parameters and an empty body', (
      tester,
    ) async {
      // When
      await _pumpApp(
        tester,
        initialLocation: '/accounts/details/42?tab=movements',
      );

      // Then
      final screen = _screen(tester, 'Account details');
      expect(screen.parameters, {'accountId': '42', 'tab': 'movements'});
      expect(screen.body, isEmpty);
    });

    testWidgets('When the same location is pushed with a body, '
        'Then the screen also receives the body', (tester) async {
      // Given
      final host = await _pumpApp(tester);

      // When
      final opened = host.navigator.push(
        '/accounts/details/42?tab=movements',
        body: {'source': 'transfers'},
      );
      await tester.pumpAndSettle();

      // Then
      final screen = _screen(tester, 'Account details');
      expect(screen.parameters, {'accountId': '42', 'tab': 'movements'});
      expect(screen.body, {'source': 'transfers'});
      host.navigator.pop();
      await tester.pumpAndSettle();
      expect(await opened, _cancelled);
    });
  });

  group('Given locations that match nothing', () {
    testWidgets('When /nope/screen is pushed, '
        'Then it returns Err(RouteNotFoundException) and nothing opens', (
      tester,
    ) async {
      // Given
      final host = await _pumpApp(tester);

      // When
      final result = await host.navigator.push('/nope/screen');
      await tester.pumpAndSettle();

      // Then
      expect(
        result,
        const Err<NavigationResult, NavigationException>(
          RouteNotFoundException('/nope/screen'),
        ),
      );
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('When go or replace targets an unknown location, '
        'Then each returns Err(RouteNotFoundException)', (tester) async {
      // Given
      final host = await _pumpApp(tester);

      // When
      final went = host.navigator.go('/nope');
      final replaced = await host.navigator.replace('/nope');

      // Then
      expect(
        went,
        const Err<void, NavigationException>(RouteNotFoundException('/nope')),
      );
      expect(
        replaced,
        const Err<NavigationResult, NavigationException>(
          RouteNotFoundException('/nope'),
        ),
      );
    });

    testWidgets('When popUntil targets a path not in the stack, '
        'Then it returns Err(RouteNotFoundException) and closes nothing', (
      tester,
    ) async {
      // Given
      final host = await _pumpApp(tester);
      host.navigator.push('/accounts').ignore();
      await tester.pumpAndSettle();

      // When
      final result = host.navigator.popUntil('/not/in/stack');
      await tester.pumpAndSettle();

      // Then
      expect(
        result,
        const Err<void, NavigationException>(
          RouteNotFoundException('/not/in/stack'),
        ),
      );
      expect(_stack(host), ['/home', '/accounts']);
    });

    testWidgets('When a deep link matches no route, '
        "Then the host's not-found screen is shown", (tester) async {
      // When
      await _pumpApp(tester, initialLocation: '/nope/screen');

      // Then
      expect(find.text('No screen at /nope/screen'), findsOneWidget);
    });
  });

  group('Given the Accounts picker, which returns a choice', () {
    testWidgets('When it is pushed and closed with a result, '
        'Then push completes with Ok(RouteCompleted(result))', (tester) async {
      // Given
      final host = await _pumpApp(tester);
      final opened = host.navigator.push('/accounts/picker');
      await tester.pumpAndSettle();

      // When
      await tester.tap(find.text('Pick a1'));
      await tester.pumpAndSettle();

      // Then
      expect(
        await opened,
        const Ok<NavigationResult, NavigationException>(
          RouteCompleted({'accountId': 'a1'}),
        ),
      );
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('When it is pushed and closed without a result, '
        'Then push completes with Ok(RouteCancelled())', (tester) async {
      // Given
      final host = await _pumpApp(tester);
      final opened = host.navigator.push('/accounts/picker');
      await tester.pumpAndSettle();

      // When
      host.navigator.pop();
      await tester.pumpAndSettle();

      // Then
      expect(await opened, _cancelled);
    });

    testWidgets('When it replaces the current screen and returns a result, '
        'Then replace completes with Ok(RouteCompleted(result))', (
      tester,
    ) async {
      // Given
      final host = await _pumpApp(tester);
      host.navigator.push('/accounts').ignore();
      await tester.pumpAndSettle();

      // When
      final replaced = host.navigator.replace('/accounts/picker');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick a1'));
      await tester.pumpAndSettle();

      // Then
      expect(
        await replaced,
        const Ok<NavigationResult, NavigationException>(
          RouteCompleted({'accountId': 'a1'}),
        ),
      );
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('When it replaces the current screen and closes without a '
        'result, Then replace completes with Ok(RouteCancelled())', (
      tester,
    ) async {
      // Given
      final host = await _pumpApp(tester);
      host.navigator.push('/accounts').ignore();
      await tester.pumpAndSettle();

      // When
      final replaced = host.navigator.replace('/accounts/picker');
      await tester.pumpAndSettle();
      host.navigator.pop();
      await tester.pumpAndSettle();

      // Then
      expect(await replaced, _cancelled);
    });
  });

  group('Given screens pushed on top of Home', () {
    testWidgets('When go targets a known location, '
        'Then it returns Ok and replaces the whole stack', (tester) async {
      // Given
      final host = await _pumpApp(tester);
      host.navigator.push('/accounts').ignore();
      await tester.pumpAndSettle();

      // When
      final result = host.navigator.go('/transfers');
      await tester.pumpAndSettle();

      // Then
      expect(result, const Ok<void, NavigationException>(null));
      expect(find.text('Transfers'), findsOneWidget);
      expect(_stack(host), ['/transfers']);
    });

    testWidgets('When popUntil(/home) runs after two pushes, '
        'Then both screens close and each opener gets RouteCancelled', (
      tester,
    ) async {
      // Given
      final host = await _pumpApp(tester);
      final first = host.navigator.push('/accounts');
      await tester.pumpAndSettle();
      final second = host.navigator.push('/transfers');
      await tester.pumpAndSettle();

      // When
      final result = host.navigator.popUntil('/home');
      await tester.pumpAndSettle();

      // Then
      expect(result, const Ok<void, NavigationException>(null));
      expect(_stack(host), ['/home']);
      expect(await first, _cancelled);
      expect(await second, _cancelled);
    });

    testWidgets('When go replaces the stack, '
        "Then each pushed screen's opener gets RouteCancelled", (tester) async {
      // Given
      final host = await _pumpApp(tester);
      final first = host.navigator.push('/accounts');
      await tester.pumpAndSettle();
      final second = host.navigator.push('/transfers');
      await tester.pumpAndSettle();

      // When
      host.navigator.go('/home');
      await tester.pumpAndSettle();

      // Then
      expect(_stack(host), ['/home']);
      expect(await first, _cancelled);
      expect(await second, _cancelled);
    });

    testWidgets('When the top screen is replaced, '
        "Then the replaced screen's opener gets RouteCancelled", (
      tester,
    ) async {
      // Given
      final host = await _pumpApp(tester);
      final opened = host.navigator.push('/accounts');
      await tester.pumpAndSettle();

      // When
      host.navigator.replace('/transfers').ignore();
      await tester.pumpAndSettle();

      // Then
      expect(_stack(host), ['/home', '/transfers']);
      expect(await opened, _cancelled);
    });

    testWidgets('When popUntil(/home) runs from inside the tab group, '
        'Then it leaves the group and each opener gets RouteCancelled', (
      tester,
    ) async {
      // Given
      final host = await _pumpApp(tester);
      final overview = host.navigator.push('/accounts/tabs/overview');
      await tester.pumpAndSettle();
      final history = host.navigator.push('/accounts/tabs/history');
      await tester.pumpAndSettle();

      // When
      final result = host.navigator.popUntil('/home');
      await tester.pumpAndSettle();

      // Then
      expect(result, const Ok<void, NavigationException>(null));
      expect(_stack(host), ['/home']);
      expect(await overview, _cancelled);
      expect(await history, _cancelled);
    });
  });

  group('Given Home as the only screen', () {
    testWidgets('When it is replaced, '
        'Then replace completes at once with RouteCancelled', (tester) async {
      // Given
      final host = await _pumpApp(tester);

      // When
      final replaced = await host.navigator.replace('/transfers');
      await tester.pumpAndSettle();

      // Then
      expect(replaced, _cancelled);
      expect(_stack(host), ['/transfers']);
    });
  });

  group('Given routes with different presentations', () {
    for (final (path, title, fullscreen) in const [
      ('/accounts/statement', 'Statement', true),
      ('/accounts', 'Accounts', false),
    ]) {
      testWidgets('When $path is pushed, '
          'Then fullscreenDialog is $fullscreen', (tester) async {
        // Given
        final host = await _pumpApp(tester);

        // When
        host.navigator.push(path).ignore();
        await tester.pumpAndSettle();

        // Then
        final route = ModalRoute.of(tester.element(find.text(title)));
        expect((route! as PageRoute<Object?>).fullscreenDialog, fullscreen);
      });
    }
  });

  group('Given the Accounts tab group with a StateScope.group', () {
    testWidgets('When the user moves between tabs, '
        "Then the group's state is kept", (tester) async {
      // Given
      final host = await _pumpApp(
        tester,
        initialLocation: '/accounts/tabs/overview',
      );
      tester
          .element(find.text('Tab overview'))
          .store(host.accounts.tabVisits)
          .update((visits) => visits + 1);

      // When
      host.navigator.go('/accounts/tabs/history');
      await tester.pumpAndSettle();

      // Then
      final visits = tester
          .element(find.text('Tab history'))
          .store(host.accounts.tabVisits)
          .value;
      expect(visits, 1);
    });

    testWidgets('When the user leaves the group and comes back, '
        "Then the group's state starts over", (tester) async {
      // Given
      final host = await _pumpApp(
        tester,
        initialLocation: '/accounts/tabs/overview',
      );
      tester
          .element(find.text('Tab overview'))
          .store(host.accounts.tabVisits)
          .update((visits) => visits + 1);

      // When
      host.navigator.go('/home');
      await tester.pumpAndSettle();
      host.navigator.go('/accounts/tabs/overview');
      await tester.pumpAndSettle();

      // Then
      final visits = tester
          .element(find.text('Tab overview'))
          .store(host.accounts.tabVisits)
          .value;
      expect(visits, 0);
    });
  });

  group("Given the host's routes and the micro apps' routes", () {
    testWidgets('When the app starts, '
        'Then it opens at the initial location', (tester) async {
      // When
      final host = await _pumpApp(tester, initialLocation: '/transfers');

      // Then
      expect(_stack(host), ['/transfers']);
      expect(find.text('Transfers'), findsOneWidget);
    });

    testWidgets("When the router is built, Then the host's routes come first", (
      tester,
    ) async {
      // When
      await _pumpApp(tester);

      // Then
      final routes = Injector.I
          .get<CoreRouterNavigation>()!
          .router
          .configuration
          .routes;
      expect((routes.first as GoRoute).path, '/home');
    });
  });
}
