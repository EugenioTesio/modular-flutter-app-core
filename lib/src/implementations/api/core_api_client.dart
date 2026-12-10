import 'package:foundations/foundations.dart';

import 'core_api_request_sender.dart';

/// API client bound to one caller, over the shared [CoreApiRequestSender].
///
/// Use this only inside Core, after Core registered the request sender in
/// `Injector.I` for the startup attempt.
///
/// Built-in: Core gives each micro app its own as its
/// [MicroAppContext.apiClient], so every call names its caller. Foundations'
/// shortcuts, such as `get` and `post`, work on it unchanged.
final class CoreApiClient implements ApiClient {
  /// Creates a client for one caller, over the request sender that Core
  /// registered in `Injector.I`.
  ///
  /// Parameters:
  /// * [owner] - Optional id of the calling micro app; `null` for the host.
  ///
  /// Reads the request sender once, so the client stays tied to its own
  /// startup attempt. Throws an [InjectorNotInitializedException] when no
  /// injector is initialized.
  CoreApiClient({this.owner})
    : requestSender = Injector.I.get<CoreApiRequestSender>()!;

  /// Request sender that every client of the bootstrap shares.
  final CoreApiRequestSender requestSender;

  /// Optional id of the calling micro app; `null` for the host.
  final String? owner;

  @override
  Future<Result<ApiResponse, ApiException>> send(ApiRequest request) =>
      requestSender.send(request, owner: owner);
}
