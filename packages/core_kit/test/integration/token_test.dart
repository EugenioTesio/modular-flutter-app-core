// Feature: Access token on calls with .withAuth()
import 'dart:io';

import 'package:core_kit/core_kit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../test/support/loopback_server.dart';
import '../support/core_kit_test_host.dart';
import '../support/header_interceptor.dart';
import '../support/sample_micro_app.dart';
import '../support/sample_screen.dart';

void main() {
  Future<LoopbackServer> startServer(WidgetTester tester) async {
    // The test binding answers every HTTP request with 400; these tests need
    // the real client.
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    final server = await tester.runAsync(LoopbackServer.start);
    addTearDown(server!.close);
    return server;
  }

  Future<void> sendCall(WidgetTester tester) async {
    await tester.tap(find.text(SampleScreen.callLabel));
    await CoreKitTestHost.driveUntil(
      tester,
      () => find.text('No call yet').evaluate().isEmpty,
    );
    // Runs out the 3 s for which the HTTP client keeps an idle connection:
    // a test can't end with a timer pending.
    await tester.pump(const Duration(seconds: 4));
  }

  final isDemoToken = startsWith('Bearer demo-at-');

  group('Given ada signed in, with a server at the base address', () {
    testWidgets('When the sample micro app sends a call, '
        'Then the server receives the access token', (tester) async {
      // Given
      final server = await startServer(tester);
      server.answer('/me', const LoopbackAnswer(body: {'ok': true}));
      await CoreKitTestHost.start(
        tester,
        microApps: [SampleMicroApp()],
        baseUrl: server.baseUrl,
      );
      await CoreKitTestHost.signIn(tester);
      // When
      await sendCall(tester);
      // Then
      expect(find.text('Status 200'), findsOneWidget);
      expect(
        server.requestsTo('/me').single.headers['authorization'],
        isDemoToken,
      );
    });

    testWidgets('When a host interceptor sets Authorization too, '
        "Then the auth micro app's value replaces it", (tester) async {
      // Given
      final server = await startServer(tester);
      server.answer('/me', const LoopbackAnswer(body: {'ok': true}));
      await CoreKitTestHost.start(
        tester,
        microApps: [SampleMicroApp()],
        baseUrl: server.baseUrl,
        apiInterceptors: [
          HeaderInterceptor(name: 'Authorization', value: 'Bearer host'),
          HeaderInterceptor(name: 'X-Host', value: 'kept'),
        ],
      );
      await CoreKitTestHost.signIn(tester);
      // When
      await sendCall(tester);
      // Then
      final headers = server.requestsTo('/me').single.headers;
      expect(headers['authorization'], isDemoToken);
      expect(headers['x-host'], 'kept');
    });

    testWidgets('When the server keeps answering 401, '
        'Then the call is retried once with a new token, the micro app gets '
        'unauthorized, and the session stays', (tester) async {
      // Given
      final sample = SampleMicroApp();
      final server = await startServer(tester);
      server.answer('/me', const LoopbackAnswer(status: 401));
      await CoreKitTestHost.start(
        tester,
        microApps: [sample],
        baseUrl: server.baseUrl,
      );
      await CoreKitTestHost.signIn(tester);
      // When
      await sendCall(tester);
      // Then
      expect(find.text('unauthorized'), findsOneWidget);
      final tokens = [
        for (final request in server.requestsTo('/me'))
          request.headers['authorization'],
      ];
      expect(tokens, [isDemoToken, isDemoToken]);
      expect(tokens.toSet(), hasLength(2));
      expect(sample.context.session.current, isA<Authenticated>());
    });
  });
}
