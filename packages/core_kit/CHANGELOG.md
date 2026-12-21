# Changelog

All notable changes to core_kit. The package follows
[semantic versioning](https://semver.org): below 1.0.0, a breaking change
bumps the minor version. Releases are git tags `core_kit-vX.Y.Z` of Core's
repository.

Each entry has the same sections, even when one is empty, and states the Core
and auth micro app versions it builds on.

## 0.1.0 - Unreleased

The first release. **Builds on** Core **0.4.0**, the one in the same commit,
and the auth micro app **0.1.0**, pinned by the git tag `v0.1.0` of
[`modular-flutter-app-auth-microapp`](https://github.com/EugenioTesio/modular-flutter-app-auth-microapp).

### Added

- `CoreConfiguration.withAuth()`, which adds the auth micro app, its session
  stream, its sign-in path, and its API call interceptor to a host's
  configuration, and ends an expired session each time the app returns to the
  foreground.
- `CoreKitAuthConflictException` and `CoreKitAuthConflictType`, for a
  configuration that already has part of that wiring.
- One import for a host: the library re-exports Core and the auth micro app.

### Changed

None.

### Deprecated

None.

### Removed

None.

### Breaking

None.
