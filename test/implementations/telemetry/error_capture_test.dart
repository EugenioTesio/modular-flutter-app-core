// Feature: Core captures every uncaught error, framework, asynchronous, and
// isolate errors alike, reports each once to the crash reporter in use with
// reason `uncaught`, and puts Flutter's hooks back at teardown
// (contracts/telemetry.md "Error capture"; data-model.md CrashReport.error
// and CrashReport.uncaught).
import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:core/core.dart';
import 'package:core/src/bootstrap/core_startup.dart';
import 'package:core/src/implementations/telemetry/core_telemetry_log.dart';
import 'package:core/src/implementations/telemetry/error_capture.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/platform_fakes.dart';
import '../../support/recording_telemetry.dart';
import '../../support/sample_micro_apps/accounts_sample.dart';
import '../../support/sample_micro_apps/transfers_sample.dart';

/// Accounts sample whose `initialize` leaves an error that nothing awaits.
final class _LeakingAccounts extends AccountsSample {
  final leaked = StateError('left behind by initialize');

  @override
  Future<void> initialize() async {
    await super.initialize();
    unawaited(Future<void>.error(leaked));
  }
}

/// One running Core on `/accounts`, its zone, and what it reported.
final class _Run {
  final telemetry = RecordingTelemetry();
  final records = <String>[];
  late Zone zone;
  late CoreStartup runtime;

  List<Map<String, Object?>> get uncaught => [
    for (final call in telemetry.crashReporter.calls)
      if (call.method == 'recordError' &&
          call.arguments['reason'] == CoreTelemetryKeys.uncaughtReason)
        call.arguments,
  ];

  Future<void> start(
    WidgetTester tester, {
    bool recording = true,
    AppInfoEnvironment environment = AppInfoEnvironment.development,
    bool isReleaseBuild = false,
    List<MicroApp>? microApps,
  }) async {
    PlatformFakes.install();
    final configuration = CoreTestHost.configuration(
      microApps: microApps ?? [AccountsSample(), TransfersSample()],
      initialLocation: '/accounts',
      environment: environment,
    );
    runtime = await CoreTestHost.start(
      tester,
      recording ? telemetry.applyTo(configuration) : configuration,
      isReleaseBuild: isReleaseBuild,
      printed: records,
      runner: (app) {
        zone = Zone.current;
        return tester.pumpWidget(app);
      },
    ) as CoreStartup;
  }
}

void main() {
  group('Given a running Core on an Accounts screen', () {
    late _Run run;
    late List<FlutterErrorDetails> presented;
    late void Function(FlutterErrorDetails) originalPresent;

    setUp(() {
      run = _Run();
      presented = [];
      originalPresent = FlutterError.presentError;
      FlutterError.presentError = presented.add;
      addTearDown(() => FlutterError.presentError = originalPresent);
    });

    testWidgets('When a framework error happens, '
        'Then it is presented and reported as uncaught with its route', (
      tester,
    ) async {
      // Given
      await run.start(tester);

      // When
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: StateError('build failed'),
          stack: StackTrace.current,
        ),
      );

      // Then
      expect(presented, hasLength(1));
      final report = run.uncaught.single;
      expect(report['error'], isA<FlutterError>());
      expect(report['context'], {
        CoreTelemetryKeys.route: '/accounts',
        CoreTelemetryKeys.microAppId: 'accounts',
      });
    });

    testWidgets('When a framework error happens with Core\'s default, '
        'Then the crash record is short and marked uncaught', (tester) async {
      // Given
      await run.start(tester, recording: false);
      final records = <String>[];

      // When
      runZoned(
        () => FlutterError.reportError(
          FlutterErrorDetails(
            exception: StateError('build failed with secret text'),
            stack: StackTrace.current,
          ),
        ),
        zoneValues: {CoreTelemetryLog.sinkKey: records.add},
      );

      // Then
      final crash = records.where((r) => r.startsWith('[crash]')).single;
      expect(crash, contains('FlutterError'));
      expect(crash, contains('route: /accounts (accounts)'));
      expect(crash, contains('(uncaught)'));
      expect(crash, isNot(contains('secret text')));
      expect(crash.split('\n'), hasLength(1));
    });

    testWidgets('When an asynchronous error escapes in Core\'s zone, '
        'Then it is reported as uncaught', (tester) async {
      // Given
      await run.start(tester);
      final error = StateError('nobody awaited this');

      // When
      run.zone.run(() => unawaited(Future<void>.error(error)));
      await tester.pump();

      // Then
      expect(run.uncaught.single['error'], same(error));
    });

    testWidgets('When the platform dispatcher reports an error, '
        'Then it is reported as uncaught, and the hook handles it', (
      tester,
    ) async {
      // Given
      await run.start(tester);
      final error = StateError('from a platform callback');

      // When
      final handled = PlatformDispatcher.instance.onError!(
        error,
        StackTrace.current,
      );

      // Then
      expect(handled, isTrue);
      expect(run.uncaught.single['error'], same(error));
    });

    testWidgets('When the isolate reports an error, '
        'Then it is reported as uncaught', (tester) async {
      // Given
      await run.start(tester);

      // When
      run.runtime.errorCapture.handleIsolateMessage([
        'Bad state: isolate error',
        '#0      main (file:///main.dart:1:1)',
      ]);

      // Then
      final error = run.uncaught.single['error'];
      expect(error, isA<RemoteError>());
      expect('$error', 'Bad state: isolate error');
    });

    testWidgets('When one error reaches two hooks, '
        'Then it is reported once', (tester) async {
      // Given
      await run.start(tester);
      final error = StateError('seen twice');

      // When
      PlatformDispatcher.instance.onError!(error, StackTrace.current);
      run.zone.run(() => unawaited(Future<void>.error(error)));
      await tester.pump();
      run.runtime.errorCapture.handleIsolateMessage(['$error', '']);

      // Then
      expect(run.uncaught, hasLength(1));
    });

    testWidgets('When Core is disposed, '
        'Then Flutter\'s previous hooks are back', (tester) async {
      // Given
      final flutterBefore = FlutterError.onError;
      final platformBefore = PlatformDispatcher.instance.onError;
      await run.start(tester);
      expect(FlutterError.onError, isNot(same(flutterBefore)));

      // When
      await run.runtime.dispose();

      // Then
      expect(FlutterError.onError, same(flutterBefore));
      expect(PlatformDispatcher.instance.onError, same(platformBefore));
    });
  });

  group('Given a release build of the production environment', () {
    testWidgets('When a framework error happens, '
        'Then it is reported but not presented', (tester) async {
      // Given
      final run = _Run();
      final presented = <FlutterErrorDetails>[];
      final originalPresent = FlutterError.presentError;
      FlutterError.presentError = presented.add;
      addTearDown(() => FlutterError.presentError = originalPresent);
      await run.start(
        tester,
        environment: AppInfoEnvironment.production,
        isReleaseBuild: true,
      );

      // When
      FlutterError.reportError(
        FlutterErrorDetails(exception: StateError('build failed')),
      );

      // Then
      expect(presented, isEmpty);
      expect(run.uncaught, hasLength(1));
    });
  });

  group('Given a startup that is still running', () {
    testWidgets('When a micro app leaves an uncaught error behind, '
        'Then it reaches the crash reporter before the first screen', (
      tester,
    ) async {
      // Given
      final run = _Run();
      final accounts = _LeakingAccounts();
      var uncaughtBeforeRunner = 0;
      PlatformFakes.install();

      // When
      final runtime = await CoreStartup.run(
        (app) {
          uncaughtBeforeRunner = run.uncaught.length;
          return tester.pumpWidget(app);
        },
        configuration: run.telemetry.applyTo(
          CoreTestHost.configuration(microApps: [accounts, TransfersSample()]),
        ),
        isReleaseBuild: false,
        consoleSink: (_) {},
      );
      addTearDown(runtime.dispose);

      // Then
      expect(uncaughtBeforeRunner, 1);
      expect(run.uncaught.single['error'], same(accounts.leaked));
      expect(run.uncaught.single['context'], isEmpty);
    });
  });

  group('Given two error captures installed one after the other', () {
    late List<Object> original;
    late List<Object> older;
    late List<Object> newer;
    late CoreErrorCapture olderCapture;
    late CoreErrorCapture newerCapture;
    late FlutterExceptionHandler? savedFlutter;
    late ErrorCallback? savedPlatform;
    late FlutterExceptionHandler originalFlutter;
    late ErrorCallback originalPlatform;

    setUp(() {
      original = [];
      older = [];
      newer = [];
      savedFlutter = FlutterError.onError;
      savedPlatform = PlatformDispatcher.instance.onError;
      FlutterError.onError = originalFlutter = (details) =>
          original.add(details.exception);
      PlatformDispatcher.instance.onError = originalPlatform =
          (error, stackTrace) {
            original.add(error);
            return true;
          };
      olderCapture = CoreErrorCapture(
        onUncaught: (error, _) => older.add(error),
        presentsFrameworkErrors: false,
      )..install();
      newerCapture = CoreErrorCapture(
        onUncaught: (error, _) => newer.add(error),
        presentsFrameworkErrors: false,
      )..install();
      addTearDown(() {
        newerCapture.dispose();
        olderCapture.dispose();
        FlutterError.onError = savedFlutter;
        PlatformDispatcher.instance.onError = savedPlatform;
      });
    });

    test('When the older one is disposed first, '
        'Then the newer one still captures, '
        'And errors reach the original hooks once both are disposed', () {
      // When
      olderCapture.dispose();
      FlutterError.reportError(
        FlutterErrorDetails(exception: StateError('after older')),
      );

      // Then
      expect(newer, hasLength(1));
      expect(older, isEmpty);

      // When
      newerCapture.dispose();
      FlutterError.reportError(
        FlutterErrorDetails(exception: StateError('after both')),
      );
      PlatformDispatcher.instance.onError!(
        StateError('platform after both'),
        StackTrace.current,
      );

      // Then
      expect(original, hasLength(2));
      expect(newer, hasLength(1));
      expect(older, isEmpty);
    });

    test('When the newer one is disposed first, '
        'Then the original hooks are back once both are disposed', () {
      // When
      newerCapture.dispose();
      olderCapture.dispose();

      // Then
      expect(FlutterError.onError, same(originalFlutter));
      expect(PlatformDispatcher.instance.onError, same(originalPlatform));
    });
  });
}
