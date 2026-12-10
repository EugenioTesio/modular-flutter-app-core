// Feature: CoreBootstrap starts the micro apps, gives each its own context,
// and hands the app to the runner once.
import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/sample_micro_apps/accounts_sample.dart';
import '../support/sample_micro_apps/transfers_sample.dart';

void main() {
  setUp(PlatformFakes.install);

  group('Given the sample micro apps', () {
    testWidgets('When Core runs, '
        'Then the runner is called once and the initial location shows', (
      tester,
    ) async {
      // Given
      var runs = 0;

      // When
      final runtime = await CoreBootstrap.run(
        (app) {
          runs++;
          return tester.pumpWidget(app);
        },
        configuration: CoreTestHost.configuration(
          microApps: [TransfersSample()],
        ),
      );
      addTearDown(runtime.dispose);
      await tester.pumpAndSettle();

      // Then
      expect(runs, 1);
      expect(runtime.state, CoreRuntimeState.running);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('When Core runs, '
        'Then each micro app initializes once, in order, with its own '
        'complete context', (tester) async {
      // Given
      final order = <String>[];
      final accounts = _OrderedAccounts(order);
      final transfers = _OrderedTransfers(order);

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts, transfers]),
      );

      // Then
      expect(order, ['accounts', 'transfers']);
      expect(accounts.initializedWith, hasLength(1));
      final a = accounts.context;
      final t = transfers.context;
      expect(identical(a.keyValueStore, t.keyValueStore), isFalse);
      expect(identical(a.crashReporter, t.crashReporter), isFalse);
      expect(identical(a.session, t.session), isTrue);
      expect(identical(a.appInfo, t.appInfo), isTrue);
    });

    testWidgets('When a micro app fails to initialize, '
        'Then run still completes and never throws', (tester) async {
      // When
      final runtime = await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [_FailingTransfers()]),
      );

      // Then
      expect(runtime.state, CoreRuntimeState.failed);
    });

    testWidgets('When Core runs, '
        "Then the runner is called inside Core's zone", (tester) async {
      // Given
      Zone? runnerZone;

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [TransfersSample()]),
        runner: (Widget app) {
          runnerZone = Zone.current;
          return tester.pumpWidget(app);
        },
      );

      // Then
      expect(runnerZone, isNot(same(Zone.root)));
      expect(runnerZone, isNot(same(Zone.current)));
    });
  });
}

final class _OrderedAccounts extends AccountsSample {
  _OrderedAccounts(this.order);

  final List<String> order;

  @override
  Future<void> initialize() {
    order.add(id);
    return super.initialize();
  }
}

final class _OrderedTransfers extends TransfersSample {
  _OrderedTransfers(this.order);

  final List<String> order;

  @override
  Future<void> initialize() {
    order.add(id);
    return super.initialize();
  }
}

final class _FailingTransfers extends TransfersSample {
  @override
  Future<void> initialize() async => throw StateError('initialize failed');
}
