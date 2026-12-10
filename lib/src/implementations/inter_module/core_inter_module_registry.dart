import 'package:flutter/widgets.dart';
import 'package:foundations/foundations.dart';

import '../../exceptions/core_endpoint_registration_closed_exception.dart';

/// Registration of one data endpoint: its declaration and its handler.
typedef CoreInterModuleDataRegistration = ({
  InterModuleEndpoint endpoint,
  InterModuleHandler handler,
});

/// Address of an endpoint in one registry: its type and its URL.
typedef CoreInterModuleAddress = (EndpointType type, String url);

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
/// * A provider that throws is handed to the dispatch's `onException`, so
///   the facade can report it to the endpoint's owner.
/// * Once [close] runs, every registration throws
///   [CoreEndpointRegistrationClosedException] and changes nothing.
final class CoreInterModuleRegistry {
  /// Creates an empty registry.
  ///
  /// Parameters:
  /// * [owners] - Optional micro app id that owns each address; an address
  ///   missing here belongs to the host. Defaults to none.
  /// * [stubs] - Optional addresses that a stub answers; defaults to none.
  CoreInterModuleRegistry({this.owners = const {}, this.stubs = const {}});

  /// Micro app id that owns each address; an address missing here belongs
  /// to the host.
  final Map<CoreInterModuleAddress, String> owners;

  /// Addresses that a stub answers.
  final Set<CoreInterModuleAddress> stubs;

  bool _isClosed = false;

  /// Whether registration has ended.
  bool get isClosed => _isClosed;

  /// Ends registration: every later [registerData] and [registerWidget]
  /// throws [CoreEndpointRegistrationClosedException]. Calling it again does
  /// nothing.
  void close() => _isClosed = true;

  /// Returns the micro app id that owns [url] of [type], or `null` for the
  /// host.
  ///
  /// Parameters:
  /// * [type] - The registry the address is in.
  /// * [url] - The address.
  String? ownerOf(EndpointType type, String url) => owners[(type, url)];

  /// Whether a stub answers [url] of [type].
  ///
  /// Parameters:
  /// * [type] - The registry the address is in.
  /// * [url] - The address.
  bool isStub(EndpointType type, String url) => stubs.contains((type, url));

  final Map<String, CoreInterModuleDataRegistration> _data = {};
  final Map<String, CoreInterModuleWidgetRegistration> _widgets = {};

  /// Registers a data endpoint.
  ///
  /// Parameters:
  /// * [endpoint] - The provider's declaration, with its required parameters.
  /// * [handler] - Function that answers each call.
  ///
  /// Throws [CoreEndpointRegistrationClosedException] after [close], and
  /// [DuplicateEndpointException] when the address is already registered as
  /// a data endpoint.
  void registerData(InterModuleEndpoint endpoint, InterModuleHandler handler) {
    _checkOpen(endpoint.url, EndpointType.data);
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
  /// Throws [CoreEndpointRegistrationClosedException] after [close], and
  /// [DuplicateEndpointException] when the address is already registered as
  /// a widget endpoint.
  void registerWidget(
    InterModuleEndpoint endpoint,
    InterModuleWidgetFactory factory,
  ) {
    _checkOpen(endpoint.url, EndpointType.widget);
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

  void _checkOpen(String url, EndpointType type) {
    if (_isClosed) {
      throw CoreEndpointRegistrationClosedException(url: url, type: type);
    }
  }

  /// Dispatches a data call.
  ///
  /// Parameters:
  /// * [call] - The caller's endpoint: the address and the parameters.
  /// * [onException] - Optional function that receives what a provider
  ///   threw.
  ///
  /// Returns the provider's response, or an error response with status 404,
  /// 400, or 500. Never throws.
  Future<InterModuleCommunicationResponse<Map<String, Object?>>> request(
    InterModuleEndpoint call, {
    void Function(Object error, StackTrace stackTrace)? onException,
  }) async {
    final registration = _data[call.url];
    if (registration == null) return notRegistered();
    if (isMissingRequired(registration.endpoint, call.parameters)) {
      return missingParameters();
    }
    try {
      return await registration.handler(call.parameters);
    } on Object catch (error, stackTrace) {
      onException?.call(error, stackTrace);
      return internalError();
    }
  }

  /// Dispatches a widget call.
  ///
  /// Parameters:
  /// * [call] - The caller's endpoint: the address and the parameters.
  /// * [onException] - Optional function that receives what a provider
  ///   threw.
  ///
  /// Returns the provider's response, or an error response with status 404,
  /// 400, or 500. Never throws.
  InterModuleCommunicationResponse<Widget> getWidget(
    InterModuleEndpoint call, {
    void Function(Object error, StackTrace stackTrace)? onException,
  }) {
    final registration = _widgets[call.url];
    if (registration == null) return notRegistered();
    if (isMissingRequired(registration.endpoint, call.parameters)) {
      return missingParameters();
    }
    try {
      return registration.factory(call.parameters);
    } on Object catch (error, stackTrace) {
      onException?.call(error, stackTrace);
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
