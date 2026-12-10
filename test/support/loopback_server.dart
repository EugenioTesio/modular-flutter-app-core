// In-process HTTP server on the loopback address, so the real transport,
// headers, timeouts, and 401 flows run without mocks (research R24).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Answer that the server gives for one path.
final class LoopbackAnswer {
  /// Creates an answer.
  ///
  /// [body] is encoded as JSON unless it is a `String`. [delay] holds the
  /// answer back, and [dropConnection] closes the socket without answering.
  const LoopbackAnswer({
    this.status = 200,
    this.body,
    this.contentType = 'application/json',
    this.delay = Duration.zero,
    this.dropConnection = false,
    this.headers = const {},
  });

  /// HTTP status of the answer.
  final int status;

  /// Optional body: a `String` as it is, anything else as JSON.
  final Object? body;

  /// Content type of the answer.
  final String contentType;

  /// Time before the answer is sent.
  final Duration delay;

  /// Whether the connection is dropped instead of answered.
  final bool dropConnection;

  /// Extra response headers.
  final Map<String, String> headers;
}

/// Request that the server received.
final class LoopbackRequest {
  /// Creates a recorded request.
  const LoopbackRequest({
    required this.method,
    required this.path,
    required this.queryParams,
    required this.headers,
    required this.body,
  });

  /// HTTP method, such as `GET`.
  final String method;

  /// Path of the request, such as `/accounts`.
  final String path;

  /// Query parameters of the request.
  final Map<String, String> queryParams;

  /// Headers, with lower-case names; several values are joined with `, `.
  final Map<String, String> headers;

  /// Body as text; empty when there was none.
  final String body;

  /// Body decoded as JSON, or `null` when it is empty or not JSON.
  Object? get jsonBody {
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }
}

/// HTTP server on the loopback address whose answers a test scripts.
final class LoopbackServer {
  LoopbackServer._(this._server) {
    _server.listen(_handle);
  }

  /// Starts a server on a free loopback port.
  static Future<LoopbackServer> start() async =>
      LoopbackServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  final Map<String, List<LoopbackAnswer>> _answers = {};

  /// Every request received, in order.
  final List<LoopbackRequest> requests = [];

  /// Base address of the server, such as `http://127.0.0.1:53211`.
  Uri get baseUrl => Uri.parse('http://127.0.0.1:${_server.port}');

  /// Scripts the answer for [path]. Answers given in [then] follow, one per
  /// call, and the last one repeats.
  void answer(
    String path,
    LoopbackAnswer answer, {
    List<LoopbackAnswer> then = const [],
  }) => _answers[path] = [answer, ...then];

  /// Requests received for [path].
  List<LoopbackRequest> requestsTo(String path) =>
      requests.where((request) => request.path == path).toList();

  /// Stops the server.
  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final headers = <String, String>{};
    request.headers.forEach(
      (name, values) => headers[name.toLowerCase()] = values.join(', '),
    );
    final body = await utf8.decoder.bind(request).join();
    final path = request.uri.path;
    requests.add(
      LoopbackRequest(
        method: request.method,
        path: path,
        queryParams: request.uri.queryParameters,
        headers: headers,
        body: body,
      ),
    );
    final queue = _answers[path];
    final answer = queue == null || queue.isEmpty
        ? const LoopbackAnswer(status: 404, body: {'error': 'not scripted'})
        : (queue.length > 1 ? queue.removeAt(0) : queue.first);
    if (answer.delay > Duration.zero) await Future<void>.delayed(answer.delay);
    if (answer.dropConnection) {
      final socket = await request.response.detachSocket(writeHeaders: false);
      await socket.close();
      socket.destroy();
      return;
    }
    final response = request.response..statusCode = answer.status;
    response.headers.set(HttpHeaders.contentTypeHeader, answer.contentType);
    answer.headers.forEach(response.headers.set);
    final content = answer.body;
    if (content != null) {
      response.write(content is String ? content : jsonEncode(content));
    }
    await response.close();
  }
}
