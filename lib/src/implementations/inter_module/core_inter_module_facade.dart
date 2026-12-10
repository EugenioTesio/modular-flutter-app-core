import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:foundations/foundations.dart';

import '../../bootstrap/core_services.dart';
import '../../console/core_console.dart';
import '../../console/core_console_line.dart';
import '../../console/core_quoted_input_scrubber.dart';
import '../../exceptions/core_invalid_endpoint_payload_exception.dart';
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
///
/// Each [request] and [getWidget] logs an `inter-module` request record and
/// an answer record that share a call id: the address, the endpoint type,
/// the caller, the masked parameters, the status and error code, the
/// duration, and the masked data or `widget returned`.
///
/// Rules:
/// * A provider that throws gives the caller 500 with no details, and its
///   error goes to the crash reporter of the micro app that owns the
///   endpoint, or the host's, with reason [endpointFailedReason] and context
///   `{url, type}`. No parameter value or data is reported.
/// * In debug builds, data outside the payload rule is reported the same
///   way as a [CoreInvalidEndpointPayloadException], and the caller still
///   gets it unchanged.
/// * A call whose endpoint has a `traceName` is timed, and its answer
///   record ends with `trace: <name>`. The trace holds no values.
/// * The records of a call that a stub answers are marked `(stub)`.
final class CoreInterModuleFacade implements InterModuleCommunication {
  /// Creates a facade for one caller, over the registry that Core
  /// registered in `Injector.I`.
  ///
  /// Parameters:
  /// * [callerId] - Optional id of the calling micro app; `null` for the host.
  ///
  /// Reads the registry and the console once, so the facade stays tied to
  /// its own startup attempt; without a console it logs nothing. Throws an
  /// [InjectorNotInitializedException] when no injector is initialized.
  CoreInterModuleFacade({this.callerId})
    : registry = Injector.I.get<CoreInterModuleRegistry>()!,
      console = Injector.I.get<CoreConsole>();

  /// Registry that every facade of the bootstrap shares.
  final CoreInterModuleRegistry registry;

  /// Optional console that receives the `inter-module` records.
  final CoreConsole? console;

  /// Reason given with a provider's exception.
  static const endpointFailedReason = 'endpoint failed';

  /// Reason given with data outside the payload rule.
  static const invalidPayloadReason = 'invalid endpoint payload';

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
  }) async {
    const type = EndpointType.data;
    final record = _start(type, endpoint);
    final response = await registry.request(
      endpoint,
      onException: (error, stackTrace) =>
          _reportToOwner(type, endpoint.url, error, stackTrace),
    );
    final data = response.data;
    if (kDebugMode &&
        data != null &&
        !InterModuleValidator.isValidPayload(data)) {
      _reportToOwner(
        type,
        endpoint.url,
        CoreInvalidEndpointPayloadException(url: endpoint.url),
        StackTrace.current,
        reason: invalidPayloadReason,
      );
    }
    record?.answered(
      response,
      data: data == null ? null : 'data: ${CoreConsole.describeBody(data)}',
    );
    return response;
  }

  @override
  InterModuleCommunicationResponse<Widget> getWidget({
    required InterModuleEndpoint endpoint,
  }) {
    const type = EndpointType.widget;
    final record = _start(type, endpoint);
    final response = registry.getWidget(
      endpoint,
      onException: (error, stackTrace) =>
          _reportToOwner(type, endpoint.url, error, stackTrace),
    );
    record?.answered(
      response,
      data: response.data == null ? null : 'widget returned',
    );
    return response;
  }

  @override
  bool isRegistered({required String url, required EndpointType type}) =>
      registry.isRegistered(url, type);

  _CoreInterModuleRecord? _start(
    EndpointType type,
    InterModuleEndpoint endpoint,
  ) {
    final console = this.console;
    if (console == null) return null;
    final record = _CoreInterModuleRecord(
      console: console,
      owner: callerId ?? CoreConsoleLine.hostOwner,
      callId: console.nextCallId(),
      traceName: endpoint.traceName,
      isStub: registry.isStub(type, endpoint.url),
    );
    final params = endpoint.parameters.isEmpty
        ? ''
        : ' params: ${CoreConsole.describeBody(endpoint.parameters)}';
    record.emit(
      CoreConsoleDirection.sent,
      '${type.name} ${endpoint.url}$params',
    );
    return record;
  }

  // Reports to the crash reporter of the endpoint's owner, or the host's.
  // Reporting never fails the call.
  void _reportToOwner(
    EndpointType type,
    String url,
    Object error,
    StackTrace stackTrace, {
    String reason = endpointFailedReason,
  }) {
    try {
      final owner = registry.ownerOf(type, url);
      final reporter =
          (owner == null
              ? null
              : Injector.I.get<CrashReporter>(instanceName: owner)) ??
          Injector.I.get<CoreServices>()?.crashReporter;
      unawaited(
        reporter
            ?.recordError(
              CoreQuotedInputScrubber.scrub(error, stackTrace),
              stackTrace,
              reason: reason,
              context: {'url': url, 'type': type.name},
            )
            .catchError((Object _) {}),
      );
    } on Object {
      // Reporting is best effort: the caller already has its answer.
    }
  }
}

/// The `inter-module` records of one call.
final class _CoreInterModuleRecord {
  _CoreInterModuleRecord({
    required this.console,
    required this.owner,
    required this.callId,
    required this.traceName,
    required this.isStub,
  });

  final CoreConsole console;
  final String owner;
  final int callId;
  final String? traceName;
  final bool isStub;
  final Stopwatch _stopwatch = Stopwatch()..start();

  void emit(CoreConsoleDirection direction, String details) => console.emit(
    CoreConsoleLine(
      tag: CoreConsoleTag.interModule,
      owner: owner,
      callId: callId,
      direction: direction,
      details: details,
      marks: [if (isStub) CoreConsoleMark.stub],
    ),
  );

  /// Logs the answer record: the status, the error code, the duration, and
  /// [data], the described data, when there is any.
  void answered(
    InterModuleCommunicationResponse<Object?> response, {
    required String? data,
  }) {
    final details = StringBuffer('${response.statusCode}');
    if (response.errorCode case final String code) details.write(' $code');
    details.write(' in ${_stopwatch.elapsedMilliseconds} ms');
    if (data != null) details.write(' $data');
    if (traceName case final String name) details.write(' trace: $name');
    emit(CoreConsoleDirection.received, details.toString());
  }
}
