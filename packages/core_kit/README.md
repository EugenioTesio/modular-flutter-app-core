# core_kit

Core, with the auth micro app wired into a host's configuration in one call.

A host that needs sign-in depends on this package in place of Core, and calls
`.withAuth()` on its configuration. A host without sign-in keeps depending on
Core.

It lives in Core's repository, under `packages/core_kit/`, and is released
with git tags `core_kit-vX.Y.Z`.

## What it owns

- **`.withAuth()`**, an extension on Core's `CoreConfiguration` that creates
  the auth micro app and connects it to Core.
- **The foreground check.** A widget around every route asks the auth micro
  app, each time the app returns to the foreground, whether the session has
  expired.
- **One import.** `package:core_kit/core_kit.dart` re-exports Core, and with it
  Foundations, and the auth micro app, all unchanged.

The auth micro app owns the rest: the sign-in screen, the session, the tokens,
and its backend.

## Adding sign-in to a host

Replace the host's `core` dependency with this one:

```yaml
dependencies:
  core_kit:
    git:
      url: https://github.com/EugenioTesio/modular-flutter-app-core.git
      path: packages/core_kit
      ref: core_kit-v0.1.0
```

Don't keep a `core` dependency beside it. `core_kit` brings the Core of its own
commit, and `flutter pub get` fails when the host asks for another one.

Then call `.withAuth()`:

```dart
import 'package:core_kit/core_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:switchable_state_riverpod/switchable_state_riverpod.dart';

Future<void> main() async {
  await CoreBootstrap.run(
    runApp,
    configuration: CoreConfiguration(
      hostType: CoreHostType.example,
      microApps: [AccountsMicroApp()],
      environment: AppInfoEnvironment.development,
      environmentValues: {
        AppInfoEnvironment.development: CoreEnvironmentValues(
          baseUrl: Uri.parse('https://dev.api.example.com'),
        ),
      },
      stateAdapter: const RiverpodStateAdapter(),
      initialLocation: '/accounts',
      notFoundBuilder: (context, location) => const NotFoundScreen(),
      startupExceptionBuilder: (context, details, retry) =>
          StartupFailedScreen(retry: retry),
    ).withAuth(),
  );
}
```

## What `.withAuth()` changes

| Field | Value |
|-------|-------|
| `microApps` | the auth micro app, then the host's |
| `sessionChanges`, `signInPath` | the auth micro app's |
| `appWrappers` | the foreground check, then the host's |
| `apiInterceptors` | the host's, then the auth micro app's, so its `Authorization` header replaces any the host's set |

Every other field stays as the host gave it.

## Conflicts

`.withAuth()` throws a `CoreKitAuthConflictException` when the configuration
already has a session stream, a sign-in path, or a micro app with the id
`auth`. The exception names every conflict found. Calling `.withAuth()` twice
finds all three.

## The demo backend

For now the auth micro app answers from a demo data source, with no network
calls: `ada` with password `demo-pass-1`, and `grace` with `demo-pass-2`. In the
production environment, startup stops with an
`AuthDemoDataSourceInProductionException`.

## Development

```bash
flutter pub get
flutter analyze
dart doc --dry-run
flutter test
```

There is no example app: the tests start the real Core from
`test/support/sample_host_startup.dart`, the startup code a host writes.
