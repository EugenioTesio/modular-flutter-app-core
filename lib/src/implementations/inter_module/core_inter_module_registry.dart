import 'package:flutter/widgets.dart';
import 'package:foundations/foundations.dart';

/// Registration of one data endpoint: its declaration and its handler.
typedef CoreInterModuleDataRegistration = ({
  InterModuleEndpoint endpoint,
  InterModuleHandler handler,
});

/// Registration of one widget endpoint: its declaration and its factory.
typedef CoreInterModuleWidgetRegistration = ({
  InterModuleEndpoint endpoint,
  InterModuleWidgetFactory factory,
});

/// Registry that holds every endpoint of one bootstrap, one map per endpoint
/// type, keyed by address.
///
/// Built-in: Core creates one per bootstrap and shares it between the
/// per-caller facades, so every micro app reaches the same endpoints.
///
/// Rules:
/// * A second registration of an address in one map throws
///   [DuplicateEndpointException].
/// * Dispatch gives 404 for an address that isn't registered, then 400 for a
///   missing or `null` required parameter, without calling the provider, then
///   calls the provider. A provider that throws gives 500 with no details.
/// * Required parameters come from the provider's declaration, never the
///   caller's.
final class CoreInterModuleRegistry {
  final Map<String, CoreInterModuleDataRegistration> _data = {};
  final Map<String, CoreInterModuleWidgetRegistration> _widgets = {};

  /// Registers a data endpoint.
  ///
  /// Parameters:
  /// * [endpoint] - The provider's declaration, with its required parameters.
  /// * [handler] - Function that answers each call.
  ///
  /// Throws [DuplicateEndpointException] when the address is already
  /// registered as a data endpoint.
  void registerData(InterModuleEndpoint endpoint, InterModuleHandler handler) {
    if (_data.containsKey(endpoint.url)) {
      throw DuplicateEndpointException(
        url: endpoint.url,
        type: EndpointType.data,
      );
    }
    _data[endpoint.url] = (endpoint: endpoint, handler: handler);
  }

  /// Registers a widget endpoint.
  ///
  /// Parameters:
  /// * [endpoint] - The provider's declaration, with its required parameters.
  /// * [factory] - Function that builds the widget for each call.
  ///
  /// Throws [DuplicateEndpointException] when the address is already
  /// registered as a widget endpoint.
  void registerWidget(
    InterModuleEndpoint endpoint,
    InterModuleWidgetFactory factory,
  ) {
    if (_widgets.containsKey(endpoint.url)) {
      throw DuplicateEndpointException(
        url: endpoint.url,
        type: EndpointType.widget,
      );
    }
    _widgets[endpoint.url] = (endpoint: endpoint, factory: factory);
  }

  /// Whether an address is registered for an endpoint type. Never calls a
  /// provider.
  ///
  /// Parameters:
  /// * [url] - The address to look up.
  /// * [type] - The registry to look in.
  bool isRegistered(String url, EndpointType type) => switch (type) {
    EndpointType.data => _data.containsKey(url),
    EndpointType.widget => _widgets.containsKey(url),
  };

  /// Dispatches a data call.
  ///
  /// Parameters:
  /// * [call] - The caller's endpoint: the address and the parameters.
  ///
  /// Returns the provider's response, or an error response with status 404,
  /// 400, or 500. Never throws.
  Future<InterModuleCommunicationResponse<Map<String, Object?>>> request(
    InterModuleEndpoint call,
  ) async {
    final registration = _data[call.url];
    if (registration == null) return notRegistered();
    if (isMissingRequired(registration.endpoint, call.parameters)) {
      return missingParameters();
    }
    try {
      return await registration.handler(call.parameters);
    } on Object {
      return internalError();
    }
  }

  /// Dispatches a widget call.
  ///
  /// Parameters:
  /// * [call] - The caller's endpoint: the address and the parameters.
  ///
  /// Returns the provider's response, or an error response with status 404,
  /// 400, or 500. Never throws.
  InterModuleCommunicationResponse<Widget> getWidget(InterModuleEndpoint call) {
    final registration = _widgets[call.url];
    if (registration == null) return notRegistered();
    if (isMissingRequired(registration.endpoint, call.parameters)) {
      return missingParameters();
    }
    try {
      return registration.factory(call.parameters);
    } on Object {
      return internalError();
    }
  }

  /// Whether a call lacks a parameter that the declaration requires; a
  /// `null` value counts as missing, and an empty string doesn't.
  ///
  /// Parameters:
  /// * [declaration] - The provider's declaration.
  /// * [parameters] - The caller's parameters.
  static bool isMissingRequired(
    InterModuleEndpoint declaration,
    Map<String, Object?> parameters,
  ) => declaration.requiredParameters.any((name) => parameters[name] == null);

  /// Returns the 404 response for an address that isn't registered.
  static InterModuleCommunicationResponse<T> notRegistered<T>() =>
      InterModuleCommunicationResponse<T>.error(
        statusCode: InterModuleStatusCode.notFound,
        errorCode: InterModuleErrorCode.endpointNotRegistered,
      );

  /// Returns the 400 response for a missing required parameter.
  static InterModuleCommunicationResponse<T> missingParameters<T>() =>
      InterModuleCommunicationResponse<T>.error(
        statusCode: InterModuleStatusCode.badRequest,
        errorCode: InterModuleErrorCode.missingRequiredParameters,
      );

  /// Returns the 500 response for a provider that threw.
  static InterModuleCommunicationResponse<T> internalError<T>() =>
      const InterModuleCommunicationResponse.error(
        statusCode: InterModuleStatusCode.internalError,
      );
}
