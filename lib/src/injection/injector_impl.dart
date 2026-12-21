/// @docImport '../bootstrap/core_configuration.dart';
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:foundations/foundations.dart';
import 'package:get_it/get_it.dart' show GetIt;

import '../bootstrap/core_host_type.dart';
import '../implementations/storage/core_scoped_key_value_store.dart';

/// Implementation of [InjectorAbstraction] over its own get_it instance,
/// which Core initializes as `Injector.I`.
///
/// Use this only inside Core: each startup attempt creates one, initializes
/// it with [Injector.init] before the micro apps start, and closes it at
/// teardown. Micro apps reach it through `Injector.I` and never see this
/// type. Foundations only declares the contract and the access point; this
/// is the implementation.
///
/// This is **not** `GetIt.I`, which it never uses, and it gives micro apps
/// no unscoped service of Core's: Core's own services are types Core
/// doesn't export, so a micro app can't name them.
///
/// Built-in: the container registers each micro app's [MicroAppContext],
/// and each of its [capabilityTypes], under the micro app's id. Core
/// registers its own services, and the host's [StateAdapter], unnamed. Core
/// also uses one, never initialized as `Injector.I`, to stage
/// [CoreConfiguration.overrides].
///
/// Rules:
/// * Calls behave as [InjectorAbstraction] describes: [get] returns `null`
///   when nothing is registered or creating the instance throws,
///   registering a registered type does nothing unless `override` is
///   `true`, and unregistering nothing does nothing.
/// * A *context type* is [MicroAppContext] or one of [capabilityTypes],
///   registered under a micro app's id.
/// * With [CoreHostType.appShell], overriding or unregistering a context
///   type has no effect and logs a warning.
/// * With [CoreHostType.example], [registerSingleton] with `override`
///   replaces a context type, and the other lookup follows: a replaced
///   capability goes into the context, and a replaced context replaces
///   its capabilities. The other register methods can't replace a context
///   type; they print a warning instead.
/// * A [KeyValueStore] or [SecureKeyValueStore] registered under a micro
///   app's id, alone or in a context, accepts only that micro app's
///   declared keys.
/// * A *core service* is what Core registers unnamed with
///   [registerCoreService]:
///   * Core's own types, such as the request sender, which its
///     per-micro-app wrappers read from `Injector.I`. Core doesn't export
///     them, so a micro app can't name them.
///   * The host's [StateAdapter], [CoreConfiguration.stateAdapter], which a
///     micro app reads to make its own state stores.
///
///   Overriding or unregistering one has no effect and logs a warning, with
///   either host type.
/// * [reset] removes only the micro apps' own registrations; every context,
///   capability, and core service stays. [close] removes everything.
///
/// Usage from Core's startup:
/// ```dart
/// final injector = InjectorImpl(
///   hostType: configuration.hostType,
///   storedKeysByMicroApp: {for (final app in microApps) app.id: app.storedKeys},
///   onWarning: startup.warn,
/// );
/// final instance = Injector.init(injector);
/// // … bootstrap, run, then at teardown:
/// instance.dispose();
/// await injector.close();
/// ```
final class InjectorImpl implements InjectorAbstraction {
  /// Creates an injector over a new get_it instance.
  ///
  /// Parameters:
  /// * [hostType] - The host type, which decides whether context types can
  ///   be replaced.
  /// * [storedKeysByMicroApp] - Each micro app's declared stored keys, keyed
  ///   by its id; its keys are the ids whose context types are guarded.
  /// * [onWarning] - Function that logs a warning, without credentials or
  ///   personal data.
  InjectorImpl({
    required this.hostType,
    required Map<String, Set<String>> storedKeysByMicroApp,
    required void Function(String message) onWarning,
  }) : _storedKeys = storedKeysByMicroApp,
       _warn = onWarning;

  /// The capability types of a [MicroAppContext], one per field.
  static const capabilityTypes = {
    InterModuleCommunication,
    ApiClient,
    Analytics,
    CrashReporter,
    AppLogger,
    FeatureFlags,
    KeyValueStore,
    SecureKeyValueStore,
    AppNavigator,
    SessionContext,
    DevicePermissions,
    AppInfo,
  };

  /// Host type, which decides whether context types can be replaced.
  final CoreHostType hostType;

  final Map<String, Set<String>> _storedKeys;
  final void Function(String message) _warn;
  final GetIt _getIt = GetIt.asNewInstance();
  final _registrations = <(Type, String?)>{};
  // Each core service's type, and the function that registers it again.
  final _coreServices = <Type, void Function()>{};
  var _syncing = false;

  /// Types and names registered through this injector and not removed, in
  /// registration order.
  Set<(Type, String?)> get registrations => Set.unmodifiable(_registrations);

  /// Removes every registration, contexts and capabilities included.
  ///
  /// Core calls it at teardown, after the micro apps are disposed and the
  /// injector's [InjectorInstance] is disposed. Completes once every
  /// disposing function ran.
  Future<void> close() async {
    _registrations.clear();
    _coreServices.clear();
    await _getIt.reset();
  }

  /// Registers [instance] unnamed as one of Core's own services, which no
  /// reset, override, or unregister can remove or replace.
  ///
  /// Parameters:
  /// * [instance] - The service. Its type [T] is one Core doesn't export,
  ///   so no micro app can name it, or [StateAdapter], which micro apps
  ///   read.
  ///
  /// Replaces an earlier core service of the same type.
  void registerCoreService<T extends Object>(T instance) {
    void register() {
      if (_getIt.isRegistered<T>()) _getIt.unregister<T>();
      _getIt.registerSingleton<T>(instance);
      _registrations.add((T, null));
    }

    _coreServices[T] = register;
    register();
  }

  @override
  T? get<T extends Object>({
    dynamic param1,
    dynamic param2,
    String? instanceName,
    Type? type,
  }) {
    if (!_getIt.isRegistered<T>(instanceName: instanceName)) return null;
    try {
      return _getIt.get<T>(
        instanceName: instanceName,
        param1: param1,
        param2: param2,
        type: type,
      );
    } on Object {
      return null;
    }
  }

  @override
  Future<T?> getAsync<T extends Object>({
    String? instanceName,
    dynamic param1,
    dynamic param2,
    Type? type,
  }) async {
    if (!_getIt.isRegistered<T>(instanceName: instanceName)) return null;
    try {
      return await _getIt.getAsync<T>(
        instanceName: instanceName,
        param1: param1,
        param2: param2,
        type: type,
      );
    } on Object {
      return null;
    }
  }

  @override
  void registerFactory<T extends Object>(
    FactoryFunc<T> factoryFunc, {
    String? instanceName,
    bool override = false,
  }) {
    if (!_makeRoom<T>(instanceName, override: override, replaceable: false)) {
      return;
    }
    _getIt.registerFactory<T>(
      () => _scoped(factoryFunc(), instanceName),
      instanceName: instanceName,
    );
    _registrations.add((T, instanceName));
  }

  @override
  void registerFactoryAsync<T extends Object>(
    FactoryFuncAsync<T> factoryFunc, {
    String? instanceName,
    bool override = false,
  }) {
    if (!_makeRoom<T>(instanceName, override: override, replaceable: false)) {
      return;
    }
    _getIt.registerFactoryAsync<T>(
      () async => _scoped(await factoryFunc(), instanceName),
      instanceName: instanceName,
    );
    _registrations.add((T, instanceName));
  }

  @override
  void registerLazySingleton<T extends Object>(
    FactoryFunc<T> factoryFunc, {
    String? instanceName,
    DisposingFunc<T>? dispose,
    bool override = false,
  }) {
    if (!_makeRoom<T>(instanceName, override: override, replaceable: false)) {
      return;
    }
    _getIt.registerLazySingleton<T>(
      () => _scoped(factoryFunc(), instanceName),
      instanceName: instanceName,
      dispose: dispose,
    );
    _registrations.add((T, instanceName));
  }

  @override
  T registerSingleton<T extends Object>(
    T instance, {
    String? instanceName,
    bool? signalsReady,
    DisposingFunc<T>? dispose,
    bool override = false,
  }) {
    if (!_makeRoom<T>(instanceName, override: override, replaceable: true)) {
      return _getIt.get<T>(instanceName: instanceName);
    }
    final registered = _getIt.registerSingleton<T>(
      _scoped(instance, instanceName),
      instanceName: instanceName,
      signalsReady: signalsReady,
      dispose: dispose,
    );
    _registrations.add((T, instanceName));
    if (override) _keepInSync(registered, instanceName);
    return registered;
  }

  @override
  void registerSingletonAsync<T extends Object>(
    FactoryFuncAsync<T> factoryFunc, {
    String? instanceName,
    Iterable<Type>? dependsOn,
    bool? signalsReady,
    DisposingFunc<T>? dispose,
    bool override = false,
  }) {
    if (!_makeRoom<T>(instanceName, override: override, replaceable: false)) {
      return;
    }
    _getIt.registerSingletonAsync<T>(
      () async => _scoped(await factoryFunc(), instanceName),
      instanceName: instanceName,
      dependsOn: dependsOn,
      signalsReady: signalsReady,
      dispose: dispose,
    );
    _registrations.add((T, instanceName));
  }

  @override
  bool isRegistered<T extends Object>({
    Object? instance,
    String? instanceName,
  }) => _getIt.isRegistered<T>(instance: instance, instanceName: instanceName);

  /// Removes the micro apps' own registrations, and keeps every context,
  /// capability, and core service.
  ///
  /// Parameters:
  /// * [dispose] - Whether the disposing functions of the removed
  ///   registrations run; defaults to `true`.
  ///
  /// Completes once the registrations are removed.
  @override
  Future<void> reset({bool dispose = true}) async {
    final contexts = {
      for (final id in _storedKeys.keys)
        if (_getIt.isRegistered<MicroAppContext>(instanceName: id))
          id: _getIt.get<MicroAppContext>(instanceName: id),
    };
    _registrations.clear();
    await _getIt.reset(dispose: dispose);
    for (final register in _coreServices.values) {
      register();
    }
    for (final MapEntry(key: id, value: context) in contexts.entries) {
      context.registerIn(this, instanceName: id);
    }
  }

  @override
  Future<void> unregister<T extends Object>({
    Object? instance,
    String? instanceName,
    FutureOr<void> Function(T)? disposingFunction,
  }) async {
    if (!_getIt.isRegistered<T>(
      instance: instance,
      instanceName: instanceName,
    )) {
      return;
    }
    if (_isCoreService<T>(instanceName)) {
      _warn('unregistering $T has no effect: it belongs to Core');
      return;
    }
    if (hostType == CoreHostType.appShell) {
      final lockedName = _contextTypeName<T>(instance, instanceName);
      if (lockedName != null) {
        _warn(
          'unregistering $T under $lockedName has no effect in the App Shell',
        );
        return;
      }
    }
    await _getIt.unregister<T>(
      instance: instance,
      instanceName: instanceName,
      disposingFunction: disposingFunction,
    );
    _registrations.remove((T, instanceName));
  }

  @override
  Future<void> allReady({
    Duration? timeout,
    bool ignorePendingAsyncCreation = false,
  }) => _getIt.allReady(
    timeout: timeout,
    ignorePendingAsyncCreation: ignorePendingAsyncCreation,
  );

  /// Whether [T] under [instanceName] is a core service.
  bool _isCoreService<T extends Object>(String? instanceName) =>
      instanceName == null && _coreServices.containsKey(T);

  /// Whether [T] under [instanceName] is a context type.
  bool _isContextType<T extends Object>(String? instanceName) =>
      instanceName != null &&
      _storedKeys.containsKey(instanceName) &&
      (T == MicroAppContext || capabilityTypes.contains(T));

  /// Returns the micro app id that [instance] or [instanceName] names when
  /// [T] is a context type there, or `null`.
  String? _contextTypeName<T extends Object>(
    Object? instance,
    String? instanceName,
  ) {
    if (instanceName != null || instance == null) {
      return _isContextType<T>(instanceName) ? instanceName : null;
    }
    for (final id in _storedKeys.keys) {
      if (_isContextType<T>(id) &&
          _getIt.isRegistered<T>(instanceName: id) &&
          identical(_getIt.get<T>(instanceName: id), instance)) {
        return id;
      }
    }
    return null;
  }

  /// Returns whether a registration of [T] under [instanceName] may be made:
  /// `true` when none exists, or after removing it when [override] is `true`
  /// and the rules allow it.
  bool _makeRoom<T extends Object>(
    String? instanceName, {
    required bool override,
    required bool replaceable,
  }) {
    if (!_getIt.isRegistered<T>(instanceName: instanceName)) return true;
    if (!override) return false;
    if (_isCoreService<T>(instanceName)) {
      _warn('override of $T has no effect: it belongs to Core');
      return false;
    }
    if (!_syncing && _isContextType<T>(instanceName)) {
      if (hostType == CoreHostType.appShell) {
        _warn(
          'override of $T under $instanceName has no effect in the App Shell',
        );
        return false;
      }
      if (!replaceable) {
        _warn(
          'override of $T under $instanceName has no effect: '
          'replace it with registerSingleton',
        );
        return false;
      }
    }
    _getIt.unregister<T>(instanceName: instanceName);
    _registrations.remove((T, instanceName));
    return true;
  }

  /// Returns [instance] with its stores limited to the declared keys of the
  /// micro app that [instanceName] names, or [instance] unchanged.
  T _scoped<T extends Object>(T instance, String? instanceName) {
    final declaredKeys = instanceName == null
        ? null
        : _storedKeys[instanceName];
    if (declaredKeys == null) return instance;
    final Object scoped = switch (instance) {
      final MicroAppContext context when T == MicroAppContext =>
        _isScoped(context.keyValueStore, declaredKeys) &&
                _isScoped(context.secureKeyValueStore, declaredKeys)
            ? context
            : context.copyWith(
                keyValueStore: _scopedStore(
                  context.keyValueStore,
                  declaredKeys,
                ),
                secureKeyValueStore: _scopedSecureStore(
                  context.secureKeyValueStore,
                  declaredKeys,
                ),
              ),
      final SecureKeyValueStore store when T == SecureKeyValueStore =>
        _scopedSecureStore(
          store,
          declaredKeys,
          existing: _contextUnder(instanceName!)?.secureKeyValueStore,
        ),
      final KeyValueStore store when T == KeyValueStore => _scopedStore(
        store,
        declaredKeys,
        existing: _contextUnder(instanceName!)?.keyValueStore,
      ),
      _ => instance,
    };
    return scoped as T;
  }

  /// Returns the context registered under [instanceName], or `null`.
  MicroAppContext? _contextUnder(String instanceName) =>
      _getIt.isRegistered<MicroAppContext>(instanceName: instanceName)
      ? _getIt.get<MicroAppContext>(instanceName: instanceName)
      : null;

  /// Whether [store] already accepts exactly [declaredKeys].
  bool _isScoped(KeyValueStore store, Set<String> declaredKeys) =>
      switch (store) {
        CoreScopedSecureKeyValueStore(declaredKeys: final keys) ||
        CoreScopedKeyValueStore(
          declaredKeys: final keys,
        ) => setEquals(keys, declaredKeys),
        _ => false,
      };

  /// Returns [store] limited to [declaredKeys]: [store] itself when it
  /// already is, [existing] when that limits [store] already, so both
  /// lookups return one instance, or a new scoped store.
  KeyValueStore _scopedStore(
    KeyValueStore store,
    Set<String> declaredKeys, {
    KeyValueStore? existing,
  }) {
    if (_isScoped(store, declaredKeys)) return store;
    if (existing is CoreScopedKeyValueStore &&
        identical(existing.backing, store) &&
        _isScoped(existing, declaredKeys)) {
      return existing;
    }
    return CoreScopedKeyValueStore(backing: store, declaredKeys: declaredKeys);
  }

  /// Returns [store] limited to [declaredKeys], as [_scopedStore] does.
  SecureKeyValueStore _scopedSecureStore(
    SecureKeyValueStore store,
    Set<String> declaredKeys, {
    SecureKeyValueStore? existing,
  }) {
    if (_isScoped(store, declaredKeys)) return store;
    if (existing is CoreScopedSecureKeyValueStore &&
        identical(existing.backing, store) &&
        _isScoped(existing, declaredKeys)) {
      return existing;
    }
    return CoreScopedSecureKeyValueStore(
      backing: store,
      declaredKeys: declaredKeys,
    );
  }

  /// Makes the other lookup agree with a context type that [registered]
  /// just replaced, with [CoreHostType.example] only.
  void _keepInSync<T extends Object>(T registered, String? instanceName) {
    if (_syncing ||
        hostType != CoreHostType.example ||
        !_isContextType<T>(instanceName)) {
      return;
    }
    final id = instanceName!;
    _syncing = true;
    try {
      if (registered is MicroAppContext) {
        registered.registerIn(this, instanceName: id, override: true);
        return;
      }
      final context = get<MicroAppContext>(instanceName: id);
      if (context == null) return;
      registerSingleton<MicroAppContext>(
        _withCapability<T>(context, registered),
        instanceName: id,
        override: true,
      );
    } finally {
      _syncing = false;
    }
  }

  /// Returns [context] with the field of type [T] set to [capability].
  MicroAppContext _withCapability<T extends Object>(
    MicroAppContext context,
    T capability,
  ) {
    final Object value = capability;
    return switch (T) {
      const (InterModuleCommunication) => context.copyWith(
        communication: value as InterModuleCommunication,
      ),
      const (ApiClient) => context.copyWith(apiClient: value as ApiClient),
      const (Analytics) => context.copyWith(analytics: value as Analytics),
      const (CrashReporter) => context.copyWith(
        crashReporter: value as CrashReporter,
      ),
      const (AppLogger) => context.copyWith(logger: value as AppLogger),
      const (FeatureFlags) => context.copyWith(
        featureFlags: value as FeatureFlags,
      ),
      const (KeyValueStore) => context.copyWith(
        keyValueStore: value as KeyValueStore,
      ),
      const (SecureKeyValueStore) => context.copyWith(
        secureKeyValueStore: value as SecureKeyValueStore,
      ),
      const (AppNavigator) => context.copyWith(
        navigator: value as AppNavigator,
      ),
      const (SessionContext) => context.copyWith(
        session: value as SessionContext,
      ),
      const (DevicePermissions) => context.copyWith(
        devicePermissions: value as DevicePermissions,
      ),
      const (AppInfo) => context.copyWith(appInfo: value as AppInfo),
      _ => context,
    };
  }
}
