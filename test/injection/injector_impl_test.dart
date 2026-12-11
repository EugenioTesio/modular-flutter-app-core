// Feature: InjectorImpl follows Foundations' injector contract, guards a
// micro app's context types by host type, keeps both lookups agreeing in an
// example, scopes the stores registered under a micro app's id, keeps
// contexts through reset, and locks Core's own services.
import 'package:core/core.dart';
import 'package:core/src/implementations/storage/core_scoped_key_value_store.dart';
import 'package:core/src/injection/injector_impl.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Communication implements InterModuleCommunication {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _ApiClient implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Analytics implements Analytics {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _CrashReporter implements CrashReporter {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Logger implements AppLogger {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Flags implements FeatureFlags {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Store implements KeyValueStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _SecureStore implements SecureKeyValueStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Navigator implements AppNavigator {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Session implements SessionContext {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Permissions implements DevicePermissions {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _AppInfo implements AppInfo {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _keys = {'accounts.last_viewed'};

MicroAppContext _context() => MicroAppContext(
  communication: _Communication(),
  apiClient: _ApiClient(),
  analytics: _Analytics(),
  crashReporter: _CrashReporter(),
  logger: _Logger(),
  featureFlags: _Flags(),
  keyValueStore: _Store(),
  secureKeyValueStore: _SecureStore(),
  navigator: _Navigator(),
  session: _Session(),
  devicePermissions: _Permissions(),
  appInfo: _AppInfo(),
);

/// Returns an injector for [hostType] where accounts' context is registered,
/// and the warnings it printed.
(InjectorImpl, MicroAppContext, List<String>) _injectorWithAccounts(
  CoreHostType hostType,
) {
  final warnings = <String>[];
  final injector = InjectorImpl(
    hostType: hostType,
    storedKeysByMicroApp: const {'accounts': _keys},
    onWarning: warnings.add,
  );
  _context().registerIn(injector, instanceName: 'accounts');
  final registered = injector.get<MicroAppContext>(instanceName: 'accounts')!;
  return (injector, registered, warnings);
}

void main() {
  group('Given an injector where the container registered accounts', () {
    test('When the context is read, '
        'Then its stores accept only the declared keys, through both '
        'lookups', () {
      // Given
      final (injector, context, _) = _injectorWithAccounts(
        CoreHostType.example,
      );

      // When
      final store = context.keyValueStore;
      final secureStore = context.secureKeyValueStore;

      // Then
      expect(
        store,
        isA<CoreScopedKeyValueStore>().having(
          (s) => s.declaredKeys,
          'declaredKeys',
          _keys,
        ),
      );
      expect(secureStore, isA<CoreScopedSecureKeyValueStore>());
      expect(
        injector.get<KeyValueStore>(instanceName: 'accounts'),
        same(store),
      );
      expect(
        injector.get<SecureKeyValueStore>(instanceName: 'accounts'),
        same(secureStore),
      );
    });

    test('When the injector lists its registrations, '
        'Then it names the context and its 12 capabilities under the id', () {
      // Given
      final (injector, _, _) = _injectorWithAccounts(CoreHostType.example);

      // When
      final registrations = injector.registrations;

      // Then
      expect(registrations, {
        (MicroAppContext, 'accounts'),
        for (final type in InjectorImpl.capabilityTypes) (type, 'accounts'),
      });
    });
  });

  group('Given an example injector', () {
    test('When the whole context is replaced, '
        'Then each capability follows it', () {
      // Given
      final (injector, _, warnings) = _injectorWithAccounts(
        CoreHostType.example,
      );
      final replacement = _context();

      // When
      final registered = injector.registerSingleton<MicroAppContext>(
        replacement,
        instanceName: 'accounts',
        override: true,
      );

      // Then
      expect(
        injector.get<MicroAppContext>(instanceName: 'accounts'),
        same(registered),
      );
      expect(
        injector.get<ApiClient>(instanceName: 'accounts'),
        same(replacement.apiClient),
      );
      expect(
        injector.get<KeyValueStore>(instanceName: 'accounts'),
        same(registered.keyValueStore),
      );
      expect(registered.keyValueStore, isA<CoreScopedKeyValueStore>());
      expect(warnings, isEmpty);
    });

    test('When a capability is replaced with a lazy singleton, '
        'Then nothing changes and a warning prints', () {
      // Given
      final (injector, context, warnings) = _injectorWithAccounts(
        CoreHostType.example,
      );

      // When
      injector.registerLazySingleton<ApiClient>(
        _ApiClient.new,
        instanceName: 'accounts',
        override: true,
      );

      // Then
      expect(
        injector.get<ApiClient>(instanceName: 'accounts'),
        same(context.apiClient),
      );
      expect(warnings, [
        'override of ApiClient under accounts has no effect: '
            'replace it with registerSingleton',
      ]);
    });

    test('When a capability is unregistered, '
        'Then it is gone and the context keeps its field', () async {
      // Given
      final (injector, context, _) = _injectorWithAccounts(
        CoreHostType.example,
      );

      // When
      await injector.unregister<ApiClient>(instanceName: 'accounts');

      // Then
      expect(injector.get<ApiClient>(instanceName: 'accounts'), isNull);
      expect(
        injector.get<MicroAppContext>(instanceName: 'accounts'),
        same(context),
      );
    });
  });

  group('Given an App Shell injector', () {
    test('When a capability is unregistered by its instance alone, '
        'Then it stays and a warning prints', () async {
      // Given
      final (injector, context, warnings) = _injectorWithAccounts(
        CoreHostType.appShell,
      );

      // When
      await injector.unregister<ApiClient>(instance: context.apiClient);

      // Then
      expect(
        injector.get<ApiClient>(instanceName: 'accounts'),
        same(context.apiClient),
      );
      expect(warnings, [
        'unregistering ApiClient under accounts has no effect in the App Shell',
      ]);
    });

    test('When a capability type is overridden under a name that is no '
        "micro app's id, Then the override takes effect", () {
      // Given
      final (injector, _, warnings) = _injectorWithAccounts(
        CoreHostType.appShell,
      );
      final first = _ApiClient();
      final second = _ApiClient();
      injector.registerSingleton<ApiClient>(first, instanceName: 'other');

      // When
      injector.registerSingleton<ApiClient>(
        second,
        instanceName: 'other',
        override: true,
      );

      // Then
      expect(injector.get<ApiClient>(instanceName: 'other'), same(second));
      expect(warnings, isEmpty);
    });

    test('When the injector is closed, '
        'Then every registration is gone, contexts included', () async {
      // Given
      final (injector, _, _) = _injectorWithAccounts(CoreHostType.appShell);
      injector.registerSingleton<String>('own');

      // When
      await injector.close();

      // Then
      expect(injector.get<MicroAppContext>(instanceName: 'accounts'), isNull);
      expect(injector.get<String>(), isNull);
      expect(injector.registrations, isEmpty);
    });
  });

  group('Given an injector with nothing registered', () {
    test('When a missing type is read, or its creation throws, '
        'Then get returns null', () {
      // Given
      final injector = InjectorImpl(
        hostType: CoreHostType.example,
        storedKeysByMicroApp: const {},
        onWarning: (_) {},
      )..registerFactory<int>(() => throw StateError('broken'));

      // When
      final missing = injector.get<String>();
      final broken = injector.get<int>();

      // Then
      expect(missing, isNull);
      expect(broken, isNull);
    });
  });

  for (final hostType in CoreHostType.values) {
    group('Given a ${hostType.name} injector with a core service', () {
      late List<String> warnings;
      late InjectorImpl injector;
      late _CoreService service;

      setUp(() {
        warnings = [];
        injector = InjectorImpl(
          hostType: hostType,
          storedKeysByMicroApp: const {},
          onWarning: warnings.add,
        );
        service = _CoreService();
        injector.registerCoreService(service);
      });

      test('When it is read without a name, Then it is the service', () {
        // When
        final found = injector.get<_CoreService>();

        // Then
        expect(found, same(service));
      });

      test('When the injector is reset, Then the service stays', () async {
        // Given
        injector.registerSingleton<String>('own');

        // When
        await injector.reset();

        // Then
        expect(injector.get<String>(), isNull);
        expect(injector.get<_CoreService>(), same(service));
      });

      test('When it is overridden or unregistered, '
          'Then nothing changes and each call warns', () async {
        // When
        injector.registerSingleton<_CoreService>(
          _CoreService(),
          override: true,
        );
        await injector.unregister<_CoreService>();

        // Then
        expect(injector.get<_CoreService>(), same(service));
        expect(warnings, [
          'override of _CoreService has no effect: it belongs to Core',
          'unregistering _CoreService has no effect: it belongs to Core',
        ]);
      });

      test('When Core registers it again, Then the new one replaces it', () {
        // Given
        final next = _CoreService();

        // When
        injector.registerCoreService(next);

        // Then
        expect(injector.get<_CoreService>(), same(next));
        expect(warnings, isEmpty);
      });
    });
  }
}

/// Stand-in for one of Core's unexported service types.
final class _CoreService {}
