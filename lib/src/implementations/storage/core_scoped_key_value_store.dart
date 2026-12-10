import 'package:foundations/foundations.dart';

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
final class CoreScopedKeyValueStore implements KeyValueStore {
  /// Creates a store for one micro app.
  ///
  /// Parameters:
  /// * [backing] - The shared backing store.
  /// * [declaredKeys] - The keys the micro app declared.
  const CoreScopedKeyValueStore({
    required this.backing,
    required this.declaredKeys,
  });

  /// Backing store that every micro app's store shares.
  final KeyValueStore backing;

  /// Keys the micro app declared; the only ones it can use.
  final Set<String> declaredKeys;

  @override
  Future<Result<String?, StorageException>> read(String key) async =>
      CoreScopedStores.check(declaredKeys, key) ?? await backing.read(key);

  @override
  Future<Result<void, StorageException>> write(
    String key,
    String value,
  ) async =>
      CoreScopedStores.check(declaredKeys, key) ??
      await backing.write(key, value);

  @override
  Future<Result<void, StorageException>> delete(String key) async =>
      CoreScopedStores.check(declaredKeys, key) ?? await backing.delete(key);

  @override
  Future<Result<bool, StorageException>> containsKey(String key) async =>
      CoreScopedStores.check(declaredKeys, key) ??
      await backing.containsKey(key);
}

/// Secure store limited to the keys one micro app declared.
///
/// Built-in: Core gives each micro app its own as its
/// [MicroAppContext.secureKeyValueStore], over the shared backing store.
///
/// Rules: the same as [CoreScopedKeyValueStore].
final class CoreScopedSecureKeyValueStore implements SecureKeyValueStore {
  /// Creates a secure store for one micro app.
  ///
  /// Parameters:
  /// * [backing] - The shared backing secure store.
  /// * [declaredKeys] - The keys the micro app declared.
  const CoreScopedSecureKeyValueStore({
    required this.backing,
    required this.declaredKeys,
  });

  /// Backing secure store that every micro app's store shares.
  final SecureKeyValueStore backing;

  /// Keys the micro app declared; the only ones it can use.
  final Set<String> declaredKeys;

  @override
  Future<Result<String?, StorageException>> read(String key) async =>
      CoreScopedStores.check(declaredKeys, key) ?? await backing.read(key);

  @override
  Future<Result<void, StorageException>> write(
    String key,
    String value,
  ) async =>
      CoreScopedStores.check(declaredKeys, key) ??
      await backing.write(key, value);

  @override
  Future<Result<void, StorageException>> delete(String key) async =>
      CoreScopedStores.check(declaredKeys, key) ?? await backing.delete(key);

  @override
  Future<Result<bool, StorageException>> containsKey(String key) async =>
      CoreScopedStores.check(declaredKeys, key) ??
      await backing.containsKey(key);
}

/// Key checks shared by the scoped stores.
abstract final class CoreScopedStores {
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
