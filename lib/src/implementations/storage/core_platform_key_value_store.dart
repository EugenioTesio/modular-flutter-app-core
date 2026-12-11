import 'package:foundations/foundations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core_storage_exception_mapper.dart';

/// General store on the platform's key-value storage, through
/// [SharedPreferencesAsync], which keeps no cache to go stale.
///
/// Built-in: Core uses it as the backing store of every micro app's
/// [MicroAppContext.keyValueStore], unless the host replaces it.
final class CorePlatformKeyValueStore implements KeyValueStore {
  /// Creates the platform's general store.
  CorePlatformKeyValueStore() : _preferences = SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<Result<String?, StorageException>> read(String key) =>
      CoreStorageExceptionMapper.guard(
        StorageExceptionType.unreadable,
        key,
        () => _preferences.getString(key),
      );

  @override
  Future<Result<void, StorageException>> write(String key, String value) =>
      CoreStorageExceptionMapper.guard(
        StorageExceptionType.unwritable,
        key,
        () => _preferences.setString(key, value),
      );

  @override
  Future<Result<void, StorageException>> delete(String key) =>
      CoreStorageExceptionMapper.guard(
        StorageExceptionType.undeletable,
        key,
        () => _preferences.remove(key),
      );

  @override
  Future<Result<bool, StorageException>> containsKey(String key) =>
      CoreStorageExceptionMapper.guard(
        StorageExceptionType.unreadable,
        key,
        () => _preferences.containsKey(key),
      );
}
