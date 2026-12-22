# Core Constitution

The **local** constitution of Core's repository: the `core` package at the root, and `core_kit` in `packages/core_kit/`. It adds to the [global constitution](https://github.com/EugenioTesio/modular-flutter-app-container/blob/main/.specify/memory/constitution.md) (`.specify/memory/constitution.md` in the container repository), and never relaxes it.

**Extends**: global constitution 1.x

## Core Principles

### I. Implement Foundations, Add Nothing

- Core MUST implement every contract that Foundations asks a host to supply, for the one Foundations release it names.
- Core MUST NOT give micro apps a capability, a type, or a behavior that Foundations doesn't define.
- Core MUST pass Foundations' inter-module conformance cases, the behaviors of its reference router, and `switchable_state`'s conformance suite on each adapter that hosts use.
- Core runs `ModularAppContainer` and MUST NOT repeat its checks.

**Checked by**: `test/architecture/public_surface_test.dart` and the conformance suites.

### II. One Bootstrap, One Order

`CoreBootstrap.run` is the only way to start Core. Its order is fixed, because each step protects the next one.

```mermaid
flowchart TD
    s1["1. Guard<br/>zone, binding, error hooks"] --> attempt
    subgraph attempt["One attempt to start"]
        direction TB
        s2["2. Check the configuration,<br/>initialize Injector.I"]
        s2 --> s3["3. Read the app information"]
        s3 --> s4["4. Stop on configuration problems"]
        s4 --> s5["5. Wipe secure values<br/>after a reinstall"]
        s5 --> s6["6. Listen to the session stream"]
        s6 --> s7["7. Build shared services<br/>and the context factory"]
        s7 --> s8["8. Initialize micro apps,<br/>in the host's order"]
        s8 --> s9["9. Close the endpoint registries"]
        s9 --> s10["10. Router, first session state<br/>(up to 5 s), first screen"]
    end
    attempt -->|"every step passed"| running["The app runs"]
    attempt -.->|"any exception"| failed["Report, tear down,<br/>host's exception screen"]
    failed -.->|"retry"| attempt
```

- Error capture MUST be in place before anything that can fail.
- The host's order of micro apps MUST be kept. Core never moves one.
- A wiring mistake stops startup before the first screen, in one exception that names every problem.
- Teardown runs in reverse, continues past an exception, and leaves nothing behind. Core MUST be able to start again afterwards.
- A host never calls `WidgetsFlutterBinding.ensureInitialized()` itself.

### III. One Live Injector, Locked in the Product

- `InjectorImpl` uses its own get_it instance, never `GetIt.I`.
- Each micro app's context, and each of its 12 capabilities, is registered under the micro app's id, and both lookups MUST return the same instance.
- Core's own services are registered unnamed and MUST NOT be replaceable, removable, or reset. A capability type MUST NOT be registered unnamed. The host's `StateAdapter` is the only exported type that is.
- What a host type may replace:

| | App Shell | Example |
|---|-----------|---------|
| `CoreConfiguration.overrides` | Ignored, with a warning | Applied before Core reads anything |
| A micro app overrides or removes a capability | No effect, with a warning | Takes effect |
| A replaced store accepts undeclared keys | Never | Never |

Two process-wide slots are recorded exceptions to "no global state": `Injector.I`, and Flutter's error hooks, which Core saves and restores.

**Checked by**: `test/architecture/no_global_state_test.dart`.

### IV. No Vendors, No Authentication, No Texts

- Core MUST NOT depend on an analytics, crash reporting, or feature flag SDK, a state adapter, a micro app, or the App Shell.
- Core MUST NOT store a token, refresh one, end a session, or ask the auth micro app for anything. It re-sends the states of the stream it is given, and guards routes with them.
- Generic hooks stay generic. Core MUST NOT know what an app wrapper or an API interceptor does.
- Core MUST NOT have screens, translation files, or user-facing texts.

**Checked by**: `test/architecture/dependency_rules_test.dart`.

### V. Each Micro App in Its Own Box

- Stores accept only the keys their micro app declared. Any other key fails with `undeclaredKey` and changes nothing.
- Every log entry, analytics event, crash report, and inter-module call MUST carry the id of the micro app that caused it.
- Telemetry MUST NOT fail toward the caller, even when the host's implementation throws.
- Endpoint registration closes when startup ends, so a 404 `endpoint_not_registered` always means "not in this build".

```mermaid
flowchart LR
    accounts["Accounts"] --> ca["Accounts' context<br/>its keys, its id"]
    transfers["Transfers"] --> ct["Transfers' context<br/>its keys, its id"]
    subgraph shared["One instance for everyone"]
        services["Dispatch, HTTP client, router,<br/>session, storage backends,<br/>telemetry implementations"]
    end
    ca --> services
    ct --> services
```

### VI. One Record per Event, Always Masked

- Core logs each event exactly once, through `dart:developer`, tagged and naming its micro app. A library that would print the same event MUST have its own printing turned off.
- Masking and quoted-input removal happen in one place each (`CoreCredentialMasker`, `CoreQuotedInputScrubber`), and every output MUST pass through them.
- Diagnostics have no options. Limits and masking rules are fixed.
- In a production release build, Core prints nothing.

### VII. `core_kit` Only Wires

- `core_kit` re-exports Core unchanged and adds `.withAuth()`. The session rules stay in the auth micro app.
- `.withAuth()` puts the auth micro app first, `core_kit`'s lifecycle watcher outermost, and the auth interceptor last, exactly as the auth micro app gives it.
- It MUST refuse a configuration that already has a session stream, a sign-in path, or an auth micro app, and name each conflict.
- Its runtime dependencies are `flutter`, `core` by the path `../..`, and `auth_microapp` by release tag. Core MUST NOT import `core_kit`.
- It has its own tags, `core_kit-vX.Y.Z`. Core's `vX.Y.Z` tags describe Core's package only.

```mermaid
flowchart TD
    host["Host's CoreConfiguration"] --> with[".withAuth()"]
    auth["AuthMicroApp()"] --> with
    with --> apps
    with --> session
    with --> wrappers
    with --> interceptors
    subgraph out["The CoreConfiguration it returns"]
        apps["microApps<br/>auth first"]
        session["sessionChanges<br/>signInPath"]
        wrappers["appWrappers<br/>watcher outermost"]
        interceptors["apiInterceptors<br/>auth last"]
    end
    out --> run["CoreBootstrap.run"]
```

**Checked by**: `packages/core_kit/test/architecture/`.

## Local Constraints

- Every Core type starts with `Core`, and every `core_kit` type with `CoreKit`. The recorded exceptions are `InjectorImpl` and the internal telemetry wrappers (`MicroAppAnalytics` and its siblings).
- Implementations live in `lib/src/implementations/<capability>/`, and `test/` mirrors `lib/src/`.
- Core writes no platform code.
- Every Foundations device permission is mapped in an exhaustive `switch`, so a new one is caught when Core is built.
- A backend call times out after 30 seconds by default. Core sends it again only when an API interceptor asks, and at most once.
- Neither package has an example app. Tests start sample micro apps instead, and checks that need a device are handed to the first host that adopts Core.

## Quality Gates

The global gates run separately for `core` and for `packages/core_kit/`, because Core's analysis excludes nested packages.

| Added gate | Passes when |
|------------|-------------|
| Secret audit | Known fake tokens and passwords appear in no output of a full test run |
| Conformance | Every suite named in principle I passes |

## Governance

The global constitution's rules on precedence, amendments, versioning, and compliance apply. A change to this file goes through a pull request in this repository. This file covers `core_kit` too. The READMEs and `packages/core_kit/CLAUDE.md` explain how to follow these rules day to day.

**Version**: 1.0.0 | **Ratified**: 2026-12-22 | **Last Amended**: 2026-12-22
