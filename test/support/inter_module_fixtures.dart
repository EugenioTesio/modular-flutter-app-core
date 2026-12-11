// Endpoints and a host for the inter-module tests: an accounts sample with a
// throwing provider, an untraced provider, and one that answers outside the
// payload rule, plus a host with its own throwing endpoint.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'core_test_host.dart';
import 'platform_fakes.dart';
import 'recording_telemetry.dart';
import 'sample_micro_apps/accounts_sample.dart';
import 'sample_micro_apps/transfers_sample.dart';

/// Data endpoint whose provider always throws.
final class ThrowingProvider implements DataEndpointProvider {
  /// Creates a provider at [url] with an optional [traceName].
  const ThrowingProvider(this.url, {this.traceName});

  /// Address of the endpoint.
  final String url;

  /// Optional trace name of the endpoint.
  final String? traceName;

  @override
  InterModuleEndpoint get endpoint =>
      InterModuleEndpoint(url: url, traceName: traceName);

  @override
  Future<InterModuleCommunicationResponse<Map<String, Object?>>> handle(
    Map<String, Object?> parameters,
  ) async => throw StateError('provider broke');
}

/// Data endpoint that answers [data] as given.
final class FixedProvider implements DataEndpointProvider {
  /// Creates a provider at [url] that answers [data].
  const FixedProvider(this.url, this.data);

  /// Address of the endpoint.
  final String url;

  /// Data the provider answers.
  final Map<String, Object?> data;

  @override
  InterModuleEndpoint get endpoint => InterModuleEndpoint(url: url);

  @override
  Future<InterModuleCommunicationResponse<Map<String, Object?>>> handle(
    Map<String, Object?> parameters,
  ) async => InterModuleCommunicationResponse.success(data);
}

/// Accounts sample with extra endpoints for the inter-module tests.
final class InterModuleAccounts extends AccountsSample {
  /// Data that `/accounts/v1/odd` answers, outside the payload rule.
  static final oddData = <String, Object?>{'when': DateTime(2026)};

  @override
  List<DataEndpointProvider> get dataEndpoints => [
    ...super.dataEndpoints,
    const ThrowingProvider('/accounts/v1/broken', traceName: 'accounts.broken'),
    FixedProvider('/accounts/v1/odd', oddData),
  ];
}

/// A running host over [InterModuleAccounts] and the transfers sample.
final class InterModuleHost {
  InterModuleHost._(this.accounts, this.transfers, this.telemetry);

  /// Accounts micro app.
  final InterModuleAccounts accounts;

  /// Transfers micro app, the caller in most tests.
  final TransfersSample transfers;

  /// Recording implementations the host passed.
  final RecordingTelemetry telemetry;

  /// Console records, from startup on.
  final List<String> records = [];

  /// Starts the host with a throwing host endpoint at `/host/v1/broken`,
  /// and [stubs], over transfers, and accounts unless [withAccounts] is
  /// false.
  static Future<InterModuleHost> start(
    WidgetTester tester, {
    List<CoreInterModuleStubEndpoint> stubs = const [],
    bool withAccounts = true,
    void Function(Object error, StackTrace stackTrace)? onStartupException,
  }) async {
    PlatformFakes.install();
    final host = InterModuleHost._(
      InterModuleAccounts(),
      TransfersSample(),
      RecordingTelemetry(),
    );
    final configuration = CoreTestHost.configuration(
      microApps: [if (withAccounts) host.accounts, host.transfers],
    );
    await CoreTestHost.start(
      tester,
      host.telemetry
          .applyTo(configuration)
          .copyWith(
            stubs: stubs,
            host: ModularAppHost(
              routes: [CoreTestHost.home, CoreTestHost.signIn],
              dataEndpoints: const [ThrowingProvider('/host/v1/broken')],
            ),
          ),
      printed: host.records,
      onStartupException: onStartupException,
    );
    return host;
  }

  /// Error reports the crash reporter received.
  List<Map<String, Object?>> get errorReports => [
    for (final call in telemetry.crashReporter.calls)
      if (call.method == 'recordError') call.arguments,
  ];

  /// Inter-module records, from the first call after startup.
  List<String> get interModule => [
    for (final record in records)
      if (record.startsWith('[inter-module')) record,
  ];

  /// Flushes the reports that the facades hand on without waiting.
  Future<void> settle(WidgetTester tester) => tester.pump();
}
