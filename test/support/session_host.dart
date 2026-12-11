// Host over the sample micro apps that follows a test session stream, and
// collects Core's console records and the crash reporter's calls.
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/bootstrap/core_startup.dart';
import 'package:flutter_test/flutter_test.dart';

import 'core_test_host.dart';
import 'platform_fakes.dart';
import 'recording_telemetry.dart';
import 'sample_micro_apps/accounts_sample.dart';
import 'sample_micro_apps/transfers_sample.dart';

/// Accounts sample that keeps the session state it read in `initialize`.
final class SessionReadingAccounts extends AccountsSample {
  /// State that `initialize` read from the session.
  SessionState? readInInitialize;

  @override
  Future<void> initialize() async {
    await super.initialize();
    readInInitialize = context.session.current;
  }
}

/// Started host, its session stream, and what it recorded.
final class SessionHost {
  SessionHost._(this.sessions, this.accounts, this.transfers, this.telemetry);

  /// The stream the host connected.
  final StreamController<SessionState> sessions;

  /// The accounts micro app.
  final SessionReadingAccounts accounts;

  /// The transfers micro app.
  final TransfersSample transfers;

  /// The host's recording telemetry.
  final RecordingTelemetry telemetry;

  /// Core's console records, in order.
  final List<String> records = [];

  /// Session records, in order.
  List<String> get sessionRecords => [
    for (final record in records)
      if (record.startsWith('[session]')) record,
  ];

  /// User identifiers the crash reporter got, in order.
  List<Object?> get userIdentifiers => [
    for (final call in telemetry.crashReporter.calls)
      if (call.method == 'setUserIdentifier') call.arguments['pseudonymousId'],
  ];

  /// Publishes [state], and settles.
  Future<void> publish(WidgetTester tester, SessionState state) async {
    sessions.add(state);
    await tester.pumpAndSettle();
  }

  /// Starts a host whose stream first publishes [first], unless it is
  /// `null`.
  static Future<SessionHost> start(
    WidgetTester tester, {
    SessionState? first = const Unauthenticated(),
    String initialLocation = '/home',
  }) async {
    PlatformFakes.install();
    final sessions = StreamController<SessionState>();
    addTearDown(sessions.close);
    if (first != null) sessions.add(first);
    final host = SessionHost._(
      sessions,
      SessionReadingAccounts(),
      TransfersSample(),
      RecordingTelemetry(),
    );
    final runtime = await CoreStartup.run(
      tester.pumpWidget,
      configuration: host.telemetry.applyTo(
        CoreTestHost.configuration(
          microApps: [host.accounts, host.transfers],
          initialLocation: initialLocation,
        ).copyWith(sessionChanges: sessions.stream),
      ),
      isReleaseBuild: false,
      consoleSink: host.records.add,
    );
    addTearDown(runtime.dispose);
    await tester.pumpAndSettle();
    return host;
  }
}
