import 'package:foundations/foundations.dart';

import '../../console/core_console.dart';
import '../../console/core_console_line.dart';

/// General store limited to the keys one micro app declared.
///
/// Built-in: Core gives each micro app its own as its
/// [MicroAppContext.keyValueStore], over the shared backing store.
///
/// Rules:
/// * A key the micro app didn't declare gives
///   [StorageExceptionType.undeclaredKey], and nothing is read or written.
/// * Keys are stored as declared, because the container guarantees they are
///   unique.
/// * Each call logs one `storage` record with the key and the outcome. A
///   value read may print, masked and shortened.
final class CoreScopedKeyValueStore implements KeyValueStore {
  /// Creates a store for one micro app.
  ///
  /// Parameters:
  /// * [backing] - The shared backing store.
  /// * [declaredKeys] - The keys the micro app declared.
  /// * [owner] - Optional micro app id that the records name; defaults to
  ///   `host`.
  /// * [console] - Optional console that receives the `storage` records;
  ///   `null` logs nothing.
  const CoreScopedKeyValueStore({
    required this.backing,
    required this.declaredKeys,
    this.owner = CoreConsoleLine.hostOwner,
    this.console,
  });

  /// Backing store that every micro app's store shares.
  final KeyValueStore backing;

  /// Keys the micro app declared; the only ones it can use.
  final Set<String> declaredKeys;

  /// Micro app id that the records name, or `host`.
  final String owner;

  /// Optional console that receives the `storage` records.
  final CoreConsole? console;

  CoreScopedStores get _stores => CoreScopedStores(
    store: 'general',
    owner: owner,
    console: console,
    declaredKeys: declaredKeys,
  );

  @override
  Future<Result<String?, StorageException>> read(String key) => _stores.run(
    'read',
    key,
    () => backing.read(key),
    describe: (value) =>
        value == null ? 'null' : CoreConsole.describeBody(value),
  );

  @override
  Future<Result<void, StorageException>> write(String key, String value) =>
      _stores.run('write', key, () => backing.write(key, value));

  @override
  Future<Result<void, StorageException>> delete(String key) =>
      _stores.run('delete', key, () => backing.delete(key));

  @override
  Future<Result<bool, StorageException>> containsKey(String key) => _stores.run(
    'containsKey',
    key,
    () => backing.containsKey(key),
    describe: (value) => '$value',
  );
}

/// Secure store limited to the keys one micro app declared.
///
/// Built-in: Core gives each micro app its own as its
/// [MicroAppContext.secureKeyValueStore], over the shared backing store.
///
/// Rules: the same as [CoreScopedKeyValueStore], except that a value read
/// never prints: the record shows `***`.
final class CoreScopedSecureKeyValueStore implements SecureKeyValueStore {
  /// Creates a secure store for one micro app.
  ///
  /// Parameters:
  /// * [backing] - The shared backing secure store.
  /// * [declaredKeys] - The keys the micro app declared.
  /// * [owner] - Optional micro app id that the records name; defaults to
  ///   `host`.
  /// * [console] - Optional console that receives the `storage` records;
  ///   `null` logs nothing.
  const CoreScopedSecureKeyValueStore({
    required this.backing,
    required this.declaredKeys,
    this.owner = CoreConsoleLine.hostOwner,
    this.console,
  });

  /// Backing secure store that every micro app's store shares.
  final SecureKeyValueStore backing;

  /// Keys the micro app declared; the only ones it can use.
  final Set<String> declaredKeys;

  /// Micro app id that the records name, or `host`.
  final String owner;

  /// Optional console that receives the `storage` records.
  final CoreConsole? console;

  CoreScopedStores get _stores => CoreScopedStores(
    store: 'secure',
    owner: owner,
    console: console,
    declaredKeys: declaredKeys,
  );

  @override
  Future<Result<String?, StorageException>> read(String key) => _stores.run(
    'read',
    key,
    () => backing.read(key),
    describe: (value) => value == null ? 'null' : '***',
  );

  @override
  Future<Result<void, StorageException>> write(String key, String value) =>
      _stores.run('write', key, () => backing.write(key, value));

  @override
  Future<Result<void, StorageException>> delete(String key) =>
      _stores.run('delete', key, () => backing.delete(key));

  @override
  Future<Result<bool, StorageException>> containsKey(String key) => _stores.run(
    'containsKey',
    key,
    () => backing.containsKey(key),
    describe: (value) => '$value',
  );
}

/// Key check and records shared by the scoped stores.
final class CoreScopedStores {
  /// Creates the shared part of one scoped store.
  ///
  /// Parameters:
  /// * [store] - `general` or `secure`, as the records print it.
  /// * [owner] - The micro app id that the records name, or `host`.
  /// * [console] - Optional console that receives the records.
  /// * [declaredKeys] - The keys the micro app declared.
  const CoreScopedStores({
    required this.store,
    required this.owner,
    required this.console,
    required this.declaredKeys,
  });

  /// Store name the records print: `general` or `secure`.
  final String store;

  /// Micro app id that the records name, or `host`.
  final String owner;

  /// Optional console that receives the records.
  final CoreConsole? console;

  /// Keys the micro app declared.
  final Set<String> declaredKeys;

  /// Runs [call] when [key] is declared, logs one record, and returns the
  /// outcome.
  ///
  /// Parameters:
  /// * [operation] - `read`, `write`, `delete`, or `containsKey`.
  /// * [key] - The key the call uses.
  /// * [call] - The backing store's call.
  /// * [describe] - Optional function that describes a successful value;
  ///   defaults to `ok`, for calls that return no value.
  ///
  /// Returns the `undeclaredKey` exception, without calling [call], for an
  /// undeclared key.
  Future<Result<T, StorageException>> run<T>(
    String operation,
    String key,
    Future<Result<T, StorageException>> Function() call, {
    String Function(T value)? describe,
  }) async {
    final result = check<T>(declaredKeys, key) ?? await call();
    final outcome = switch (result) {
      Ok(:final value) => describe?.call(value) ?? 'ok',
      Err(:final exception) => exception.type.name,
    };
    final isRead = operation == 'read' || operation == 'containsKey';
    console?.emit(
      CoreConsoleLine(
        tag: CoreConsoleTag.storage,
        owner: owner,
        direction: isRead
            ? CoreConsoleDirection.received
            : CoreConsoleDirection.sent,
        details: '$store $operation $key -> $outcome',
      ),
    );
    return result;
  }

  /// Returns the `undeclaredKey` exception when [key] isn't declared, or `null`
  /// when the store may use it.
  ///
  /// Parameters:
  /// * [declaredKeys] - The keys the micro app declared.
  /// * [key] - The key a call uses.
  static Err<T, StorageException>? check<T>(
    Set<String> declaredKeys,
    String key,
  ) => declaredKeys.contains(key)
      ? null
      : Err(
          StorageException(type: StorageExceptionType.undeclaredKey, key: key),
        );
}
