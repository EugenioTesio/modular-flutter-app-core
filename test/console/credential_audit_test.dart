// Feature: Known fake tokens and passwords that pass through a full run, with
// Core's console implementations and with recording host implementations,
// appear in no record, log entry, analytics event, crash report, trace, or
// session state, and no token reaches Core's session context or any micro
// app (FR-058, SC-006).
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/implementations/telemetry/core_telemetry_log.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/recording_telemetry.dart';
import '../support/sample_micro_apps/accounts_sample.dart';
import '../support/sample_micro_apps/transfers_sample.dart';

const _accessToken =
    'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJhdWRpdCJ9.YXVkaXQtc2lnbmF0dXJl';
const _refreshToken = 'refresh-AUDIT-7f3a9c';
const _password = 'pw-AUDIT-hunter2';
const _pin = '918273';

/// Every fake credential the run passes through Core.
const _secrets = [_accessToken, _refreshToken, _password, _pin];

/// Interceptor that adds the access token, the way the auth micro app's
/// interceptor does.
final class _BearerInterceptor implements ApiCallInterceptor {
  const _BearerInterceptor();

  @override
  Future<void> onRequest(ApiCall call, ApiCallRequestHandler handler) async {
    call.headers['Authorization'] = 'Bearer $_accessToken';
    handler.next(call);
  }

  @override
  Future<void> onError(
    ApiCall call,
    ApiException exception,
    ApiCallErrorHandler handler,
  ) async {
    handler.next(exception);
  }
}

/// A full run over the sample micro apps that collects everything Core
/// logs and everything the host implementations receive.
final class _AuditRun {
  _AuditRun({required this.recording});

  final bool recording;
  final telemetry = RecordingTelemetry();
  final records = <String>[];
  final printed = <String>[];
  final sessions = StreamController<SessionState>();
  final seenStates = <SessionState>[];
  final accounts = AccountsSample();
  final transfers = TransfersSample();
  late Zone coreZone;

  Future<void> run(WidgetTester tester) => runZoned(
    () async {
      PlatformFakes.install();
      addTearDown(sessions.close);
      sessions.add(
        const Authenticated(UserIdentity(userId: 'u1', displayName: 'Ana')),
      );
      final configuration =
          CoreTestHost.configuration(
            microApps: [accounts, transfers],
            initialLocation: '/accounts',
          ).copyWith(
            sessionChanges: sessions.stream,
            apiInterceptors: const [_BearerInterceptor()],
          );
      await CoreTestHost.start(
        tester,
        recording ? telemetry.applyTo(configuration) : configuration,
        printed: records,
        runner: (app) {
          coreZone = Zone.current;
          return tester.pumpWidget(app);
        },
      );
      accounts.context.session.changes.listen(seenStates.add);
      seenStates.add(accounts.context.session.current);

      // A sign-in call whose body holds the password and the PIN.
      await tester.runAsync(
        () => accounts.context.apiClient.post(
          '/auth/sign-in',
          body: const {'username': 'ana', 'password': _password, 'pin': _pin},
        ),
      );
      // A refresh call whose body holds the refresh token.
      await tester.runAsync(
        () => accounts.context.apiClient.post(
          '/auth/refresh',
          body: const {'refresh_token': _refreshToken},
        ),
      );
      // An inter-module call whose parameters hold a PIN.
      await transfers.context.communication.request(
        endpoint: const InterModuleEndpoint(
          url: '/accounts/v1/balances',
          parameters: {'accountId': 'a1', 'pin': _pin},
        ),
      );
      // Errors that quote credentials, handled and uncaught.
      await accounts.reportError(
        const FormatException('Unexpected character', _accessToken),
      );
      coreZone.run(
        () => unawaited(
          Future<void>.error(ArgumentError.value(_password, 'password')),
        ),
      );
      await tester.pump();

      // The session switches users, then signs out.
      sessions.add(const Authenticated(UserIdentity(userId: 'u2')));
      await tester.pumpAndSettle();
      sessions.add(const Unauthenticated());
      await tester.pumpAndSettle();
    },
    zoneValues: {CoreTelemetryLog.sinkKey: records.add},
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) => printed.add(line),
    ),
  );

  /// Everything a credential must not appear in, as text.
  List<String> get outputs => [
    ...records,
    ...printed,
    for (final call in [
      ...telemetry.analytics.calls,
      ...telemetry.crashReporter.calls,
      ...telemetry.logger.calls,
      ...telemetry.featureFlags.calls,
    ])
      '$call',
    for (final state in seenStates) '$state',
  ];
}

void main() {
  for (final recording in [false, true]) {
    final implementations = recording
        ? 'recording host implementations'
        : "Core's console implementations";

    group('Given a full run with $implementations and fake credentials', () {
      testWidgets('When the run ends, '
          'Then no credential appears in any output', (tester) async {
        // Given
        final run = _AuditRun(recording: recording);

        // When
        await run.run(tester);

        // Then
        expect(run.records, isNotEmpty);
        expect(run.seenStates, hasLength(3));
        for (final output in run.outputs) {
          for (final secret in _secrets) {
            expect(output, isNot(contains(secret)), reason: output);
          }
        }
      });

      testWidgets('When the run ends, Then the calls and errors that carried '
          'credentials were logged, masked', (tester) async {
        // Given
        final run = _AuditRun(recording: recording);

        // When
        await run.run(tester);

        // Then
        final network = run.records.where((r) => r.startsWith('[network'));
        expect(network, hasLength(4));
        expect(
          network.where((r) => r.contains('Authorization: ***')),
          hasLength(2),
        );
        expect(network.where((r) => r.contains('password: ***')), hasLength(1));
        expect(
          network.where((r) => r.contains('refresh_token: ***')),
          hasLength(1),
        );
        expect(
          run.records.where((r) => r.startsWith('[inter-module')),
          hasLength(2),
        );
        final crashes = recording
            ? [
                for (final call in run.telemetry.crashReporter.calls)
                  if (call.method == 'recordError') call,
              ]
            : run.records.where((r) => r.startsWith('[crash]')).toList();
        expect(crashes, hasLength(2));
        expect(run.records.where((r) => r.contains('pin: ***')), hasLength(2));
      });

      testWidgets("When the run ends, Then Core's session context and every "
          "micro app's context hold no credential", (tester) async {
        // Given
        final run = _AuditRun(recording: recording);

        // When
        await run.run(tester);

        // Then
        for (final (id, context) in [
          ('accounts', run.accounts.context),
          ('transfers', run.transfers.context),
        ]) {
          final session = Injector.I.get<SessionContext>(instanceName: id)!;
          expect(session, same(context.session));
          expect(session.current, const Unauthenticated());
        }
        for (final state in run.seenStates) {
          expect(state, anyOf(isA<Authenticated>(), isA<Unauthenticated>()));
          for (final secret in _secrets) {
            expect('$state', isNot(contains(secret)));
          }
        }
      });
    });
  }
}
