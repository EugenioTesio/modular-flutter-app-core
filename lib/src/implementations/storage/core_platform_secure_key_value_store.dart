import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:foundations/foundations.dart';

import 'core_storage_exception_mapper.dart';

/// Secure store on the platform's keychain or keystore, through
/// [FlutterSecureStorage].
///
/// Built-in: Core uses it as the backing store of every micro app's
/// [MicroAppContext.secureKeyValueStore], unless the host replaces it.
///
/// Rules:
/// * On iOS, items use `first_unlock_this_device`, so they never move to
///   another device.
/// * On Android, `resetOnError` clears a store that a backup restored and
///   that can't be decrypted, instead of failing.
final class CorePlatformSecureKeyValueStore implements SecureKeyValueStore {
  /// Creates the platform's secure store.
  CorePlatformSecureKeyValueStore()
    : _storage = const FlutterSecureStorage(
        iOptions: IOSOptions(
          accessibility: KeychainAccessibility.first_unlock_this_device,
        ),
        aOptions: AndroidOptions(),
      );

  final FlutterSecureStorage _storage;

  @override
  Future<Result<String?, StorageException>> read(String key) =>
      CoreStorageExceptionMapper.guard(
        StorageExceptionType.unreadable,
        key,
        () => _storage.read(key: key),
      );

  @override
  Future<Result<void, StorageException>> write(String key, String value) =>
      CoreStorageExceptionMapper.guard(
        StorageExceptionType.unwritable,
        key,
        () => _storage.write(key: key, value: value),
      );

  @override
  Future<Result<void, StorageException>> delete(String key) =>
      CoreStorageExceptionMapper.guard(
        StorageExceptionType.undeletable,
        key,
        () => _storage.delete(key: key),
      );

  @override
  Future<Result<bool, StorageException>> containsKey(String key) =>
      CoreStorageExceptionMapper.guard(
        StorageExceptionType.unreadable,
        key,
        () => _storage.containsKey(key: key),
      );

  /// Deletes every secure value of the app.
  ///
  /// Returns `Ok`, or `Err` with [StorageExceptionType.undeletable] or
  /// [StorageExceptionType.unavailable], naming the key `*`.
  Future<Result<void, StorageException>> deleteAll() =>
      CoreStorageExceptionMapper.guard(
        StorageExceptionType.undeletable,
        '*',
        _storage.deleteAll,
      );
}
