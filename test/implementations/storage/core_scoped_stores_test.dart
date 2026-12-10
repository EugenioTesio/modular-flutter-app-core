// Feature: Each micro app's stores accept only its declared keys, persist on
// the platform, and map exceptions onto Foundations' types (FR-009, FR-010,
// FR-059; US6 scenarios 1–3; SC-011).
import 'package:core/core.dart';
import 'package:core/src/bootstrap/core_stored_keys.dart';
import 'package:core/src/implementations/inter_module/core_inter_module_facade.dart';
import 'package:core/src/implementations/inter_module/core_inter_module_registry.dart';
import 'package:core/src/implementations/storage/core_platform_key_value_store.dart';
import 'package:core/src/implementations/storage/core_platform_secure_key_value_store.dart';
import 'package:core/src/implementations/storage/core_scoped_key_value_store.dart';
import 'package:core/src/injection/injector_impl.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/platform_fakes.dart';

const _declared = {'accounts.last_viewed', 'accounts.pin_hint'};

void main() {
  late PlatformFakes fakes;

  setUp(() => fakes = PlatformFakes.install());

  group('Given a micro app that declared two keys', () {
    test('When it writes and reads a declared key in each store, '
        'Then both values come back', () async {
      // Given
      final general = CoreScopedKeyValueStore(
        backing: CorePlatformKeyValueStore(),
        declaredKeys: _declared,
      );
      final secure = CoreScopedSecureKeyValueStore(
        backing: CorePlatformSecureKeyValueStore(),
        declaredKeys: _declared,
      );

      // When
      await general.write('accounts.last_viewed', 'a1');
      await secure.write('accounts.pin_hint', 'birthday');

      // Then
      expect(
        await general.read('accounts.last_viewed'),
        const Ok<String?, StorageException>('a1'),
      );
      expect(
        await secure.read('accounts.pin_hint'),
        const Ok<String?, StorageException>('birthday'),
      );
      expect(
        await general.containsKey('accounts.last_viewed'),
        const Ok<bool, StorageException>(true),
      );
    });

    test(
      'When it uses an undeclared key, '
      'Then every operation gives undeclaredKey and nothing is stored',
      () async {
        // Given
        final general = CoreScopedKeyValueStore(
          backing: CorePlatformKeyValueStore(),
          declaredKeys: _declared,
        );
        final secure = CoreScopedSecureKeyValueStore(
          backing: CorePlatformSecureKeyValueStore(),
          declaredKeys: _declared,
        );
        const exception = StorageException(
          type: StorageExceptionType.undeclaredKey,
          key: 'transfers.draft',
        );

        // When
        final results = [
          await general.write('transfers.draft', 'x'),
          await general.read('transfers.draft'),
          await general.delete('transfers.draft'),
          await general.containsKey('transfers.draft'),
          await secure.write('transfers.draft', 'x'),
          await secure.read('transfers.draft'),
        ];

        // Then
        for (final result in results) {
          expect((result as Err).exception, exception);
        }
        expect(await fakes.generalValues(), isEmpty);
        expect(fakes.secureValues, isEmpty);
      },
    );

    test('When a value is written, '
        'Then a new store over the same platform reads it back', () async {
      // Given
      await CoreScopedKeyValueStore(
        backing: CorePlatformKeyValueStore(),
        declaredKeys: _declared,
      ).write('accounts.last_viewed', 'a2');

      // When
      final read = await CoreScopedKeyValueStore(
        backing: CorePlatformKeyValueStore(),
        declaredKeys: _declared,
      ).read('accounts.last_viewed');

      // Then
      expect(read, const Ok<String?, StorageException>('a2'));
    });
  });

  group('Given platform stores that fail', () {
    test('When the general store fails, '
        'Then each operation gives its own exception type', () async {
      // Given
      fakes.throwing.add(PlatformFakeTarget.generalStore);
      final store = CorePlatformKeyValueStore();

      // When
      final read = await store.read('k');
      final write = await store.write('k', 'v');
      final delete = await store.delete('k');

      // Then
      expect(
        (read as Err).exception,
        const StorageException(type: StorageExceptionType.unreadable, key: 'k'),
      );
      expect(
        (write as Err).exception,
        const StorageException(type: StorageExceptionType.unwritable, key: 'k'),
      );
      expect(
        (delete as Err).exception,
        const StorageException(
          type: StorageExceptionType.undeletable,
          key: 'k',
        ),
      );
    });

    test('When the secure store fails, '
        'Then reads give unreadable and writes give unwritable', () async {
      // Given
      fakes.throwing.add(PlatformFakeTarget.secureStore);
      final store = CorePlatformSecureKeyValueStore();

      // When
      final read = await store.read('k');
      final write = await store.write('k', 'v');

      // Then
      expect(
        (read as Err).exception,
        const StorageException(type: StorageExceptionType.unreadable, key: 'k'),
      );
      expect(
        (write as Err).exception,
        const StorageException(type: StorageExceptionType.unwritable, key: 'k'),
      );
    });
  });

  group("Given Core's keys declared as the host's", () {
    for (final key in CoreStoredKeys.all) {
      test('When a micro app claims $key, '
          "Then the container's check stops startup", () async {
        // Given
        final instance = Injector.init(
          InjectorImpl(
            hostType: CoreHostType.appShell,
            storedKeysByMicroApp: {
              'claimer': {key},
            },
            onWarning: (_) {},
          )..registerCoreService(CoreInterModuleRegistry()),
        );
        addTearDown(instance.dispose);
        final container = ModularAppContainer(
          microApps: [_KeyClaimer(key)],
          host: const ModularAppHost(storedKeys: CoreStoredKeys.all),
        );

        // When
        final startup = container.bootstrap(
          communication: CoreInterModuleFacade(),
          contextFor: (_) => throw StateError('no context is built'),
        );

        // Then
        await expectLater(
          startup,
          throwsA(
            isA<ModularAppStartupException>().having(
              (e) => e.type,
              'type',
              ModularAppStartupExceptionType.duplicateStoredKey,
            ),
          ),
        );
      });
    }
  });
}

final class _KeyClaimer implements MicroApp {
  const _KeyClaimer(this.key);

  final String key;

  @override
  String get id => 'claimer';

  @override
  Set<String> get storedKeys => {key};

  @override
  Future<void> initialize() async {}

  @override
  List<MicroAppRouteNode> get routes => const [];

  @override
  List<LocalizationsDelegate<Object?>> get localizationsDelegates => const [];

  @override
  List<DataEndpointProvider> get dataEndpoints => const [];

  @override
  List<WidgetEndpointProvider> get widgetEndpoints => const [];

  @override
  Future<void> dispose() async {}
}
