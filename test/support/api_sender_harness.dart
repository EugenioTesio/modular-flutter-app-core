// Harness over Core's request sender and a loopback server: it collects the
// console records and the warnings of each call.
import 'package:core/core.dart';
import 'package:core/src/console/core_console.dart';
import 'package:core/src/implementations/api/core_api_request_sender.dart';
import 'package:core/src/implementations/api/core_api_transport.dart';
import 'package:flutter_test/flutter_test.dart';

import 'loopback_server.dart';

/// Request sender over a loopback server, with what it printed.
final class ApiSenderHarness {
  ApiSenderHarness._(this.server, this.sender, this.records, this.warnings);

  /// The server the calls reach.
  final LoopbackServer server;

  /// The sender under test.
  final CoreApiRequestSender sender;

  /// Console records, in order.
  final List<String> records;

  /// Warnings, in order.
  final List<String> warnings;

  /// Starts a server and a sender with [apiHeaders], [interceptors], and
  /// [callTimeout], and closes both when the test ends.
  static Future<ApiSenderHarness> start({
    List<CoreApiHeader> apiHeaders = const [],
    List<ApiCallInterceptor> interceptors = const [],
    Duration callTimeout = const Duration(seconds: 30),
  }) async {
    final server = await LoopbackServer.start();
    final transport = CoreApiTransport();
    addTearDown(() async {
      transport.close();
      await server.close();
    });
    final records = <String>[];
    final warnings = <String>[];
    final sender = CoreApiRequestSender(
      transport: transport,
      baseUrl: server.baseUrl,
      callTimeout: callTimeout,
      apiHeaders: apiHeaders,
      interceptors: interceptors,
      console: CoreConsole(
        environment: AppInfoEnvironment.development,
        sink: records.add,
      ),
      onWarning: warnings.add,
    );
    return ApiSenderHarness._(server, sender, records, warnings);
  }

  /// Sends a GET to [path] as the accounts micro app.
  Future<Result<ApiResponse, ApiException>> get(String path) => sender.send(
    ApiRequest(method: ApiMethod.get, path: path),
    owner: 'accounts',
  );

  /// Returns the header [name] of the last request the server saw, case
  /// ignored, or `null`.
  String? lastHeader(String name) {
    final headers = server.requests.last.headers;
    for (final MapEntry(:key, :value) in headers.entries) {
      if (key.toLowerCase() == name.toLowerCase()) return value;
    }
    return null;
  }
}
