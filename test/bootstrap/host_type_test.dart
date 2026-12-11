// Feature: The host type decides whether a micro app's context and
// capabilities can be replaced. In a micro app's example, the
// configuration's overrides and runtime overrides take effect, and both
// lookups agree; a replaced store still accepts only declared keys. In the
// App Shell, they have no effect and print a warning.
import 'package:core/core.dart';
import 'package:core/src/implementations/permissions/core_platform_device_permissions.dart';
import 'package:core/src/implementations/permissions/micro_app_device_permissions.dart';
import 'package:core/src/implementations/storage/core_platform_key_value_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/sample_micro_apps/accounts_sample.dart';
import '../support/sample_micro_apps/transfers_sample.dart';

final class _FixedAppInfo implements AppInfo {
  const _FixedAppInfo();

  @override
  String get appName => 'Fixed';

  @override
  String get version => '9.9.9';

  @override
  String get buildNumber => '1';

  @override
  AppInfoEnvironment get environment => AppInfoEnvironment.development;
}

final class _MemoryStore implements KeyValueStore {
  final Map<String, String> values = {};

  // The values micro apps wrote, without the install id Core keeps.
  Map<String, String> get microAppValues => {
    for (final MapEntry(:key, :value) in values.entries)
      if (key != 'core.install_id') key: value,
  };

  @override
  Future<Result<String?, StorageException>> read(String key) async =>
      Ok(values[key]);

  @override
  Future<Result<void, StorageException>> write(String key, String value) async {
    values[key] = value;
    return const Ok(null);
  }

  @override
  Future<Result<void, StorageException>> delete(String key) async {
    values.remove(key);
    return const Ok(null);
  }

  @override
  Future<Result<bool, StorageException>> containsKey(String key) async =>
      Ok(values.containsKey(key));
}

final class _FakeApiClient implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(PlatformFakes.install);

  group('Given a micro app example that overrides the app information and '
      'the general store without a name', () {
    testWidgets('When a micro app reads them, '
        'Then only those two capabilities are replaced, through both '
        'lookups', (tester) async {
      // Given
      final accounts = AccountsSample();
      final store = _MemoryStore();

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts]).copyWith(
          overrides: (injector) => injector
            ..registerSingleton<AppInfo>(const _FixedAppInfo())
            ..registerSingleton<KeyValueStore>(store),
        ),
      );
      await accounts.context.keyValueStore.write('accounts.last_viewed', 'a1');
      await accounts.context.secureKeyValueStore.write(
        'accounts.pin_hint',
        'x',
      );

      // Then
      expect(accounts.context.appInfo.version, '9.9.9');
      expect(
        Injector.I.get<AppInfo>(instanceName: 'accounts'),
        same(accounts.context.appInfo),
      );
      expect(store.microAppValues, {'accounts.last_viewed': 'a1'});
      expect(
        await CorePlatformKeyValueStore().read('accounts.last_viewed'),
        const Ok<String?, StorageException>(null),
      );
      expect(
        accounts.context.devicePermissions,
        isA<MicroAppDevicePermissions>().having(
          (permissions) => permissions.inner,
          'inner',
          isA<CorePlatformDevicePermissions>(),
        ),
      );
    });

    testWidgets('When a micro app writes an undeclared key, '
        'Then the custom store refuses it', (tester) async {
      // Given
      final accounts = AccountsSample();
      final store = _MemoryStore();
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts]).copyWith(
          overrides: (injector) =>
              injector.registerSingleton<KeyValueStore>(store),
        ),
      );

      // When
      final result = await accounts.context.keyValueStore.write(
        'transfers.draft',
        'x',
      );

      // Then
      expect(
        (result as Err).exception,
        const StorageException(
          type: StorageExceptionType.undeclaredKey,
          key: 'transfers.draft',
        ),
      );
      expect(store.microAppValues, isEmpty);
    });
  });

  group('Given a micro app example that overrides the API client under '
      "transfers' id", () {
    testWidgets('When both micro apps start, '
        'Then only transfers gets it, through both lookups, and a startup '
        'line names it', (tester) async {
      // Given
      final (accounts, transfers) = CoreTestHost.samples();
      final client = _FakeApiClient();
      final printed = <String>[];

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts, transfers]).copyWith(
          overrides: (injector) => injector.registerSingleton<ApiClient>(
            client,
            instanceName: 'transfers',
          ),
        ),
        printed: printed,
      );

      // Then
      expect(transfers.context.apiClient, same(client));
      expect(
        Injector.I.get<ApiClient>(instanceName: 'transfers'),
        same(client),
      );
      expect(accounts.context.apiClient, isNot(same(client)));
      expect(printed, contains('[startup] transfers overrode ApiClient'));
    });
  });

  group('Given a micro app example whose overrides name no capability or '
      'no micro app', () {
    testWidgets('When Core starts, '
        'Then each prints a warning and has no effect', (tester) async {
      // Given
      final accounts = AccountsSample();
      final client = _FakeApiClient();
      final printed = <String>[];

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts]).copyWith(
          overrides: (injector) => injector
            ..registerSingleton<String>('not a capability')
            ..registerSingleton<ApiClient>(client, instanceName: 'cards'),
        ),
        printed: printed,
      );

      // Then
      expect(
        printed,
        containsAll([
          '[startup] host WARNING override of String has no effect: '
              "only a micro app context's capabilities can be replaced",
          '[startup] host WARNING override of ApiClient under cards has no '
              'effect: no micro app has that id',
        ]),
      );
      expect(accounts.context.apiClient, isNot(same(client)));
    });
  });

  group('Given a running micro app example', () {
    testWidgets('When a micro app replaces its API client through '
        'Injector.I, Then its context holds the replacement too', (
      tester,
    ) async {
      // Given
      final accounts = AccountsSample();
      final client = _FakeApiClient();
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts]),
      );

      // When
      Injector.I.registerSingleton<ApiClient>(
        client,
        instanceName: 'accounts',
        override: true,
      );

      // Then
      expect(Injector.I.get<ApiClient>(instanceName: 'accounts'), same(client));
      expect(
        Injector.I.get<MicroAppContext>(instanceName: 'accounts')!.apiClient,
        same(client),
      );
    });

    testWidgets('When a micro app replaces its general store, '
        'Then the replacement accepts only its declared keys', (tester) async {
      // Given
      final accounts = AccountsSample();
      final store = _MemoryStore();
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [accounts]),
      );

      // When
      Injector.I.registerSingleton<KeyValueStore>(
        store,
        instanceName: 'accounts',
        override: true,
      );
      final replaced = Injector.I
          .get<MicroAppContext>(instanceName: 'accounts')!
          .keyValueStore;
      final undeclared = await replaced.write('transfers.draft', 'x');
      await replaced.write('accounts.last_viewed', 'a1');

      // Then
      expect(
        Injector.I.get<KeyValueStore>(instanceName: 'accounts'),
        same(replaced),
      );
      expect(
        (undeclared as Err).exception,
        const StorageException(
          type: StorageExceptionType.undeclaredKey,
          key: 'transfers.draft',
        ),
      );
      expect(store.values, {'accounts.last_viewed': 'a1'});
    });
  });

  group('Given the App Shell', () {
    testWidgets('When its configuration has overrides, '
        'Then Core ignores them with a warning', (tester) async {
      // Given
      final accounts = AccountsSample();
      final printed = <String>[];

      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(
          microApps: [accounts],
          hostType: CoreHostType.appShell,
        ).copyWith(
          overrides: (injector) =>
              injector.registerSingleton<AppInfo>(const _FixedAppInfo()),
        ),
        printed: printed,
      );

      // Then
      expect(
        printed,
        contains(
          '[startup] host WARNING overrides have no effect in the App Shell',
        ),
      );
      expect(accounts.context.appInfo.version, isNot('9.9.9'));
    });

    testWidgets('When a micro app overrides its API client or its context, '
        'Then nothing changes and a warning prints for each', (tester) async {
      // Given
      final accounts = AccountsSample();
      final printed = <String>[];
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(
          microApps: [accounts],
          hostType: CoreHostType.appShell,
        ),
        printed: printed,
      );
      final original = accounts.context;
      final client = _FakeApiClient();

      // When
      Injector.I
        ..registerSingleton<ApiClient>(
          client,
          instanceName: 'accounts',
          override: true,
        )
        ..registerSingleton<MicroAppContext>(
          original.copyWith(apiClient: client),
          instanceName: 'accounts',
          override: true,
        );

      // Then
      expect(
        Injector.I.get<ApiClient>(instanceName: 'accounts'),
        same(original.apiClient),
      );
      expect(
        Injector.I.get<MicroAppContext>(instanceName: 'accounts'),
        same(original),
      );
      expect(
        printed,
        containsAll([
          '[startup] host WARNING override of ApiClient under accounts has '
              'no effect in the App Shell',
          '[startup] host WARNING override of MicroAppContext under accounts '
              'has no effect in the App Shell',
        ]),
      );
    });

    testWidgets('When a micro app unregisters its API client, '
        'Then it stays and a warning prints', (tester) async {
      // Given
      final accounts = AccountsSample();
      final printed = <String>[];
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(
          microApps: [accounts],
          hostType: CoreHostType.appShell,
        ),
        printed: printed,
      );

      // When
      await Injector.I.unregister<ApiClient>(instanceName: 'accounts');

      // Then
      expect(
        Injector.I.get<ApiClient>(instanceName: 'accounts'),
        same(accounts.context.apiClient),
      );
      expect(
        printed,
        contains(
          '[startup] host WARNING unregistering ApiClient under accounts has '
          'no effect in the App Shell',
        ),
      );
    });

    testWidgets('When a micro app registers and overrides its own type, '
        'Then the override takes effect', (tester) async {
      // Given
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(
          microApps: [TransfersSample()],
          hostType: CoreHostType.appShell,
        ),
      );

      // When
      Injector.I
        ..registerSingleton<String>('first')
        ..registerSingleton<String>('second', override: true);

      // Then
      expect(Injector.I.get<String>(), 'second');
    });
  });
}
