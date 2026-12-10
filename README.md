# Core

Core turns the Foundations contracts into working software. It implements
every contract that a host gives its micro apps, and provides the one bootstrap
that starts both the App Shell and every micro app's example. Only hosts depend
on Core. Micro app packages keep depending on Foundations alone.

`CoreConfiguration` gives analytics, crash reporting, logging, and feature
flags Core's defaults (`CoreAnalytics`, `CoreCrashReporter`, `CoreAppLogger`,
and `CoreFeatureFlags`), so a micro app's example passes none of them. Each
default logs every call once, tagged and masked, through `dart:developer`'s
`log` (shown in DevTools and the IDE's debug console), publishes it on a
stream (`events`, `reports`, `entries`, or `changes`) for tests and debug
screens, and sends nothing. The App Shell passes its own implementation of
each concern, such as one over Firebase. Core's own records (network,
navigation, inter-module, storage, session, permissions, and startup) go to
the same log.

Core initializes its own injector, `InjectorImpl` over get_it, as
Foundations' `Injector.I`, and registers each micro app's context, and each of its capabilities, under the
micro app's id. The host names its type in `CoreConfiguration.hostType`: in the
App Shell, no micro app can replace or remove those registrations; in a micro
app's example, `CoreConfiguration.overrides` and runtime overrides take
effect.

The full guide (a host's startup code, the four telemetry contracts, and the
stand-ins) is written with the 0.1.0 release.
