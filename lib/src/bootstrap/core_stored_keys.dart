/// Keys that Core stores for itself, declared as the host's so that no micro
/// app can claim them.
abstract final class CoreStoredKeys {
  /// Key of the install id, in the general and the secure store.
  static const installId = 'core.install_id';

  /// Every key Core declares.
  static const all = {installId};
}
