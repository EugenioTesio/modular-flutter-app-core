import 'package:core_kit/core_kit.dart';

/// In-memory [SecureKeyValueStore] for core_kit's tests.
///
/// Core exports no in-memory store, so the test host registers two of these
/// through `CoreConfiguration.overrides`: one as the general
/// [KeyValueStore], and one as the [SecureKeyValueStore].
final class CoreKitTestStore implements SecureKeyValueStore {
  /// Creates an empty store.
  CoreKitTestStore();

  /// Values the store holds, by key.
  final Map<String, String> values = {};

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
