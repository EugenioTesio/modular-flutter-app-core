import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:foundations/foundations.dart';

/// Stand-in for an endpoint of a micro app that an example doesn't include.
///
/// Use this in a micro app's example, through the `stubs` parameter of
/// Core's configuration, so the micro app's calls to other micro apps get an
/// answer without those micro apps in the build.
///
/// This is **not** allowed in production: Core stops startup when the
/// production environment has any stub.
///
/// Built-in: Core registers stubs as host endpoints, so they follow the same
/// dispatch rules as real providers: a missing required parameter gives 400
/// `missing_required_parameters` without asking the stub. Core marks their
/// console records `(stub)`. A stub at an address that an included micro app
/// declares stops startup with a [DuplicateEndpointException].
///
/// The class is `sealed`: a stub is a [CoreInterModuleStubDataEndpoint] or a
/// [CoreInterModuleStubWidgetEndpoint].
///
/// Usage from a micro app example:
/// ```dart
/// stubs: [
///   CoreInterModuleStubDataEndpoint.fixed(
///     url: '/accounts/v1/balances',
///     requiredParameters: {'accountId'},
///     response: InterModuleCommunicationResponse.success({'balance': 120.5}),
///   ),
/// ],
/// ```
@immutable
sealed class CoreInterModuleStubEndpoint {
  const CoreInterModuleStubEndpoint({
    required this.url,
    required this.requiredParameters,
  });

  /// Address the stub answers at, such as `/accounts/v1/balances`.
  ///
  /// It follows the endpoint address rules, `/<microAppId>/v<N>/<name>`.
  final String url;

  /// Parameter names that every caller must send, checked before the stub
  /// answers.
  final Set<String> requiredParameters;

  /// Registry, data or UI, that the stub is registered in.
  EndpointType get type;

  /// Address and required parameter names of the stub, as a provider
  /// declares them.
  InterModuleEndpoint get endpoint =>
      InterModuleEndpoint(url: url, requiredParameters: requiredParameters);
}

/// Stub for a data endpoint.
///
/// Use this to give a micro app's example the data that another micro app
/// would return, fixed or computed from the parameters.
///
/// Built-in: Core logs the parameters it received and the answer it gave,
/// once, marked `(stub)`.
///
/// Rules:
/// * The answer's data follows the payload rule (see
///   [InterModuleValidator.isValidPayload]), like a real provider's.
///
/// Usage from a micro app example:
/// ```dart
/// CoreInterModuleStubDataEndpoint.computed(
///   url: '/accounts/v1/balances',
///   requiredParameters: {'accountId'},
///   answer: (parameters) => InterModuleCommunicationResponse.success({
///     'accountId': parameters['accountId'],
///     'balance': 120.5,
///   }),
/// ),
/// ```
final class CoreInterModuleStubDataEndpoint extends CoreInterModuleStubEndpoint
    implements DataEndpointProvider {
  /// Creates a stub that always gives the same answer.
  ///
  /// Parameters:
  /// * [url] - The address the stub answers at.
  /// * [requiredParameters] - Optional parameter names every caller must
  ///   send; defaults to none.
  /// * [response] - The answer given to every call.
  const CoreInterModuleStubDataEndpoint.fixed({
    required super.url,
    super.requiredParameters = const {},
    required InterModuleCommunicationResponse<Map<String, Object?>>
    this.response,
  }) : answer = null;

  /// Creates a stub whose answer is computed from the parameters.
  ///
  /// Parameters:
  /// * [url] - The address the stub answers at.
  /// * [requiredParameters] - Optional parameter names every caller must
  ///   send; defaults to none.
  /// * [answer] - Function that gives the answer for one call's parameters,
  ///   at once or later.
  const CoreInterModuleStubDataEndpoint.computed({
    required super.url,
    super.requiredParameters = const {},
    required FutureOr<InterModuleCommunicationResponse<Map<String, Object?>>>
    Function(Map<String, Object?> parameters)
    this.answer,
  }) : response = null;

  /// Optional answer given to every call; `null` for a computed stub.
  final InterModuleCommunicationResponse<Map<String, Object?>>? response;

  /// Optional function that computes the answer from a call's parameters;
  /// `null` for a fixed stub.
  final FutureOr<InterModuleCommunicationResponse<Map<String, Object?>>>
  Function(Map<String, Object?> parameters)?
  answer;

  @override
  EndpointType get type => EndpointType.data;

  /// Answers one call with the fixed response, or with the one computed from
  /// [parameters].
  ///
  /// Parameters:
  /// * [parameters] - The values the caller sent.
  ///
  /// A computed answer that throws makes the call fail with
  /// [InterModuleStatusCode.internalError], as for a real provider.
  @override
  Future<InterModuleCommunicationResponse<Map<String, Object?>>> handle(
    Map<String, Object?> parameters,
  ) async {
    final compute = answer;
    return compute == null ? response! : await compute(parameters);
  }

  @override
  String toString() => 'CoreInterModuleStubDataEndpoint($url)';
}

/// Stub for a widget endpoint.
///
/// Use this to show, in a micro app's example, the UI that another micro app
/// would provide, such as a placeholder card.
///
/// Built-in: Core logs the parameters it received and `widget returned`,
/// once, marked `(stub)`.
///
/// Usage from a micro app example:
/// ```dart
/// CoreInterModuleStubWidgetEndpoint.fixed(
///   url: '/cards/v1/home-banner',
///   response: InterModuleCommunicationResponse.success(
///     DsInlineMessage(message: 'Cards banner'),
///   ),
/// ),
/// ```
final class CoreInterModuleStubWidgetEndpoint
    extends CoreInterModuleStubEndpoint
    implements WidgetEndpointProvider {
  /// Creates a stub that always returns the same widget.
  ///
  /// Parameters:
  /// * [url] - The address the stub answers at.
  /// * [requiredParameters] - Optional parameter names every caller must
  ///   send; defaults to none.
  /// * [response] - The answer given to every call.
  const CoreInterModuleStubWidgetEndpoint.fixed({
    required super.url,
    super.requiredParameters = const {},
    required InterModuleCommunicationResponse<Widget> this.response,
  }) : answer = null;

  /// Creates a stub whose widget is computed from the parameters.
  ///
  /// Parameters:
  /// * [url] - The address the stub answers at.
  /// * [requiredParameters] - Optional parameter names every caller must
  ///   send; defaults to none.
  /// * [answer] - Function that gives the answer for one call's
  ///   parameters, synchronously.
  const CoreInterModuleStubWidgetEndpoint.computed({
    required super.url,
    super.requiredParameters = const {},
    required InterModuleCommunicationResponse<Widget> Function(
      Map<String, Object?> parameters,
    )
    this.answer,
  }) : response = null;

  /// Optional answer given to every call; `null` for a computed stub.
  final InterModuleCommunicationResponse<Widget>? response;

  /// Optional function that computes the answer from a call's parameters;
  /// `null` for a fixed stub.
  final InterModuleCommunicationResponse<Widget> Function(
    Map<String, Object?> parameters,
  )?
  answer;

  @override
  EndpointType get type => EndpointType.widget;

  /// Builds the widget for one call, the fixed one or the one computed from
  /// [parameters].
  ///
  /// Parameters:
  /// * [parameters] - The values the caller sent.
  ///
  /// A computed answer that throws makes the call fail with
  /// [InterModuleStatusCode.internalError], as for a real provider.
  @override
  InterModuleCommunicationResponse<Widget> build(
    Map<String, Object?> parameters,
  ) {
    final compute = answer;
    return compute == null ? response! : compute(parameters);
  }

  @override
  String toString() => 'CoreInterModuleStubWidgetEndpoint($url)';
}
