// Feature: Core wipes the secure store after a reinstall or a restore onto
// another device, before any micro app initializes, so a reinstalled app
// starts signed out.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/platform_fakes.dart';
import '../../support/sample_micro_apps/accounts_sample.dart';

const _installId = 'core.install_id';
const _pinHint = 'accounts.pin_hint';

/// Accounts sample that reads its secure value in `initialize`, as the auth
/// micro app restores the session.
final class _RestoringAccounts extends AccountsSample {
  Result<String?, StorageException>? readInInitialize;

  @override
  Future<void> initialize() async {
    await super.initialize();
    readInInitialize = await context.secureKeyValueStore.read(_pinHint);
  }
}

Future<({_RestoringAccounts accounts, List<String> records})> _start(
  WidgetTester tester,
) async {
  final accounts = _RestoringAccounts();
  final records = <String>[];
  await CoreTestHost.start(
    tester,
    CoreTestHost.configuration(microApps: [accounts]),
    printed: records,
  );
  return (accounts: accounts, records: records);
}

Iterable<String> _storageLines(List<String> records) =>
    records.where((record) => record.startsWith('[storage] host'));

void main() {
  group('Given matching install ids in both stores', () {
    testWidgets('When the app restarts, Then nothing is deleted', (
      tester,
    ) async {
      // Given
      final fakes = PlatformFakes.install(
        generalValues: {_installId: 'id-1'},
        secureValues: {_installId: 'id-1', _pinHint: 'hint'},
      );

      // When
      final started = await _start(tester);

      // Then
      expect(fakes.secureValues, {_installId: 'id-1', _pinHint: 'hint'});
      expect(
        started.accounts.readInInitialize,
        const Ok<String?, StorageException>('hint'),
      );
      expect(_storageLines(started.records), isEmpty);
    });
  });

  for (final (name, general, secure) in [
    ('the general id is missing', <String, Object>{}, {_installId: 'id-1'}),
    (
      'the ids differ',
      <String, Object>{_installId: 'id-2'},
      {_installId: 'id-1'},
    ),
  ]) {
    group('Given a secure value from before, where $name', () {
      testWidgets('When the app starts, Then every secure value is deleted '
          'before micro apps initialize, and a new id goes to both stores', (
        tester,
      ) async {
        // Given
        final fakes = PlatformFakes.install(
          generalValues: general,
          secureValues: {...secure, _pinHint: 'hint'},
        );

        // When
        final started = await _start(tester);

        // Then
        final newId = fakes.secureValues[_installId];
        expect(fakes.secureValues.keys, [_installId]);
        expect(newId, isNot(anyOf('id-1', 'id-2')));
        expect((await fakes.generalValues())[_installId], newId);
        expect(
          started.accounts.readInInitialize,
          const Ok<String?, StorageException>(null),
        );
        expect(_storageLines(started.records), [
          '[storage] host sent secure wiped after install',
        ]);
      });
    });
  }

  group('Given a secure store that cannot be read', () {
    testWidgets('When the app starts, Then Core treats it as a reinstall, '
        'and writes a new id to the general store', (tester) async {
      // Given
      final fakes = PlatformFakes.install(generalValues: {_installId: 'id-1'})
        ..throwing.add(PlatformFakeTarget.secureStore);

      // When
      final started = await _start(tester);

      // Then
      expect((await fakes.generalValues())[_installId], isNot('id-1'));
      expect(_storageLines(started.records), [
        '[storage] host sent secure wiped after install',
      ]);
    });
  });

  group('Given both stores failing', () {
    testWidgets('When the app starts, Then a warning prints, startup goes '
        "on, and the micro apps' stores answer with their exception", (
      tester,
    ) async {
      // Given
      PlatformFakes.install().throwing.addAll([
        PlatformFakeTarget.generalStore,
        PlatformFakeTarget.secureStore,
      ]);

      // When
      final started = await _start(tester);

      // Then
      expect(find.text('Home'), findsOneWidget);
      expect(_storageLines(started.records), [
        '[storage] host WARNING install check failed: the stores are '
            'unavailable',
      ]);
      expect(
        started.accounts.readInInitialize,
        isA<Err<String?, StorageException>>(),
      );
    });
  });
}
