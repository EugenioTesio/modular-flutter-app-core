// Feature: Each startup attempt initializes its own injector as Injector.I and
// registers every micro app's context and capabilities under its id, the
// same instances through both lookups, and the host's state adapter
// unnamed, which no micro app can replace. Disposing removes it, reset
// keeps the contexts, and a second live bootstrap stops with an
// InjectorAlreadyInitializedException.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:switchable_state_bloc/switchable_state_bloc.dart';
import 'package:switchable_state_riverpod/switchable_state_riverpod.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/sample_micro_apps/accounts_sample.dart';

void main() {
  setUp(PlatformFakes.install);

  group('Given a running Core with the sample micro apps', () {
    testWidgets('When a micro app reads its analytics through its context '
        'and by type, Then both are the instance its context holds', (
      tester,
    ) async {
      // Given
      final (accounts, transfers) = CoreTestHost.samples();
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts, transfers]),
      );

      // When
      final throughContext = Injector.I
          .get<MicroAppContext>(instanceName: 'accounts')!
          .analytics;
      final byType = Injector.I.get<Analytics>(instanceName: 'accounts');

      // Then
      expect(throughContext, same(accounts.context.analytics));
      expect(byType, same(throughContext));
      expect(
        Injector.I.get<Analytics>(instanceName: 'transfers'),
        same(transfers.context.analytics),
      );
      expect(Injector.I.get<Analytics>(), isNull);
    });

    testWidgets('When a micro app resets Injector.I, '
        'Then its own registrations go and every context stays', (
      tester,
    ) async {
      // Given
      final (accounts, transfers) = CoreTestHost.samples();
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts, transfers]),
      );
      Injector.I.registerSingleton<String>('own');

      // When
      await Injector.I.reset();

      // Then
      expect(Injector.I.get<String>(), isNull);
      expect(
        Injector.I.get<MicroAppContext>(instanceName: 'accounts'),
        same(accounts.context),
      );
      expect(
        Injector.I.get<ApiClient>(instanceName: 'transfers'),
        same(transfers.context.apiClient),
      );
    });

    testWidgets('When a micro app resets Injector.I, '
        "Then Core's services keep serving every context", (tester) async {
      // Given
      final (accounts, transfers) = CoreTestHost.samples();
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts, transfers]),
      );

      // When
      await Injector.I.reset();

      // Then
      final response = await accounts.requestPendingTransfers();
      expect(response.statusCode, InterModuleStatusCode.ok);
      expect(
        accounts.context.navigator.go('/home'),
        isA<Ok<void, NavigationException>>(),
      );
    });

    testWidgets('When the runtime is disposed, '
        'Then Injector.I is no longer initialized', (tester) async {
      // Given
      final runtime = await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [CoreTestHost.samples().$1]),
      );

      // When
      await runtime.dispose();

      // Then
      expect(Injector.isInitialized, isFalse);
    });

    testWidgets('When a second Core starts while the first runs, '
        'Then it stops with an InjectorAlreadyInitializedException and the '
        "first keeps its injector", (tester) async {
      // Given
      final accounts = CoreTestHost.samples().$1;
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts]),
      );
      final errors = <Object>[];

      // When
      final second = await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [CoreTestHost.samples().$1]),
        onStartupException: (error, _) => errors.add(error),
      );

      // Then
      expect(errors.single, isA<InjectorAlreadyInitializedException>());
      expect(second.state, CoreRuntimeState.failed);
      expect(
        Injector.I.get<MicroAppContext>(instanceName: 'accounts'),
        same(accounts.context),
      );
    });
  });

  group('Given a host whose state adapter is Riverpod', () {
    const adapter = RiverpodStateAdapter();

    testWidgets('When a micro app reads the state adapter from Injector.I in '
        "its initialize, Then it gets the host's adapter", (tester) async {
      // Given
      final accounts = _AdapterReadingAccounts();

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts])
            .copyWith(stateAdapter: adapter),
      );

      // Then
      expect(accounts.readInInitialize, same(adapter));
      expect(Injector.I.get<StateAdapter>(), same(adapter));
    });

    testWidgets('When a micro app overrides, unregisters, and resets the '
        "state adapter, Then Injector.I keeps the host's adapter", (
      tester,
    ) async {
      // Given
      final printed = <String>[];
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [CoreTestHost.samples().$1])
            .copyWith(stateAdapter: adapter),
        printed: printed,
      );

      // When
      Injector.I.registerSingleton<StateAdapter>(
        const CubitStateAdapter(),
        override: true,
      );
      await Injector.I.unregister<StateAdapter>();
      await Injector.I.reset();

      // Then
      expect(Injector.I.get<StateAdapter>(), same(adapter));
      expect(
        printed.where((record) => record.contains('StateAdapter')),
        hasLength(2),
      );
    });
  });
}

/// Accounts sample that keeps the state adapter its `initialize` read from
/// `Injector.I`.
final class _AdapterReadingAccounts extends AccountsSample {
  /// Adapter that `initialize` read.
  StateAdapter? readInInitialize;

  @override
  Future<void> initialize() async {
    await super.initialize();
    readInInitialize = Injector.I.get<StateAdapter>();
  }
}
