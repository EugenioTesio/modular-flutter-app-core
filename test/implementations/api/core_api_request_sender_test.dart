// Feature: Core's API request sender classifies every outcome and never
// throws (contracts/api-client.md "Request sender" and "Exception classification";
// FR-050–FR-052).
import 'dart:io';

import 'package:core/core.dart';
import 'package:core/src/implementations/api/core_api_request_sender.dart';
import 'package:core/src/implementations/api/core_api_transport.dart';
import 'package:core/src/implementations/api/core_api_client.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/loopback_server.dart';

void main() {
  late LoopbackServer server;
  late CoreApiTransport transport;

  setUp(() async {
    server = await LoopbackServer.start();
    transport = CoreApiTransport();
  });

  tearDown(() async {
    transport.close();
    await server.close();
  });

  CoreApiClient clientFor(
    Uri baseUrl, {
    Duration callTimeout = const Duration(seconds: 30),
  }) {
    CoreTestHost.initInjector().registerCoreService(
      CoreApiRequestSender(
        transport: transport,
        baseUrl: baseUrl,
        callTimeout: callTimeout,
      ),
    );
    return CoreApiClient(owner: 'accounts');
  }

  group('Given a loopback server that answers with each status', () {
    final cases = <int, ApiExceptionType?>{
      200: null,
      204: null,
      302: null,
      400: ApiExceptionType.clientError,
      401: ApiExceptionType.unauthorized,
      404: ApiExceptionType.clientError,
      500: ApiExceptionType.serverError,
      503: ApiExceptionType.serverError,
    };
    for (final MapEntry(key: status, value: expected) in cases.entries) {
      test('When the answer is $status, '
          'Then the result is ${expected?.name ?? 'Ok'}', () async {
        // Given
        server.answer(
          '/status',
          LoopbackAnswer(
            status: status,
            body: status == 204 ? null : {'status': status},
            headers: status == 302 ? const {'location': '/status'} : const {},
          ),
        );
        final client = clientFor(server.baseUrl);

        // When
        final result = await client.get('/status');

        // Then
        switch (expected) {
          case null:
            expect(result, isA<Ok<ApiResponse, ApiException>>());
          case final type:
            final exception =
                (result as Err<ApiResponse, ApiException>).exception;
            expect(exception.type, type);
            expect(exception.statusCode, status);
            expect(exception.body, {'status': status});
        }
      });
    }
  });

  group('Given requests that break the rules', () {
    final invalid = <String, ApiRequest>{
      'a path without a leading slash': const ApiRequest(
        method: ApiMethod.get,
        path: 'accounts',
      ),
      'a header name with a space': const ApiRequest(
        method: ApiMethod.get,
        path: '/accounts',
        headers: {'Bad Name': 'x'},
      ),
      'a header value with a line break': const ApiRequest(
        method: ApiMethod.get,
        path: '/accounts',
        headers: {'X-Note': 'a\nb'},
      ),
      'a body that is not JSON-encodable': ApiRequest(
        method: ApiMethod.post,
        path: '/accounts',
        body: Object(),
      ),
      'a form-encoded body that is not a string map': const ApiRequest(
        method: ApiMethod.post,
        path: '/token',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {'count': 1},
      ),
    };
    for (final MapEntry(key: name, value: request) in invalid.entries) {
      test('When it sends $name, '
          'Then it returns invalidRequest and makes no call', () async {
        // Given
        final client = clientFor(server.baseUrl);

        // When
        final result = await client.send(request);

        // Then
        expect(
          result,
          const Err<ApiResponse, ApiException>(
            ApiException(type: ApiExceptionType.invalidRequest),
          ),
        );
        expect(server.requests, isEmpty);
      });
    }
  });

  group('Given a base address with a path', () {
    test('When /accounts is sent with query parameters, '
        'Then it goes under the base path, with the query encoded', () async {
      // Given
      server.answer('/v1/accounts', const LoopbackAnswer(body: []));
      final client = clientFor(server.baseUrl.replace(path: '/v1'));

      // When
      await client.get('/accounts', queryParams: const {'q': 'a b'});

      // Then
      final request = server.requests.single;
      expect(request.path, '/v1/accounts');
      expect(request.queryParams, {'q': 'a b'});
    });
  });

  group('Given a server slower than the call timeout', () {
    test('When the call runs, Then it returns timeout', () async {
      // Given
      server.answer(
        '/slow',
        const LoopbackAnswer(delay: Duration(milliseconds: 600)),
      );
      final client = clientFor(
        server.baseUrl,
        callTimeout: const Duration(milliseconds: 100),
      );

      // When
      final result = await client.get('/slow');

      // Then
      expect(
        (result as Err<ApiResponse, ApiException>).exception.type,
        ApiExceptionType.timeout,
      );
    });
  });

  group('Given an address where nothing listens', () {
    test('When the call runs, Then it returns noConnectivity', () async {
      // Given
      final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = closed.port;
      await closed.close();
      final client = clientFor(Uri.parse('http://127.0.0.1:$port'));

      // When
      final result = await client.get('/accounts');

      // Then
      expect(
        (result as Err<ApiResponse, ApiException>).exception.type,
        ApiExceptionType.noConnectivity,
      );
    });
  });

  group('Given bodies of each content type', () {
    test('When the body is JSON, Then it decodes to a map', () async {
      // Given
      server.answer('/json', const LoopbackAnswer(body: {'a': 1}));

      // When
      final result = await clientFor(server.baseUrl).get('/json');

      // Then
      expect((result as Ok<ApiResponse, ApiException>).value.body, {'a': 1});
    });

    test('When the body is text, Then it stays a String', () async {
      // Given
      server.answer(
        '/text',
        const LoopbackAnswer(body: 'hello', contentType: 'text/plain'),
      );

      // When
      final result = await clientFor(server.baseUrl).get('/text');

      // Then
      expect((result as Ok<ApiResponse, ApiException>).value.body, 'hello');
    });

    test('When the body is empty, Then it is null', () async {
      // Given
      server.answer('/empty', const LoopbackAnswer(status: 204));

      // When
      final result = await clientFor(server.baseUrl).get('/empty');

      // Then
      expect((result as Ok<ApiResponse, ApiException>).value.body, isNull);
    });

    test('When a JSON body does not decode, '
        'Then it returns invalidResponse with the status', () async {
      // Given
      server.answer('/broken', const LoopbackAnswer(body: '{not json'));

      // When
      final result = await clientFor(server.baseUrl).get('/broken');

      // Then
      expect(
        result,
        const Err<ApiResponse, ApiException>(
          ApiException(type: ApiExceptionType.invalidResponse, statusCode: 200),
        ),
      );
    });

    test('When a response repeats a header, '
        'Then its values are joined with a comma', () async {
      // Given
      server.answer(
        '/headers',
        const LoopbackAnswer(headers: {'x-tags': 'a, b'}),
      );

      // When
      final result = await clientFor(server.baseUrl).get('/headers');

      // Then
      final headers = (result as Ok<ApiResponse, ApiException>).value.headers;
      expect(headers['x-tags'], 'a, b');
    });
  });

  group('Given request bodies', () {
    test('When a map is posted, Then it is sent as JSON', () async {
      // Given
      server.answer('/accounts', const LoopbackAnswer(status: 201));

      // When
      await clientFor(server.baseUrl)
          .post('/accounts', body: const {'name': 'Savings'});

      // Then
      final request = server.requests.single;
      expect(request.jsonBody, {'name': 'Savings'});
      expect(request.headers['content-type'], startsWith('application/json'));
    });

    test('When a string map is posted under a form-encoded content type, '
        'Then it is sent form-encoded', () async {
      // Given
      server.answer('/token', const LoopbackAnswer());

      // When
      await clientFor(server.baseUrl).post(
        '/token',
        headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
        body: const {'grant_type': 'client_credentials', 'scope': 'a b'},
      );

      // Then
      expect(
        server.requests.single.body,
        'grant_type=client_credentials&scope=a+b',
      );
    });
  });
}
