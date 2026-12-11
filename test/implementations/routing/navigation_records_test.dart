// Feature: Each navigator operation logs one `navigation` record with its
// path, its body, and its outcome, and the router prints nothing of its own
// (FR-027, FR-085).
import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/platform_fakes.dart';
import '../../support/sample_micro_apps/accounts_sample.dart';
import '../../support/sample_micro_apps/transfers_sample.dart';

/// Started host and what a test reads from it.
typedef _Host = ({
  AppNavigator navigator,
  List<String> records,
  List<String> printed,
});

Future<_Host> _pumpApp(WidgetTester tester) async {
  PlatformFakes.install();
  final accounts = AccountsSample();
  final records = <String>[];
  await CoreTestHost.start(
    tester,
    CoreTestHost.configuration(microApps: [accounts, TransfersSample()]),
    printed: records,
  );
  records.clear();
  return (
    navigator: accounts.context.navigator,
    records: records,
    printed: <String>[],
  );
}

List<String> _navigation(_Host host) => [
  for (final record in host.records)
    if (record.startsWith('[navigation]')) record,
];

void main() {
  group('Given a running app at /home', () {
    testWidgets('When accounts pushes a screen with a body and it closes, '
        'Then one record shows the path, the body, and the outcome', (
      tester,
    ) async {
      // Given
      final host = await _pumpApp(tester);

      // When
      final opened = host.navigator.push(
        '/accounts/details/42',
        body: {'source': 'transfers', 'token': 'abc'},
      );
      await tester.pumpAndSettle();
      host.navigator.pop(result: {'accountId': 'a1'});
      await tester.pumpAndSettle();
      await opened;

      // Then
      expect(_navigation(host), [
        '[navigation] accounts sent pop result: {accountId: a1} -> closed',
        '[navigation] accounts sent push /accounts/details/42 '
            'body: {source: transfers, token: ***} '
            '-> completed {accountId: a1}',
      ]);
    });

    testWidgets('When go, replace, and popUntil run, '
        'Then each logs one record with its outcome', (tester) async {
      // Given
      final host = await _pumpApp(tester);

      // When
      host.navigator.go('/accounts');
      await tester.pumpAndSettle();
      final replaced = host.navigator.replace('/accounts/tabs/overview');
      await tester.pumpAndSettle();
      host.navigator.popUntil('/nowhere');
      host.navigator.go('/home');
      await tester.pumpAndSettle();
      await replaced;

      // Then
      // The replaced screen was the only one, so replace completes at once.
      expect(_navigation(host), [
        '[navigation] accounts sent go /accounts -> ok',
        '[navigation] accounts sent replace /accounts/tabs/overview '
            '-> cancelled',
        '[navigation] accounts sent popUntil /nowhere -> not found',
        '[navigation] accounts sent go /home -> ok',
      ]);
    });

    testWidgets('When nothing can close and pop runs, '
        'Then the record says so', (tester) async {
      // Given
      final host = await _pumpApp(tester);

      // When
      host.navigator.pop();

      // Then
      expect(_navigation(host), [
        '[navigation] accounts sent pop -> nothing to close',
      ]);
    });

    testWidgets('When the app navigates, '
        "Then no line reaches the zone's print hook", (tester) async {
      // Given
      final host = await _pumpApp(tester);

      // When
      await runZoned(
        () async {
          host.navigator.go('/accounts');
          await tester.pumpAndSettle();
        },
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => host.printed.add(line),
        ),
      );

      // Then
      expect(host.printed, isEmpty);
      expect(_navigation(host), hasLength(1));
    });
  });
}
