/// @docImport 'core_configuration.dart';
/// @docImport 'core_host_type.dart';
library;

import 'package:foundations/foundations.dart';

/// Function that registers a host's replacements of micro apps'
/// capabilities, before the micro apps start.
///
/// Use this as [CoreConfiguration.overrides] in a micro app's example
/// project or a host's test: a fake [ApiClient], an in-memory store, or a
/// stand-in for [DevicePermissions].
///
/// This is **not** how a host passes analytics, crash reporting, logging,
/// or feature flags to Core itself: each of those has its own parameter on
/// [CoreConfiguration]. It is **not** `Injector.I` either: the function
/// receives an injector that is never initialized as `Injector.I`.
///
/// Built-in: Core calls it once per startup attempt, with
/// [CoreHostType.example] only. With [CoreHostType.appShell], Core ignores
/// it and logs a warning. Each replacement logs one startup line, such
/// as `transfers overrode ApiClient`.
///
/// Rules:
/// * A capability registered under a micro app's id replaces it for that
///   micro app; one registered without a name replaces it for every micro
///   app that has none of its own.
/// * Core reads the unnamed [AppInfo] and [KeyValueStore] itself too; its
///   own analytics, crash reporting, logging, and flags stay the
///   configuration's.
/// * Only [MicroAppContext]'s 12 capability types count. Any other type, a
///   whole [MicroAppContext], or a name that is no micro app's id, has no
///   effect and logs a warning.
/// * A replaced store still accepts only the micro app's declared keys, and
///   analytics, crash reporting, and logging still carry the micro app's id.
/// * Both lookups, the context's field and the capability by type, return
///   the replacement.
///
/// Usage from a micro app example:
/// ```dart
/// final configuration = CoreConfiguration(
///   hostType: CoreHostType.example,
///   microApps: [TransfersMicroApp()],
///   overrides: (injector) => injector
///     ..registerSingleton<AppInfo>(const FakeAppInfo())
///     ..registerSingleton<ApiClient>(
///       FakeTransfersApiClient(),
///       instanceName: TransfersMicroApp.microAppId,
///     ),
///   // …
/// );
/// ```
typedef CoreInjectorOverrides = void Function(InjectorAbstraction injector);
