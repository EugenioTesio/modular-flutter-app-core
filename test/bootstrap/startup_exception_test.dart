// Feature: A failed startup is reported, handed to the host, and shows the
// host's exception screen, whose retry starts Core again.
import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/recording_telemetry.dart';
import '../support/sample_micro_apps/transfers_sample.dart';

/// Transfers sample whose `initialize` fails while [failing] is `true`.
final class _FlakyTransfers extends TransfersSample {
  bool failing = true;

  @override
  Future<void> initialize() async {
    if (failing) throw FormatException('bad input', 'secret-input');
    await super.initialize();
  }
}

void main() {
  setUp(PlatformFakes.install);

  group('Given a micro app whose initialize fails', () {
    testWidgets('When Core starts, '
        "Then crash reporting gets the exception with the micro app's id and "
        'the host gets it too', (tester) async {
      // Given
      final crashReporter = RecordingCrashReporter();
      final exceptions = <Object>[];

      // When
      final runtime = await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [_FlakyTransfers()])
            .copyWith(crashReporter: crashReporter),
        onStartupException: (error, _) => exceptions.add(error),
      );

      // Then
      final recorded = crashReporter.calls.where(
        (call) => call.method == 'recordError',
      );
      final context = recorded.single.arguments['context']! as Map;
      expect(context[CoreTelemetryKeys.microAppId], 'transfers');
      expect(exceptions.single, isA<FormatException>());
      expect(runtime.state, CoreRuntimeState.failed);
    });

    testWidgets('When the exception screen shows outside a release build, '
        'Then details hold the type and message, without the input', (
      tester,
    ) async {
      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [_FlakyTransfers()]),
      );

      // Then
      expect(
        find.text('Startup failed: FormatException: bad input'),
        findsOneWidget,
      );
      expect(find.textContaining('secret-input'), findsNothing);
    });

    testWidgets('When the exception screen shows in a release build, '
        'Then details are null', (tester) async {
      // When
      await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [_FlakyTransfers()]),
        isReleaseBuild: true,
      );

      // Then
      expect(find.text('Startup failed: null'), findsOneWidget);
    });

    testWidgets('When the exception screen shows, '
        "Then it has the host's delegates, locales, theme, and brand", (
      tester,
    ) async {
      // Given
      const delegate = DefaultWidgetsLocalizations.delegate;
      final configuration =
          CoreTestHost.configuration(microApps: [_FlakyTransfers()]).copyWith(
            host: const ModularAppHost(localizationsDelegates: [delegate]),
            supportedLocales: const [Locale('es')],
          );

      // When
      await CoreTestHost.start(tester, configuration);

      // Then
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.localizationsDelegates!.first, delegate);
      expect(app.supportedLocales, const [Locale('es')]);
      expect(app.theme, isNotNull);
      expect(app.darkTheme, isNotNull);
      expect(find.byType(DsBrandScope), findsOneWidget);
    });

    testWidgets('When retry is tapped after the cause is gone, '
        'Then Core starts again and the runner gets the app', (tester) async {
      // Given
      final transfers = _FlakyTransfers();
      var runs = 0;
      Widget? latest;
      final runtime = await CoreTestHost.start(
        tester,
        CoreTestHost.configuration(microApps: [transfers]),
        runner: (app) {
          runs++;
          latest = app;
          // The retry's app is pumped by the test, which can't nest pumps.
          if (runs == 1) return tester.pumpWidget(app);
        },
      );
      transfers.failing = false;

      // When
      await tester.tap(find.textContaining('Startup failed'));
      await tester.pump();
      await tester.pumpWidget(latest!);
      await tester.pumpAndSettle();

      // Then
      expect(runs, 2);
      expect(runtime.state, CoreRuntimeState.running);
      expect(find.text('Home'), findsOneWidget);
      expect(transfers.initializedWith, hasLength(1));
    });
  });
}
