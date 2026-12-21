# Changelog

All notable changes to Core. The package follows
[semantic versioning](https://semver.org): below 1.0.0, a breaking change
bumps the minor version. Releases are git tags `vX.Y.Z`.

Each entry names the Foundations release that Core implements. Moving to a
breaking Foundations release makes the Core release breaking too.

## 0.4.1

**Implements** Foundations **0.7.1**, pinned by the git tag `v0.7.1` of
[`modular-flutter-app-foundations`](https://github.com/EugenioTesio/modular-flutter-app-foundations),
which delivers `design_system` 0.4.1. Compatible with 0.4.0: Core's code does
not change.

### Added

- The README's "Android hosts" section. An Android host of Core must compile
  against Android 37: `permission_handler` 13 resolves
  `permission_handler_android` 14, which refuses apps that compile against
  less, and Flutter's default `compileSdk` is 36. In
  `android/app/build.gradle.kts`, replace
  `compileSdk = flutter.compileSdkVersion` with `compileSdk = 37`.
  `minSdk` and `targetSdk` keep Flutter's defaults. This applies to every
  Core release so far.

### Changed

- Pages built with `DsPageScaffold` keep their primary action above the
  on-screen keyboard, through `design_system` 0.4.1.

### Deprecated

None.

### Removed

None.

### Breaking

None.

## 0.4.0

**Implements** Foundations **0.7.0**, pinned by the git tag `v0.7.0` of
[`modular-flutter-app-foundations`](https://github.com/EugenioTesio/modular-flutter-app-foundations).
Compatible with 0.3.0.

### Added

- Core registers the host's `CoreConfiguration.stateAdapter` unnamed in
  `Injector.I`, before any micro app initializes. A micro app that makes its
  own state stores reads it with `Injector.I.get<StateAdapter>()`, so the
  host no longer passes the adapter to it as well. No micro app can override
  or unregister it, and a reset keeps it.

### Changed

None.

### Deprecated

None.

### Removed

None.

### Breaking

None.

## 0.3.0

**Breaking.** **Implements** Foundations **0.7.0**, pinned by the git tag
`v0.7.0` of
[`modular-flutter-app-foundations`](https://github.com/EugenioTesio/modular-flutter-app-foundations),
which delivers `design_system` 0.4.0, `switchable_state` 0.2.0, and
`equatable` 3.0.0, and adds `ApiCallInterceptor`.

### Added

- API interceptors also run when a call fails. Core implements Foundations'
  `ApiCallRequestHandler` and `ApiCallErrorHandler`: an interceptor's
  `onRequest` can go on, resolve, or reject the call, and its `onError` can
  pass the exception on, resolve, reject, or retry the call once.
- A retried call gets its own `network` request record, marked `(retry)`,
  under the same call id.

### Changed

- `CoreConfiguration.apiInterceptors` takes `List<ApiCallInterceptor>`.
- `callTimeout` applies to each sending of a call, and the interceptors'
  `onError` gets the same time again.
- An interceptor that returns without calling its handler stops the call with
  `unknown`, like one that throws. A second decision is ignored with a
  warning.

### Deprecated

None.

### Removed

- `CoreApiInterceptor` and `CoreApiCall`, replaced by Foundations'
  `ApiCallInterceptor` and `ApiCall`.

### Breaking

- Replace `implements CoreApiInterceptor` with `implements ApiCallInterceptor`,
  and `CoreApiCall` with `ApiCall`.
- In `onRequest(call, handler)`, call `handler.next(call)` where you returned
  `Ok(null)`, and `handler.reject(exception)` where you returned
  `Err(exception)`.
- Add `onError(call, exception, handler)`; to keep the old behavior, call
  `handler.next(exception)`.

## 0.2.0

**Implements** Foundations **0.6.0**, pinned by the git tag `v0.6.0` of
[`modular-flutter-app-foundations`](https://github.com/EugenioTesio/modular-flutter-app-foundations),
which delivers `design_system` 0.4.0, `switchable_state` 0.2.0, and
`equatable` 3.0.0.

### Added

- `Equatable` and `EquatableConfig` reach hosts through
  `package:core/core.dart`, which re-exports Foundations unchanged.

### Changed

- The Foundations pin moves from `v0.5.0` to `v0.6.0`. Core's own code does
  not change.

### Deprecated

None.

### Removed

None.

### Breaking

None for Core's own API. A host that already depends on another `equatable`
version must move to 3.0.0, or drop its own dependency and use the re-export.

## 0.1.0

The first release.

**Implements** Foundations **0.5.0**, pinned by the git tag `v0.5.0` of
[`modular-flutter-app-foundations`](https://github.com/EugenioTesio/modular-flutter-app-foundations),
which delivers `design_system` 0.4.0 and `switchable_state` 0.2.0.

- **One bootstrap** for the App Shell and every micro app's example:
  `CoreBootstrap.run` with a `CoreConfiguration`, returning a `CoreRuntime`
  that tears everything down in reverse order. Wiring mistakes stop startup
  with one `CoreStartupException` that names every problem, and the host's
  startup exception screen offers a retry.
- **Dependency injection**: Core initializes `InjectorImpl`, over get_it, as
  Foundations' `Injector.I`, and registers each micro app's context and its
  12 capabilities under the micro app's id. `CoreHostType` locks those
  registrations in the App Shell and lets an example override them.
- **Cross-cutting concerns**: `CoreAnalytics`, `CoreCrashReporter`,
  `CoreAppLogger`, and `CoreFeatureFlags` are the defaults, logging each call
  through `dart:developer` and publishing it on a stream. A host passes its
  own implementations of the Foundations contracts instead. Every call
  carries `micro_app_id`, and a failing implementation never fails a micro
  app's call.
- **Error capture**: framework, platform dispatcher, isolate, and zone errors
  reach the crash reporter once, with quoted input removed, the route, and
  the micro app.
- **Console**: one masked record per event, tagged and naming its micro app,
  with library printing turned off; nothing in a release build of
  production.
- **API client** over dio: environment base addresses, `CoreApiHeader`s,
  `CoreApiInterceptor`s, timeouts, and exception types. Core attaches no
  token.
- **Inter-module communication**: endpoint registration that closes after
  startup, payload checks, traces, and the stubs
  `CoreInterModuleStubDataEndpoint` and `CoreInterModuleStubWidgetEndpoint`.
- **Router and navigator** over go_router: micro app and host routes, deep
  links, the sign-in guard, and results returned on pop.
- **Session**: each micro app's `SessionContext`, built from the host's
  `Stream<SessionState>`, identity only.
- **Storage, permissions, and app information**: scoped general and secure
  stores limited to each micro app's declared keys, a secure-store wipe after
  a reinstall, device permissions over permission_handler and geolocator,
  the `DevicePermissionsStandIn`, and app information over
  package_info_plus.
