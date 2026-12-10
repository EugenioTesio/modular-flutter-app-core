import 'package:flutter/widgets.dart';
import 'package:foundations/foundations.dart';

import 'core_inter_module_registry.dart';

/// Inter-module communication bound to one caller, over the shared
/// [CoreInterModuleRegistry].
///
/// Use this only inside Core, after Core registered the registry in
/// `Injector.I` for the startup attempt.
///
/// Built-in: Core gives each micro app its own facade as its
/// [MicroAppContext.communication], and keeps one for the host, so every
/// call is attributed to its caller.
final class CoreInterModuleFacade implements InterModuleCommunication {
  /// Creates a facade for one caller, over the registry that Core
  /// registered in `Injector.I`.
  ///
  /// Parameters:
  /// * [callerId] - Optional id of the calling micro app; `null` for the host.
  ///
  /// Reads the registry once, so the facade stays tied to its own startup
  /// attempt. Throws an [InjectorNotInitializedException] when no injector
  /// is initialized.
  CoreInterModuleFacade({this.callerId})
    : registry = Injector.I.get<CoreInterModuleRegistry>()!;

  /// Registry that every facade of the bootstrap shares.
  final CoreInterModuleRegistry registry;

  /// Optional id of the calling micro app; `null` for the host.
  final String? callerId;

  @override
  void register({
    required InterModuleEndpoint endpoint,
    required InterModuleHandler handler,
  }) => registry.registerData(endpoint, handler);

  @override
  void registerWidget({
    required InterModuleEndpoint endpoint,
    required InterModuleWidgetFactory factory,
  }) => registry.registerWidget(endpoint, factory);

  @override
  Future<InterModuleCommunicationResponse<Map<String, Object?>>> request({
    required InterModuleEndpoint endpoint,
  }) => registry.request(endpoint);

  @override
  InterModuleCommunicationResponse<Widget> getWidget({
    required InterModuleEndpoint endpoint,
  }) => registry.getWidget(endpoint);

  @override
  bool isRegistered({required String url, required EndpointType type}) =>
      registry.isRegistered(url, type);
}
