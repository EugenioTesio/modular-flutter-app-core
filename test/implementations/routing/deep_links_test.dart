// Feature: Every route the micro apps declare opens by path and by deep
// link, and a location that matches nothing shows the host's not-found
// screen.
import 'package:core/core.dart';
import 'package:core/src/implementations/routing/core_navigator.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/platform_fakes.dart';
import '../../support/sample_micro_apps/accounts_sample.dart';
import '../../support/sample_micro_apps/transfers_sample.dart';

/// Each location the sample micro apps and the test host declare, with the
/// text its screen shows.
const _declared = {
  '/home': 'Home',
  '/accounts': 'Accounts',
  '/accounts/details/7': 'Account details {accountId: 7}',
  '/accounts/settings': 'Account settings',
  '/accounts/statement': 'Statement',
  '/accounts/tabs/overview': 'Tab overview',
  '/accounts/tabs/history': 'Tab history',
  '/transfers': 'Transfers',
  '/transfers/new': 'New transfer',
};

Future<AccountsSample> _start(WidgetTester tester) async {
  PlatformFakes.install();
  final accounts = AccountsSample();
  await CoreTestHost.start(
    tester,
    CoreTestHost.configuration(microApps: [accounts, TransfersSample()]),
  );
  return accounts;
}

/// Sends [location] to the app the way the platform delivers a deep link.
Future<void> _openDeepLink(WidgetTester tester, String location) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.navigation.name,
    SystemChannels.navigation.codec.encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': location}),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

SampleScreen _screen(WidgetTester tester, String title) => tester
    .widgetList<SampleScreen>(find.byType(SampleScreen))
    .firstWhere((screen) => screen.title == title);

void main() {
  group('Given the routes the sample micro apps declare', () {
    for (final MapEntry(key: location, value: text) in _declared.entries) {
      testWidgets('When $location is opened by path, Then its screen shows', (
        tester,
      ) async {
        // Given
        final accounts = await _start(tester);

        // When
        accounts.context.navigator.go(location);
        await tester.pumpAndSettle();

        // Then
        expect(find.text(text), findsOneWidget);
      });

      testWidgets('When $location arrives as a deep link, '
          'Then its screen shows', (tester) async {
        // Given
        await _start(tester);

        // When
        await _openDeepLink(tester, location);

        // Then
        expect(find.text(text), findsOneWidget);
        expect(
          Injector.I.get<CoreRouterNavigation>()!.locations.last,
          location,
        );
      });
    }

    testWidgets('When the account picker arrives as a deep link, '
        'Then the picker shows', (tester) async {
      // Given
      await _start(tester);

      // When
      await _openDeepLink(tester, '/accounts/picker');

      // Then
      expect(find.byType(SampleAccountPicker), findsOneWidget);
    });
  });

  group('Given a deep link with a path parameter and a query', () {
    testWidgets('When it opens, Then the screen gets accountId and tab, '
        'and an empty body', (tester) async {
      // Given
      await _start(tester);

      // When
      await _openDeepLink(tester, '/accounts/details/42?tab=movements');

      // Then
      final screen = _screen(tester, 'Account details');
      expect(screen.parameters, {'accountId': '42', 'tab': 'movements'});
      expect(screen.body, isEmpty);
    });
  });

  group('Given a location that no micro app declares', () {
    testWidgets("When it arrives as a deep link, Then the host's not-found "
        'screen shows it', (tester) async {
      // Given
      await _start(tester);

      // When
      await _openDeepLink(tester, '/nowhere/42');

      // Then
      expect(find.text('No screen at /nowhere/42'), findsOneWidget);
    });

    testWidgets('When a micro app pushes it, '
        'Then push returns RouteNotFoundException and no screen opens', (
      tester,
    ) async {
      // Given
      final accounts = await _start(tester);

      // When
      final result = await accounts.context.navigator.push('/nowhere/42');
      await tester.pumpAndSettle();

      // Then
      expect(
        result,
        const Err<NavigationResult, NavigationException>(
          RouteNotFoundException('/nowhere/42'),
        ),
      );
      expect(find.text('Home'), findsOneWidget);
      expect(Injector.I.get<CoreRouterNavigation>()!.locations, ['/home']);
    });
  });

  group('Given a screen pushed on top of Home', () {
    testWidgets('When a deep link replaces the stack, '
        'Then the push completes with Ok(RouteCancelled())', (tester) async {
      // Given
      final accounts = await _start(tester);
      final opened = accounts.context.navigator.push('/accounts');
      await tester.pumpAndSettle();

      // When
      await _openDeepLink(tester, '/transfers');

      // Then
      expect(
        await opened,
        const Ok<NavigationResult, NavigationException>(RouteCancelled()),
      );
      expect(find.text('Transfers'), findsOneWidget);
    });
  });
}
