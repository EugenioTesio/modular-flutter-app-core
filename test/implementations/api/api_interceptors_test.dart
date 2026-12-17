// Feature: The host's API call interceptors run in order around each call:
// onRequest before it is sent, and onError when a sent call fails, with at
// most one retry. Each decides through its handler.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/api_sender_harness.dart';
import '../../support/loopback_server.dart';

typedef _OnRequest =
    Future<void> Function(ApiCall call, ApiCallRequestHandler handler);
typedef _OnError =
    Future<void> Function(
      ApiCall call,
      ApiException exception,
      ApiCallErrorHandler handler,
    );

/// Interceptor that logs each run in [journal], then runs [request] or
/// [error], or passes the call or the exception on when they are `null`.
final class _Interceptor implements ApiCallInterceptor {
  _Interceptor(this.name, this.journal, {this.request, this.error});

  final String name;
  final List<String> journal;
  final _OnRequest? request;
  final _OnError? error;

  @override
  Future<void> onRequest(ApiCall call, ApiCallRequestHandler handler) async {
    journal.add('$name.onRequest');
    final body = request;
    if (body == null) {
      handler.next(call);
      return;
    }
    await body(call, handler);
  }

  @override
  Future<void> onError(
    ApiCall call,
    ApiException exception,
    ApiCallErrorHandler handler,
  ) async {
    journal.add('$name.onError');
    final body = error;
    if (body == null) {
      handler.next(exception);
      return;
    }
    await body(call, exception, handler);
  }
}

ApiException _exceptionOf(Result<ApiResponse, ApiException> result) =>
    (result as Err<ApiResponse, ApiException>).exception;

void main() {
  group('Given two interceptors after an API header', () {
    test('When a call is made, Then they run in order, after the headers, '
        'and the second sees what the first set', () async {
      // Given
      final journal = <String>[];
      String? seenBySecond;
      String? headerSeen;
      final harness = await ApiSenderHarness.start(
        apiHeaders: [
          CoreApiHeader(
            name: 'X-Device-Id',
            value: (method, address) async => 'device-7',
          ),
        ],
        interceptors: [
          _Interceptor(
            'first',
            journal,
            request: (call, handler) async {
              headerSeen = call.headers['x-device-id'];
              call.headers['Authorization'] = 'Bearer token-1';
              handler.next(call);
            },
          ),
          _Interceptor(
            'second',
            journal,
            request: (call, handler) async {
              seenBySecond = call.headers['authorization'];
              handler.next(call);
            },
          ),
        ],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

      // When
      await harness.get('/accounts');

      // Then
      expect(journal, ['first.onRequest', 'second.onRequest']);
      expect(headerSeen, 'device-7');
      expect(seenBySecond, 'Bearer token-1');
      expect(harness.lastHeader('Authorization'), 'Bearer token-1');
    });
  });

  group('Given an interceptor that goes on with a new call', () {
    test('When a call is made, Then the new call is the one sent', () async {
      // Given
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'replacing',
            [],
            request: (call, handler) async => handler.next(
              ApiCall(
                method: call.method,
                uri: call.uri,
                owner: call.owner,
                headers: {...call.headers, 'X-Replaced': 'yes'},
              ),
            ),
          ),
        ],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

      // When
      await harness.get('/accounts');

      // Then
      expect(harness.lastHeader('X-Replaced'), 'yes');
    });
  });

  group('Given an interceptor that rejects the call', () {
    test('When a call is made, Then nothing is sent, no later interceptor '
        'runs, onError never runs, and the caller gets that exception', () async {
      // Given
      final journal = <String>[];
      const refused = ApiException(type: ApiExceptionType.unauthorized);
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'refusing',
            journal,
            request: (call, handler) async => handler.reject(refused),
          ),
          _Interceptor('later', journal),
        ],
      );

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(result, const Err<ApiResponse, ApiException>(refused));
      expect(journal, ['refusing.onRequest']);
      expect(harness.server.requests, isEmpty);
    });
  });

  group('Given an interceptor that resolves the call', () {
    test('When a call is made, Then nothing is sent, no later interceptor '
        'runs, and the caller gets that response', () async {
      // Given
      final journal = <String>[];
      const cached = ApiResponse(statusCode: 200, body: {'cached': true});
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'caching',
            journal,
            request: (call, handler) async => handler.resolve(cached),
          ),
          _Interceptor('later', journal),
        ],
      );

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(result, const Ok<ApiResponse, ApiException>(cached));
      expect(journal, ['caching.onRequest']);
      expect(harness.server.requests, isEmpty);
    });
  });

  group('Given an interceptor that throws in onRequest', () {
    test('When a call is made, Then it stops with unknown, and the warning '
        "names the interceptor, never the error's message", () async {
      // Given
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'throwing',
            [],
            request: (call, handler) async => throw StateError('pin 1234'),
          ),
        ],
      );

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(_exceptionOf(result).type, ApiExceptionType.unknown);
      expect(harness.server.requests, isEmpty);
      expect(harness.warnings.single, contains('_Interceptor'));
      expect(harness.warnings.single, isNot(contains('1234')));
    });
  });

  group('Given an interceptor that returns without a decision', () {
    test('When a call is made, Then it stops with unknown and Core warns, '
        'naming the interceptor', () async {
      // Given
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor('silent', [], request: (call, handler) async {}),
        ],
      );

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(_exceptionOf(result).type, ApiExceptionType.unknown);
      expect(harness.server.requests, isEmpty);
      expect(harness.warnings.single, contains('_Interceptor gave no decision'));
    });
  });

  group('Given an interceptor that decides twice', () {
    test('When a call is made, Then the first decision counts, '
        'and the second is ignored with a warning', () async {
      // Given
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'twice',
            [],
            request: (call, handler) async {
              handler
                ..next(call)
                ..reject(
                  const ApiException(type: ApiExceptionType.unauthorized),
                );
            },
          ),
        ],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(result, isA<Ok<ApiResponse, ApiException>>());
      expect(harness.server.requests, hasLength(1));
      expect(harness.warnings.single, contains('ignored'));
    });
  });

  group('Given an interceptor that sets a header', () {
    test('When the call is recorded, Then the header shows as ***', () async {
      // Given
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'signing',
            [],
            request: (call, handler) async {
              call.headers['X-Signature'] = 'sig-value';
              handler.next(call);
            },
          ),
        ],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(body: {}));

      // When
      await harness.get('/accounts');

      // Then
      expect(harness.records.first, contains('X-Signature: ***'));
      expect(harness.records.join('\n'), isNot(contains('sig-value')));
    });
  });

  group('Given two interceptors and a server that answers 500', () {
    test('When a call is made, Then both onError run in order, the second '
        'sees what the first passed on, and the caller gets it', () async {
      // Given
      final journal = <String>[];
      ApiException? seenBySecond;
      const replaced = ApiException(type: ApiExceptionType.serverError);
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'first',
            journal,
            error: (call, exception, handler) async => handler.next(replaced),
          ),
          _Interceptor(
            'second',
            journal,
            error: (call, exception, handler) async {
              seenBySecond = exception;
              handler.next(exception);
            },
          ),
        ],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(status: 500));

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(journal, [
        'first.onRequest',
        'second.onRequest',
        'first.onError',
        'second.onError',
      ]);
      expect(seenBySecond, same(replaced));
      expect(result, const Err<ApiResponse, ApiException>(replaced));
    });
  });

  group('Given an interceptor that resolves a failed call', () {
    test('When the server answers 404, '
        'Then the caller gets the response instead', () async {
      // Given
      const fallback = ApiResponse(statusCode: 200, body: []);
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'fallback',
            [],
            error: (call, exception, handler) async =>
                handler.resolve(fallback),
          ),
        ],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(status: 404));

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(result, const Ok<ApiResponse, ApiException>(fallback));
    });
  });

  group('Given an interceptor that rejects a failed call', () {
    test('When the server answers 500, '
        'Then later interceptors skip onError and the caller gets the '
        'rejection', () async {
      // Given
      final journal = <String>[];
      const rejection = ApiException(type: ApiExceptionType.clientError);
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'rejecting',
            journal,
            error: (call, exception, handler) async =>
                handler.reject(rejection),
          ),
          _Interceptor('later', journal),
        ],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(status: 500));

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(result, const Err<ApiResponse, ApiException>(rejection));
      expect(journal.where((entry) => entry.endsWith('.onError')), [
        'rejecting.onError',
      ]);
    });
  });

  group('Given an interceptor that renews its token on a 401 and retries', () {
    late ApiSenderHarness harness;
    late List<String> journal;
    late List<bool> retriesSeen;

    setUp(() async {
      journal = <String>[];
      retriesSeen = <bool>[];
      var token = 'token-1';
      harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'auth',
            journal,
            request: (call, handler) async {
              retriesSeen.add(call.isRetry);
              call.headers['Authorization'] = 'Bearer $token';
              handler.next(call);
            },
            error: (call, exception, handler) async {
              if (exception.type == ApiExceptionType.unauthorized) {
                token = 'token-2';
                handler.retry();
              } else {
                handler.next(exception);
              }
            },
          ),
          _Interceptor('later', journal),
        ],
      );
      harness.server.answer(
        '/accounts',
        const LoopbackAnswer(status: 401),
        then: [
          const LoopbackAnswer(body: {'ok': true}),
        ],
      );
    });

    test('When a call is made, Then it is sent again once with the new '
        'token, and the caller gets the retry\'s answer', () async {
      // When
      final result = await harness.get('/accounts');

      // Then
      expect(result, isA<Ok<ApiResponse, ApiException>>());
      expect(harness.server.requests, hasLength(2));
      expect(harness.lastHeader('Authorization'), 'Bearer token-2');
      expect(retriesSeen, [false, true]);
      expect(journal, [
        'auth.onRequest',
        'later.onRequest',
        'auth.onError',
        'auth.onRequest',
        'later.onRequest',
      ]);
    });

    test('When the call is recorded, Then each sending has a request record '
        'under the same call id, the second marked as a retry, with the '
        'token masked', () async {
      // When
      await harness.get('/accounts');

      // Then
      final sent = harness.records
          .where((record) => record.contains(' sent '))
          .toList();
      expect(sent, hasLength(2));
      expect(sent.first, isNot(contains('(retry)')));
      expect(sent.last, contains('(retry)'));
      final callId = RegExp(r'#\d+').firstMatch(sent.first)!.group(0);
      expect(sent.last, contains('$callId]'));
      expect(harness.records.join('\n'), isNot(contains('token-')));
    });
  });

  group('Given an interceptor that asks for a retry every time', () {
    test('When the server always answers 401, Then the call is sent twice '
        'only, Core warns, and the caller gets unauthorized', () async {
      // Given
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'retrying',
            [],
            error: (call, exception, handler) async => handler.retry(),
          ),
        ],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(status: 401));

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(harness.server.requests, hasLength(2));
      expect(_exceptionOf(result).type, ApiExceptionType.unauthorized);
      expect(harness.warnings.single, contains('second retry'));
    });
  });

  group('Given an interceptor with onError and a request with an invalid '
      'path', () {
    test('When the call is made, Then it fails with invalidRequest and '
        'no interceptor runs', () async {
      // Given
      final journal = <String>[];
      final harness = await ApiSenderHarness.start(
        interceptors: [_Interceptor('watching', journal)],
      );

      // When
      final result = await harness.get('accounts');

      // Then
      expect(_exceptionOf(result).type, ApiExceptionType.invalidRequest);
      expect(journal, isEmpty);
    });
  });

  group('Given a server slower than the call timeout', () {
    test('When a call is made, Then onError sees timeout', () async {
      // Given
      ApiException? seen;
      final harness = await ApiSenderHarness.start(
        callTimeout: const Duration(milliseconds: 200),
        interceptors: [
          _Interceptor(
            'watching',
            [],
            error: (call, exception, handler) async {
              seen = exception;
              handler.next(exception);
            },
          ),
        ],
      );
      harness.server.answer(
        '/accounts',
        const LoopbackAnswer(delay: Duration(seconds: 2)),
      );

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(seen?.type, ApiExceptionType.timeout);
      expect(_exceptionOf(result).type, ApiExceptionType.timeout);
    });
  });

  group('Given an interceptor that throws in onError', () {
    test('When the server answers 500, Then the call stops with unknown, '
        "and the warning never holds the error's message", () async {
      // Given
      final harness = await ApiSenderHarness.start(
        interceptors: [
          _Interceptor(
            'throwing',
            [],
            error: (call, exception, handler) async =>
                throw StateError('pin 1234'),
          ),
        ],
      );
      harness.server.answer('/accounts', const LoopbackAnswer(status: 500));

      // When
      final result = await harness.get('/accounts');

      // Then
      expect(_exceptionOf(result).type, ApiExceptionType.unknown);
      expect(harness.warnings.single, contains('_Interceptor failed'));
      expect(harness.warnings.single, isNot(contains('1234')));
    });
  });
}
