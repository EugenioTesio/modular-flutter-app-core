// Sample `transfers` micro app for Core's tests. It consumes the accounts
// sample's endpoints, so the pair exercises inter-module calls both ways.
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import 'accounts_sample.dart';

/// Data endpoint `/transfers/v1/pending`, which needs an `accountId`.
final class TransfersPendingProvider implements DataEndpointProvider {
  /// Creates the provider.
  const TransfersPendingProvider();

  @override
  InterModuleEndpoint get endpoint => const InterModuleEndpoint(
    url: '/transfers/v1/pending',
    requiredParameters: {'accountId'},
  );

  @override
  Future<InterModuleCommunicationResponse<Map<String, Object?>>> handle(
    Map<String, Object?> parameters,
  ) async => InterModuleCommunicationResponse.success({
    'accountId': parameters['accountId'],
    'pending': const <Object?>[],
  });
}

/// Sample `transfers` micro app.
base class TransfersSample implements MicroApp {
  /// Creates the sample.
  TransfersSample();

  /// Contexts read from `Injector.I` by [initialize], in order.
  final List<MicroAppContext> initializedWith = [];

  /// Number of times [dispose] ran.
  int disposeCount = 0;

  /// Context from the last [initialize].
  MicroAppContext get context => initializedWith.last;

  @override
  String get id => 'transfers';

  @override
  Set<String> get storedKeys => const {'transfers.draft'};

  @override
  Future<void> initialize() async =>
      initializedWith.add(Injector.I.get<MicroAppContext>(instanceName: id)!);

  @override
  List<MicroAppRouteNode> get routes => [
    MicroAppRoute(
      path: '/transfers',
      requiresAuthentication: false,
      builder: (context, parameters, body) =>
          SampleScreen(title: 'Transfers', parameters: parameters, body: body),
      routes: [
        MicroAppRoute(
          path: 'new',
          builder: (context, parameters, body) =>
              SampleScreen(title: 'New transfer', body: body),
        ),
      ],
    ),
  ];

  @override
  List<LocalizationsDelegate<Object?>> get localizationsDelegates => const [];

  @override
  List<DataEndpointProvider> get dataEndpoints => const [
    TransfersPendingProvider(),
  ];

  @override
  List<WidgetEndpointProvider> get widgetEndpoints => const [];

  @override
  Future<void> dispose() async => disposeCount++;

  /// Asks the accounts micro app for an account's balance.
  Future<InterModuleCommunicationResponse<Map<String, Object?>>> requestBalance(
    String? accountId,
  ) => context.communication.request(
    endpoint: InterModuleEndpoint(
      url: '/accounts/v1/balances',
      parameters: {'accountId': ?accountId},
    ),
  );

  /// Gets the accounts micro app's summary card.
  InterModuleCommunicationResponse<Widget> summaryCard() =>
      context.communication.getWidget(
        endpoint: const InterModuleEndpoint(url: '/accounts/v1/summary-card'),
      );

  /// Saves a transfer draft to the general store.
  Future<Result<void, StorageException>> saveDraft(String draft) =>
      context.keyValueStore.write('transfers.draft', draft);

  /// Logs the `transfer_started` event.
  Future<void> logTransferStarted() => context.analytics.logEvent(
    'transfer_started',
    properties: const {'amount_bucket': 'low'},
  );
}
