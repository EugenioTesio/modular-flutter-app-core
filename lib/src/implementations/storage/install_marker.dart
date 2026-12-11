import 'dart:math';

import 'package:foundations/foundations.dart';

import '../../bootstrap/core_stored_keys.dart';

/// Check that wipes the secure store after a reinstall or a restore onto
/// another device.
///
/// Use this only inside Core: startup runs [check] in step 5, before any
/// micro app initializes, and so before the auth micro app restores the
/// session.
///
/// Rules:
/// * Core keeps the same install id under `core.install_id` in the general
///   store and in the secure store.
/// * When the ids match, nothing happens.
/// * When the general id is missing, the ids differ, or the secure store
///   can't be read, every secure value is deleted and a new id is written to
///   both stores.
/// * When both stores fail, [check] reports it and startup goes on; the
///   micro apps' stores then answer with their own exceptions.
final class CoreInstallMarker {
  /// Creates the marker over Core's two stores.
  ///
  /// Parameters:
  /// * [general] - The general store.
  /// * [secure] - The secure store.
  /// * [deleteAllSecure] - Deletes every value in [secure].
  /// * [newId] - Optional source of new ids; defaults to 16 random bytes in
  ///   hexadecimal.
  CoreInstallMarker({
    required this.general,
    required this.secure,
    required this.deleteAllSecure,
    String Function()? newId,
  }) : newId = newId ?? randomId;

  /// The general store.
  final KeyValueStore general;

  /// The secure store.
  final KeyValueStore secure;

  /// Function that deletes every value in [secure].
  final Future<Result<void, StorageException>> Function() deleteAllSecure;

  /// Source of new install ids.
  final String Function() newId;

  /// Compares the two install ids, and wipes the secure store when they
  /// don't match.
  ///
  /// Returns [CoreInstallCheck.kept] after a normal restart,
  /// [CoreInstallCheck.wiped] after a wipe, or [CoreInstallCheck.failed]
  /// when the stores couldn't be read or written. Never throws.
  Future<CoreInstallCheck> check() async {
    final generalId = switch (await general.read(CoreStoredKeys.installId)) {
      Ok(:final value) => value,
      Err() => null,
    };
    final secureRead = await secure.read(CoreStoredKeys.installId);
    final secureId = switch (secureRead) {
      Ok(:final value) => value,
      Err() => null,
    };
    if (generalId != null && secureRead is Ok && generalId == secureId) {
      return CoreInstallCheck.kept;
    }
    await deleteAllSecure();
    final id = newId();
    final wroteGeneral = await general.write(CoreStoredKeys.installId, id);
    final wroteSecure = await secure.write(CoreStoredKeys.installId, id);
    return wroteGeneral is Err && wroteSecure is Err
        ? CoreInstallCheck.failed
        : CoreInstallCheck.wiped;
  }

  /// Returns 16 random bytes in hexadecimal.
  static String randomId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }
}

/// Outcome of [CoreInstallMarker.check].
enum CoreInstallCheck {
  /// The ids matched, and nothing was deleted.
  kept,

  /// The secure store was wiped, and a new id was written.
  wiped,

  /// The stores couldn't be read or written.
  failed,
}
