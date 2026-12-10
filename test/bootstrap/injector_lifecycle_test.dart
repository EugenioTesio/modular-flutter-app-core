// Feature: Each startup attempt initializes its own injector as Injector.I and
// registers every micro app's context and capabilities under its id, the
// same instances through both lookups. Disposing removes it, reset keeps
// the contexts, and a second live bootstrap stops with an
// InjectorAlreadyInitializedException.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';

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
}
