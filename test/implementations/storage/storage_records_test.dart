// Feature: Each store operation logs one `storage` record with the store,
// the key, and the outcome, and a secure value never prints (FR-027).
import 'package:core/core.dart';
import 'package:core/src/console/core_console.dart';
import 'package:core/src/implementations/storage/core_platform_key_value_store.dart';
import 'package:core/src/implementations/storage/core_platform_secure_key_value_store.dart';
import 'package:core/src/implementations/storage/core_scoped_key_value_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/platform_fakes.dart';

const _declared = {'accounts.last_viewed', 'accounts.pin_hint'};

void main() {
  late List<String> records;
  late CoreScopedKeyValueStore general;
  late CoreScopedSecureKeyValueStore secure;

  setUp(() {
    PlatformFakes.install();
    records = [];
    final console = CoreConsole(
      environment: AppInfoEnvironment.development,
      sink: records.add,
    );
    general = CoreScopedKeyValueStore(
      backing: CorePlatformKeyValueStore(),
      declaredKeys: _declared,
      owner: 'accounts',
      console: console,
    );
    secure = CoreScopedSecureKeyValueStore(
      backing: CorePlatformSecureKeyValueStore(),
      declaredKeys: _declared,
      owner: 'accounts',
      console: console,
    );
  });

  group("Given a micro app's general store", () {
    test('When it writes, reads, checks, and deletes a key, '
        'Then each operation logs one record with its outcome', () async {
      // When
      await general.write('accounts.last_viewed', 'a1');
      await general.read('accounts.last_viewed');
      await general.containsKey('accounts.last_viewed');
      await general.delete('accounts.last_viewed');
      await general.read('accounts.last_viewed');

      // Then
      expect(records, [
        '[storage] accounts sent general write accounts.last_viewed -> ok',
        '[storage] accounts received general read accounts.last_viewed -> a1',
        '[storage] accounts received general containsKey '
            'accounts.last_viewed -> true',
        '[storage] accounts sent general delete accounts.last_viewed -> ok',
        '[storage] accounts received general read accounts.last_viewed '
            '-> null',
      ]);
    });

    test('When it uses an undeclared key, '
        'Then the record shows undeclaredKey', () async {
      // When
      await general.write('transfers.draft', 'x');

      // Then
      expect(
        records.single,
        endsWith('write transfers.draft -> undeclaredKey'),
      );
    });
  });

  group("Given a micro app's secure store", () {
    test('When it writes and reads a value, '
        'Then the value never prints', () async {
      // When
      await secure.write('accounts.pin_hint', 'birthday');
      await secure.read('accounts.pin_hint');

      // Then
      expect(records, [
        '[storage] accounts sent secure write accounts.pin_hint -> ok',
        '[storage] accounts received secure read accounts.pin_hint -> ***',
      ]);
      expect(records.join('\n'), isNot(contains('birthday')));
    });
  });
}
