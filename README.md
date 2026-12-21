# Core

Core turns the Foundations contracts into working software. It implements
every contract that a host gives its micro apps, and provides the one bootstrap
that starts both the App Shell and every micro app's example. Only hosts depend
on Core. Micro app packages keep depending on Foundations alone.

Core implements Foundations **0.7.0**. `package:core/core.dart` re-exports
`package:foundations/foundations.dart` unchanged, so a host imports one
library.

## Starting Core

A host calls `CoreBootstrap.run` once, from `main`, with the runner that
shows the app (`runApp`) and a `CoreConfiguration`. A micro app's example
passes its micro app, its environment's backend address, a state adapter, and
its own screens for "not found" and "startup failed". Core has no texts of its
own.

```dart
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:switchable_state_riverpod/switchable_state_riverpod.dart';
import 'package:transfers/transfers.dart';

Future<void> main() async {
  await CoreBootstrap.run(
    runApp,
    configuration: CoreConfiguration(
      hostType: CoreHostType.example,
      microApps: [TransfersMicroApp()],
      environment: AppInfoEnvironment.development,
      environmentValues: {
        AppInfoEnvironment.development: CoreEnvironmentValues(
          baseUrl: Uri.parse('https://dev.api.example.com'),
        ),
      },
      stateAdapter: RiverpodStateAdapter(),
      initialLocation: '/transfers',
      notFoundBuilder: (context, location) => NotFoundScreen(location),
      startupExceptionBuilder: (context, details, retry) =>
          StartupExceptionScreen(details: details, onRetry: retry),
    ),
  );
}
```

That is the whole startup. An example needs no vendor project, key, or
configuration file: it passes no implementation of the cross-cutting
concerns, so Core uses its defaults, which send nothing anywhere. Like the
App Shell, it calls its environment's real backend.

`run` starts everything in order. Inside Core's guarded zone, it starts the
Flutter binding and the error hooks, checks the configuration, initializes
the injector, reads the app information, wipes the secure store after a
reinstall, waits for the first session state, and registers each micro app's
context. Then it runs the micro apps' `initialize`, in list order, builds the
router, and passes the first screen to the runner.
A wiring mistake stops startup with one `CoreStartupException` that names
every problem, and the host's "startup failed" screen offers a retry.
`CoreRuntime.dispose` tears everything down in reverse order.

**A host never calls `WidgetsFlutterBinding.ensureInitialized()`.** Core
starts the binding inside its own zone, so that every error, the binding's
included, reaches crash reporting. A host that needs the binding before
`run`, for example to start a vendor SDK, starts it from Core's zone: the
first host that does this settles how.

### The host type

`CoreConfiguration.hostType` says who is starting Core:

- **`CoreHostType.appShell`**: no micro app can replace or remove the context
  and capabilities Core registers under its id, and `overrides` is ignored
  with a warning.
- **`CoreHostType.example`**: `overrides` replaces any capability, for every
  micro app or for one, such as a fake `ApiClient` in a test. Each override
  logs one `overrode` record.

Core initializes its own injector, `InjectorImpl` over get_it, as
Foundations' `Injector.I`, and registers each micro app's context, and each
of its 12 capabilities, under the micro app's id. A micro app reads them
there, depending on Foundations alone:

```dart
final logger = Injector.I.get<AppLogger>(instanceName: TransfersMicroApp.id)!;
```

Core also registers the host's state adapter there, unnamed, before any
micro app initializes. A micro app that makes its own state stores reads it
in `initialize`, so the host passes the adapter only to Core:

```dart
final stateAdapter = Injector.I.get<StateAdapter>()!;
final session = stateAdapter.create<SessionState>(const Unauthenticated());
```

No micro app can override or unregister it.

## Android hosts

Core requests device permissions through `permission_handler` 13. Its Android
plugin, `permission_handler_android` 14, compiles against Android 37 and
refuses an app that compiles against less. Flutter's default `compileSdk` is
36. So every Android host of Core, the App Shell and each micro app's example
alike, sets it in `android/app/build.gradle.kts`, in place of
`compileSdk = flutter.compileSdkVersion`:

```kotlin
android {
    // Core's permission_handler needs Android 37; Flutter's default is 36.
    compileSdk = 37
    // ...
}
```

`minSdk` and `targetSdk` keep Flutter's defaults. `compileSdk` only sets
the Android API the app compiles against, so the app behaves the same on
every device.

Without that line, the build stops at `:app:checkDebugAarMetadata` with
"Dependency ':permission_handler_android' requires libraries and
applications that depend on it to compile against version 37 or later".

The Android Gradle plugin 9.1 warns that it was tested up to compile SDK 36,
and the build still succeeds. To hide the warning, add
`android.suppressUnsupportedCompileSdk=37` to `android/gradle.properties`.

Every `permission_handler` release since 13.0.0 needs Android 37. Core stays
on 13, because going back to 12 would drop the fixes in
`permission_handler_android` 14, such as the right status for a permission
the user reset to "Ask every time".

## Analytics, crash reporting, logging, and feature flags

`CoreConfiguration` has four fields typed by the Foundations contracts:
`analytics`, `crashReporter`, `logger`, and `featureFlags`. Each one left out
gets Core's default:

| Field | Core's default | What it does |
|-------|----------------|--------------|
| `analytics` | `CoreAnalytics` | Logs each event and screen view, and publishes it on `events`. |
| `crashReporter` | `CoreCrashReporter` | Logs each error in one short record, and publishes it on `reports`. |
| `logger` | `CoreAppLogger` | Logs each entry, at every level, and publishes it on `entries`. |
| `featureFlags` | `CoreFeatureFlags` | Holds values a host or test sets with `set`, logs each change, and publishes it on `changes`. Reads of a key it doesn't hold give the flag's default. |

The defaults send nothing anywhere. The App Shell passes its own
implementation of each concern, such as one over Firebase, which lives in its
own repository:

```dart
configuration: CoreConfiguration(
  hostType: CoreHostType.appShell,
  // …
  analytics: FirebaseAnalyticsImpl(),           // implements Analytics
  crashReporter: FirebaseCrashReporterImpl(),   // implements CrashReporter
  logger: CrashlyticsAppLoggerImpl(),           // implements AppLogger
  featureFlags: RemoteConfigFeatureFlagsImpl(), // implements FeatureFlags
),
```

### What Core hands your implementation, and when

Core wraps the implementation once per micro app. Every call carries the
micro app's id under `CoreTelemetryKeys.microAppId` (`micro_app_id`), and a
micro app's call never fails because the implementation threw: Core prints
one warning per implementation and method, and a failing flag read gives the
flag's default.

| Call | When Core makes it |
|------|--------------------|
| `logEvent`, `logScreenView` | Each analytics call of a micro app. |
| `recordError` | Each handled error of a micro app, with quoted input removed from its message. The reason and context belong to that report only. |
| `recordError` with reason `uncaught` | Each uncaught error, once, whether it comes from the framework, the platform dispatcher, the isolate, or Core's zone. The context holds the route and the micro app that declares it. |
| `recordError` with reason `startup failed` or `micro app failed to dispose` | A startup exception, or a micro app whose `dispose` failed. |
| `setUserIdentifier` | Each session change: the user's pseudonymous id, or `null` when signed out. Only Core sets it; a micro app's call is ignored. |
| `log` | Each log entry of a micro app, at every level. |
| `valueOf`, `changes` | Each flag read, and each listener of a micro app. |

### What the host does itself

- **Start and dispose its implementations.** Core never starts or disposes
  them, its defaults included. The App Shell creates and starts them in
  `main` before `CoreBootstrap.run`, and disposes them after Core's runtime.
- **Apply consent to its vendor.** Core has no collection switch. The
  App Shell's implementations collect nothing until the user answers, and
  turn their vendor's collection on and off as the choice changes.
- **Turn its vendor's own printing off.** Only Core's defaults log the
  analytics, crash, log, and flags records. Anything a vendor SDK prints, such
  as Crashlytics printing each error again, is the host's to turn off.
- **Keep credentials and personal data out.** Core masks credentials in its
  own records and removes quoted input from errors, but it forwards what a
  micro app passes to analytics and logging as it is.

A host that wants a concern silent passes an implementation that does
nothing.

## The console

Core logs one record per event through `dart:developer`'s `log`, under the
name `core`, so DevTools' logging view and the IDE's debug console show it.
Records don't go to the `flutter run` terminal. Each record starts with its
tag, such as `[analytics]`, `[network #3]`, or `[session]`, and names the
micro app it belongs to; filter the log by tag. Core masks credentials, such
as the `Authorization` header and fields named `password` or `token`, cuts
long bodies at 1,000 characters, and keeps 5 stack frames.

The console has no options. Every topic logs, except in a release build of
the production environment, where Core logs nothing.

**Library printing that Core turns off.** Each event appears once, in Core's
records:

| Library | What it would print | What Core does |
|---------|---------------------|----------------|
| `dio` | Every request and response, through `LogInterceptor`, with the authorization header unmasked. | Never adds `LogInterceptor`; Core logs each call itself. |
| `go_router` | Its route diagnostics. | Sets `debugLogDiagnostics: false`. |
| The Flutter runtime | "Unhandled Exception" for an uncaught asynchronous error. | Its platform error hook handles the error once it is recorded. |
| The framework | Its report of a framework error. | Keeps it, because development tools link it to the failing widget, except in a release build of production. Core's crash record adds only what the report lacks. |

## The session

Core knows nothing about authentication. A host that needs sign-in connects
a `Stream<SessionState>` as `CoreConfiguration.sessionChanges`, whose first
event is the session it restored, and names its sign-in screen in
`signInPath`. Core builds each micro app's `SessionContext` from that stream:
identity only, never a token. Routes that need sign-in send a signed-out user
to `signInPath`, and back to where they were after sign-in.

The auth micro app owns sign-in, sign-out, and the tokens. A host connects it
with [`core_kit`](#sign-in-with-core_kit). A host without a session stream runs
signed out.

### Sign-in with `core_kit`

[`core_kit`](packages/core_kit/README.md), a package in this repository, adds
sign-in to a host with one call, `CoreConfiguration(...).withAuth()`. It
connects the auth micro app's session stream, sign-in path, and API call
interceptor, and re-exports Core. A host that needs sign-in depends on
`core_kit` **in place of** `core`, by a `core_kit-vX.Y.Z` tag; the other hosts
keep depending on `core`.

## API call interceptors

`CoreConfiguration.apiInterceptors` takes Foundations' `ApiCallInterceptor`s.
Core runs them, in list order, around every call of every micro app:

1. `onRequest`, after the `CoreApiHeader`s and before sending. Each one calls
   its handler's `next` to go on, `resolve` to answer without sending, or
   `reject` to stop the call.
2. `onError`, when a call that was sent fails: with a status error,
   `noConnectivity`, `timeout`, `invalidResponse`, or `unknown`. Each one
   calls `next` to pass the exception on, `resolve`, `reject`, or `retry`.
   A retry sends the call once more as a new `ApiCall` with `isRetry` set,
   through every `onRequest` again. A second retry passes the exception on.

An interceptor that throws, or returns without calling its handler, stops the
call with `unknown`, and Core warns with the interceptor's type only. Each
sending of a call has the environment's `callTimeout`, and `onError` gets the
same time again.
Headers an interceptor sets show as `***` in the console. A retried sending
gets its own request record, marked `(retry)`, under the same call id.

## Stand-ins and stubs

An example can run without the micro apps or the device it would otherwise
need:

- **`CoreInterModuleStubDataEndpoint`** and
  **`CoreInterModuleStubWidgetEndpoint`**, passed in `CoreConfiguration.stubs`,
  answer an inter-module address that no micro app in the example provides.
  Their records are marked `(stub)`.
- **`DevicePermissionsStandIn`**, registered through `overrides`, answers
  every permission from a function, so an example reproduces any permission
  state without a device. Its records are marked `(stand-in)`.

Startup refuses every stub and stand-in in the production environment.

Core offers no mocked backend responses. Every host calls its environment's
real backend, and only automated tests replace the `ApiClient` with a fake.

## What Core's tests cover, and what they don't

Core has no example app. Its tests start sample micro apps with Core's
defaults, a test stream of session states, a stub endpoint, and the
permissions stand-in, and again with recording implementations of the four
cross-cutting concerns, standing in for the App Shell's.

The checks that need an app on a device belong to the first host that adopts
Core, the App Shell or a micro app's example: startup time, the device
permissions and location, reinstall detection, and a new developer starting
an example with no vendor setup.

## Development

```bash
flutter pub get
flutter analyze
dart doc --dry-run
flutter test
```

Core depends on Foundations through its git tag. Until that tag exists, a
git-ignored `pubspec_overrides.yaml` points `foundations` at the sibling
submodule.
