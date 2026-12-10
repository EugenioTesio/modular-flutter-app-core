import 'package:flutter/services.dart';
import 'package:foundations/foundations.dart';

/// Mapping of platform storage errors onto Foundations' [StorageException].
abstract final class CoreStorageExceptionMapper {
  /// Returns the exception for an error thrown by a platform store.
  ///
  /// Parameters:
  /// * [error] - What the plugin threw.
  /// * [operation] - The operation's own exception type, such as
  ///   [StorageExceptionType.unreadable].
  /// * [key] - The key the operation used.
  ///
  /// A missing plugin or an unsupported platform gives
  /// [StorageExceptionType.unavailable]; anything else gives [operation].
  static StorageException of(
    Object error,
    StorageExceptionType operation,
    String key,
  ) => StorageException(
    type: error is MissingPluginException || error is UnsupportedError
        ? StorageExceptionType.unavailable
        : operation,
    key: key,
  );

  /// Runs a platform call, and returns its value or the mapped exception.
  ///
  /// Parameters:
  /// * [operation] - The operation's own exception type.
  /// * [key] - The key the operation uses.
  /// * [body] - The platform call.
  static Future<Result<T, StorageException>> guard<T>(
    StorageExceptionType operation,
    String key,
    Future<T> Function() body,
  ) async {
    try {
      return Ok(await body());
    } on Object catch (error) {
      return Err(of(error, operation, key));
    }
  }
}
