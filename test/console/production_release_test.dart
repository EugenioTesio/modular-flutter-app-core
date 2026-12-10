// Feature: A release build of the production environment logs no console
// record, and the guarded zone drops every line that code inside it prints
// (FR-029). This is Core's side of SC-016.
import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/sample_micro_apps/accounts_sample.dart';
import '../support/sample_micro_apps/transfers_sample.dart';

/// Accounts sample that prints during `initialize`, with both `print` and
/// `debugPrint`.
final class _PrintingAccounts extends AccountsSample {
  @override
  Future<void> initialize() async {
    await super.initialize();
    // ignore: avoid_print, the test checks that the zone drops this line.
    print('accounts print');
    debugPrint('accounts debugPrint');
  }
}

/// Starts a sample host in [environment], inside a zone that collects
/// every printed line, and returns the records and the printed lines.
Future<({List<String> records, List<String> printed})> _start(
  WidgetTester tester, {
  required AppInfoEnvironment environment,
  required bool isReleaseBuild,
}) async {
  PlatformFakes.install();
  final accounts = _PrintingAccounts();
  final records = <String>[];
  final printed = <String>[];
  await runZoned(
    () async {
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(
          microApps: [accounts, TransfersSample()],
          environment: environment,
        ),
        isReleaseBuild: isReleaseBuild,
        printed: records,
      );
      await accounts.rememberLastViewed('a1');
      await accounts.requestPendingTransfers();
      accounts.context.navigator.go('/accounts');
      await tester.pumpAndSettle();
    },
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) => printed.add(line),
    ),
  );
  return (records: records, printed: printed);
}

void main() {
  group('Given a release build of the production environment', () {
    testWidgets('When a sample host runs and its micro apps make calls, '
        'Then no record is logged and no printed line gets through', (
      tester,
    ) async {
      // When
      final run = await _start(
        tester,
        environment: AppInfoEnvironment.production,
        isReleaseBuild: true,
      );

      // Then
      expect(run.records, isEmpty);
      expect(run.printed, isEmpty);
    });
  });

  group('Given a release build of the development environment', () {
    testWidgets('When the same host runs, '
        'Then the diagnostics are logged and printed lines pass through', (
      tester,
    ) async {
      // When
      final run = await _start(
        tester,
        environment: AppInfoEnvironment.development,
        isReleaseBuild: true,
      );

      // Then
      expect(
        run.records.map((record) => record.split(']').first),
        containsAll(['[storage', '[inter-module #1', '[navigation']),
      );
      expect(run.printed, ['accounts print', 'accounts debugPrint']);
    });
  });
}
