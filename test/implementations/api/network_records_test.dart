// Feature: Each backend call logs a `network` request record and an outcome
// record that share a call id, with credentials masked, long bodies cut,
// and nothing printed by the HTTP library (FR-025; US2 scenarios 6 and 11).
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/console/core_console.dart';
import 'package:core/src/implementations/api/core_api_request_sender.dart';
import 'package:core/src/implementations/api/core_api_transport.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/loopback_server.dart';

void main() {
  late LoopbackServer server;
  late CoreApiTransport transport;
  late List<String> records;
  late List<String> printed;
  late CoreApiRequestSender sender;

  setUp(() async {
    server = await LoopbackServer.start();
    transport = CoreApiTransport();
    records = [];
    printed = [];
    sender = CoreApiRequestSender(
      transport: transport,
      baseUrl: server.baseUrl,
      callTimeout: const Duration(seconds: 30),
      apiHeaders: [
        CoreApiHeader(
          name: 'X-Device-Token',
          value: (method, uri) async => 'device-secret',
        ),
      ],
      console: CoreConsole(
        environment: AppInfoEnvironment.development,
        sink: records.add,
      ),
    );
  });

  tearDown(() async {
    transport.close();
    await server.close();
  });

  // Sends [request] inside a zone that collects every printed line.
  Future<Result<ApiResponse, ApiException>> send(ApiRequest request) =>
      runZoned(
        () => sender.send(request, owner: 'accounts'),
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => printed.add(line),
        ),
      );

  group('Given a loopback server that answers 200 with a body', () {
    setUp(
      () => server.answer(
        '/accounts',
        const LoopbackAnswer(status: 200, body: {'items': <Object>[]}),
      ),
    );

    test(
      'When a micro app sends a GET with a query, '
      'Then a request record and an outcome record share one call id',
      () async {
        // When
        await send(
          const ApiRequest(
            method: ApiMethod.get,
            path: '/accounts',
            queryParams: {'page': '2'},
            headers: {'Accept-Language': 'es'},
          ),
        );

        // Then
        expect(records, hasLength(2));
        expect(
          records.first,
          '[network #1] accounts sent GET /accounts query: {page: 2} '
          'headers: {Accept-Language: es, X-Device-Token: ***}',
        );
        expect(
          records.last,
          matches(
            RegExp(
              r'^\[network #1\] accounts received 200 in \d+ ms '
              r'body: \{items: \[\]\}$',
            ),
          ),
        );
      },
    );

    test('When a call carries credentials in headers and body, '
        'Then the request record masks them', () async {
      // When
      await send(
        const ApiRequest(
          method: ApiMethod.post,
          path: '/accounts',
          headers: {'Authorization': 'Bearer abc'},
          body: {
            'cardId': 7,
            'pin': '1234',
            'nested': {'token': 'xyz'},
          },
        ),
      );

      // Then
      final request = records.first;
      expect(request, contains('Authorization: ***'));
      expect(request, contains('X-Device-Token: ***'));
      expect(
        request,
        contains('body: {cardId: 7, pin: ***, nested: {token: ***}}'),
      );
      expect(request, isNot(contains('1234')));
      expect(request, isNot(contains('device-secret')));
    });

    test('When a call is made, '
        "Then no line reaches the zone's print hook", () async {
      // When
      await send(const ApiRequest(method: ApiMethod.get, path: '/accounts'));

      // Then
      expect(printed, isEmpty);
    });
  });

  group('Given a body over 1,000 characters', () {
    test('When it is sent and answered, '
        'Then both records cut it and count the characters left out', () async {
      // Given
      final long = 'x' * 1500;
      server.answer('/notes', LoopbackAnswer(status: 200, body: {'n': long}));

      // When
      await send(
        ApiRequest(method: ApiMethod.post, path: '/notes', body: {'n': long}),
      );

      // Then
      for (final record in records) {
        expect(record, matches(RegExp(r'… \(\+\d+ chars\)$')));
      }
    });
  });

  group('Given a call that fails', () {
    test('When the server answers 503, '
        'Then the outcome shows the status and the duration', () async {
      // Given
      server.answer('/down', const LoopbackAnswer(status: 503));

      // When
      await send(const ApiRequest(method: ApiMethod.get, path: '/down'));

      // Then
      expect(
        records.last,
        matches(RegExp(r'^\[network #1\] accounts received 503 in \d+ ms$')),
      );
    });

    test(
      'When the request is invalid, '
      'Then the request record and an invalidRequest outcome are logged',
      () async {
        // When
        await send(const ApiRequest(method: ApiMethod.get, path: 'no-slash'));

        // Then
        expect(records.first, '[network #1] accounts sent GET no-slash');
        expect(
          records.last,
          matches(
            RegExp(
              r'^\[network #1\] accounts received invalidRequest in \d+ ms$',
            ),
          ),
        );
      },
    );

    test('When two calls run, Then each pair has its own call id', () async {
      // Given
      server.answer('/accounts', const LoopbackAnswer(status: 200));

      // When
      await send(const ApiRequest(method: ApiMethod.get, path: '/accounts'));
      await send(const ApiRequest(method: ApiMethod.get, path: '/accounts'));

      // Then
      expect(
        [for (final record in records) record.substring(0, 12)],
        ['[network #1]', '[network #1]', '[network #2]', '[network #2]'],
      );
    });
  });
}
