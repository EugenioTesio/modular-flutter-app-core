// Feature: Core waits up to 5 seconds for the session's first state before
// the first screen, so every micro app reads it from the first screen.
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/bootstrap/core_startup.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/platform_fakes.dart';
import '../../support/sample_micro_apps/accounts_sample.dart';

const _ana = Authenticated(UserIdentity(userId: 'ana'));

/// Startup in progress, with what it printed, and the session state each
/// first screen opened with.
final class _Starting {
  _Starting(this.runtime, this.records, this.shown, this.apps);

  final Future<CoreRuntime> runtime;
  final List<String> records;
  final List<SessionState> shown;
  final List<Widget> apps;

  static _Starting begin(
    WidgetTester tester,
    AccountsSample accounts, {
    Stream<SessionState>? stream,
  }) {
    PlatformFakes.install();
    final records = <String>[];
    final shown = <SessionState>[];
    final apps = <Widget>[];
    final runtime = CoreStartup.run(
      (app) {
        shown.add(
          Injector.I
              .get<MicroAppContext>(instanceName: accounts.id)!
              .session
              .current,
        );
        apps.add(app);
      },
      configuration: CoreTestHost.configuration(
        microApps: [accounts],
        withSession: false,
      ).copyWith(sessionChanges: stream),
      isReleaseBuild: false,
      consoleSink: records.add,
    );
    return _Starting(runtime, records, shown, apps);
  }

  Future<void> finish(WidgetTester tester) async {
    addTearDown((await runtime).dispose);
    await tester.pumpWidget(apps.single);
  }
}

void main() {
  group('Given a stream whose first state arrives after 2 seconds', () {
    testWidgets('When Core starts, Then the first screen waits for it, '
        'and micro apps read it from the first screen', (tester) async {
      // Given
      final stream = StreamController<SessionState>();
      addTearDown(stream.close);
      final accounts = AccountsSample();
      final starting = _Starting.begin(tester, accounts, stream: stream.stream);

      // When
      await tester.pump(const Duration(seconds: 2));
      expect(starting.shown, isEmpty);
      stream.add(_ana);
      await tester.pump();
      await starting.finish(tester);

      // Then
      expect(starting.shown, [_ana]);
      expect(
        starting.records.where((record) => record.contains('WARNING')),
        isEmpty,
      );
    });
  });

  group('Given a stream that publishes nothing', () {
    testWidgets('When 5 seconds pass, Then the first screen opens signed '
        'out with one warning, and the first state applies when it arrives', (
      tester,
    ) async {
      // Given
      final stream = StreamController<SessionState>();
      addTearDown(stream.close);
      final accounts = AccountsSample();
      final starting = _Starting.begin(tester, accounts, stream: stream.stream);

      // When
      await tester.pump(const Duration(seconds: 4));
      expect(starting.shown, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      await starting.finish(tester);

      // Then
      expect(starting.shown, [const Unauthenticated()]);
      expect(
        starting.records.where((record) => record.startsWith('[session]')),
        ['[session] host WARNING no first state after 5 s, starting signed out'],
      );
      stream.add(_ana);
      await tester.pump();
      expect(accounts.context.session.current, _ana);
    });
  });

  group('Given no stream', () {
    testWidgets('When Core starts, Then nothing waits', (tester) async {
      // Given
      final accounts = AccountsSample();

      // When
      final starting = _Starting.begin(tester, accounts);
      await starting.finish(tester);

      // Then
      expect(starting.shown, [const Unauthenticated()]);
      expect(
        starting.records.where((record) => record.startsWith('[session]')),
        isEmpty,
      );
    });
  });
}
