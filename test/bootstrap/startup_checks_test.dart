// Feature: Startup checks stop a broken configuration with one exception
// that names every problem, and the container's own problems pass through.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/recording_telemetry.dart';
import '../support/sample_micro_apps/accounts_sample.dart';
import '../support/sample_micro_apps/transfers_sample.dart';

/// Starts [configuration], and returns the exception it reported.
Future<({Object exception, RecordingCrashReporter crashReporter})> _exceptionOf(
  WidgetTester tester,
  CoreConfiguration configuration,
) async {
  final crashReporter = RecordingCrashReporter();
  Object? exception;
  await CoreTestHost.start(
    tester,
    configuration.copyWith(crashReporter: crashReporter),
    onStartupException: (error, _) => exception = error,
  );
  return (exception: exception!, crashReporter: crashReporter);
}

void main() {
  setUp(PlatformFakes.install);

  group('Given environment settings that break the rules', () {
    testWidgets('When the environment has no entry, '
        'Then startup stops with missingEnvironmentValues naming it', (
      tester,
    ) async {
      // Given
      final configuration = CoreTestHost.configuration(
        microApps: [TransfersSample()],
      ).copyWith(environment: AppInfoEnvironment.staging);

      // When
      final (:exception, crashReporter: _) = await _exceptionOf(
        tester,
        configuration,
      );

      // Then
      final problems = (exception as CoreStartupException).problems;
      expect(
        problems.single.type,
        CoreStartupProblemType.missingEnvironmentValues,
      );
      expect(problems.single.message, contains('staging'));
      expect(find.textContaining('Startup failed'), findsOneWidget);
    });

    testWidgets('When the base address is not absolute http or https and '
        'the environment is missing, '
        'Then one exception names both problems', (tester) async {
      // Given
      final configuration =
          CoreTestHost.configuration(microApps: [TransfersSample()]).copyWith(
            environment: AppInfoEnvironment.production,
            environmentValues: {
              AppInfoEnvironment.development: CoreEnvironmentValues(
                baseUrl: Uri.parse('ftp://dev.example.com'),
              ),
            },
          );

      // When
      final (:exception, crashReporter: _) = await _exceptionOf(
        tester,
        configuration,
      );

      // Then
      final problems = (exception as CoreStartupException).problems;
      expect(problems.map((problem) => problem.type), [
        CoreStartupProblemType.missingEnvironmentValues,
        CoreStartupProblemType.invalidBaseUrl,
      ]);
      expect(problems.last.message, contains('development'));
    });

    testWidgets('When startup stops, '
        'Then the exception reaches the crash reporter', (tester) async {
      // Given
      final configuration = CoreTestHost.configuration(
        microApps: [TransfersSample()],
      ).copyWith(environment: AppInfoEnvironment.staging);

      // When
      final (:exception, :crashReporter) = await _exceptionOf(
        tester,
        configuration,
      );

      // Then
      final recorded = crashReporter.calls.singleWhere(
        (call) => call.method == 'recordError',
      );
      expect(recorded.arguments['error'], same(exception));
    });
  });

  group("Given the container's own wiring mistakes", () {
    testWidgets('When two micro apps share an id, '
        'Then the container exception passes through unchanged', (
      tester,
    ) async {
      // Given
      final configuration = CoreTestHost.configuration(
        microApps: [AccountsSample(), AccountsSample()],
      );

      // When
      final (:exception, crashReporter: _) = await _exceptionOf(
        tester,
        configuration,
      );

      // Then
      expect(
        exception,
        isA<ModularAppStartupException>().having(
          (e) => e.type,
          'type',
          ModularAppStartupExceptionType.duplicateMicroAppId,
        ),
      );
    });

    testWidgets('When the host claims a micro app route path, '
        'Then the container exception passes through unchanged', (
      tester,
    ) async {
      // Given
      final configuration =
          CoreTestHost.configuration(microApps: [AccountsSample()]).copyWith(
            host: ModularAppHost(
              routes: [
                MicroAppRoute(
                  path: '/accounts/host',
                  builder: (context, parameters, body) =>
                      throw UnimplementedError(),
                ),
              ],
            ),
          );

      // When
      final (:exception, crashReporter: _) = await _exceptionOf(
        tester,
        configuration,
      );

      // Then
      expect(
        exception,
        isA<ModularAppStartupException>().having(
          (e) => e.type,
          'type',
          ModularAppStartupExceptionType.reservedRoutePath,
        ),
      );
    });

    testWidgets('When the host registers an endpoint a micro app also '
        'registers, Then DuplicateEndpointException stops startup', (
      tester,
    ) async {
      // Given
      final configuration =
          CoreTestHost.configuration(microApps: [AccountsSample()]).copyWith(
            host: const ModularAppHost(
              dataEndpoints: [AccountsBalancesProvider()],
            ),
          );

      // When
      final (:exception, crashReporter: _) = await _exceptionOf(
        tester,
        configuration,
      );

      // Then
      expect(exception, isA<DuplicateEndpointException>());
    });
  });
}
