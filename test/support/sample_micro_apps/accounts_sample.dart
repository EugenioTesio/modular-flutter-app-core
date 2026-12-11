// Sample `accounts` micro app for Core's tests. It declares every kind of
// route, endpoint, and stored key that Core handles, records the context it reads from Injector.I,
// and has a helper for each kind of call a micro app makes.
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

/// Screen that shows its title, path parameters, and body.
final class SampleScreen extends StatelessWidget {
  /// Creates a sample screen.
  const SampleScreen({
    required this.title,
    this.parameters = const {},
    this.body = const {},
    super.key,
  });

  /// Title shown on the screen.
  final String title;

  /// Path parameters the route received.
  final Map<String, String> parameters;

  /// Body the route received.
  final Map<String, Object> body;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      [title, if (parameters.isNotEmpty) '$parameters'].join(' '),
      textDirection: TextDirection.ltr,
    ),
  );
}

/// Screen a sample host shows when no route matches a location.
final class SampleNotFoundScreen extends StatelessWidget {
  /// Creates the screen for [location]; its signature matches
  /// [CoreNotFoundBuilder], so a host passes the constructor itself.
  const SampleNotFoundScreen(BuildContext context, this.location, {super.key});

  /// Location that matched no route.
  final Uri location;

  @override
  Widget build(BuildContext context) =>
      SampleScreen(title: 'No screen at $location');
}

/// Screen a sample host shows when startup fails.
final class SampleStartupExceptionScreen extends StatelessWidget {
  /// Creates the screen for [details]; its signature matches
  /// [CoreStartupExceptionBuilder], so a host passes the constructor itself.
  const SampleStartupExceptionScreen(
    BuildContext context,
    this.details,
    this.retry, {
    super.key,
  });

  /// Optional details of the startup exception.
  final String? details;

  /// Starts again.
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) =>
      SampleScreen(title: 'Startup failed: $details');
}

/// Screen that lets the user pick an account, and pops the choice.
final class SampleAccountPicker extends StatelessWidget {
  /// Creates the picker over [navigator].
  const SampleAccountPicker({required this.navigator, super.key});

  /// Navigator that pops the result.
  final AppNavigator navigator;

  /// Result that the picker pops.
  static const pickedResult = <String, Object>{'accountId': 'a1'};

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: () => navigator.pop(result: pickedResult),
      child: const Text('Pick a1', textDirection: TextDirection.ltr),
    ),
  );
}

/// Data endpoint `/accounts/v1/balances`, which needs an `accountId`.
final class AccountsBalancesProvider implements DataEndpointProvider {
  /// Creates the provider.
  const AccountsBalancesProvider();

  @override
  InterModuleEndpoint get endpoint => const InterModuleEndpoint(
    url: '/accounts/v1/balances',
    requiredParameters: {'accountId'},
    traceName: 'accounts.balances',
  );

  @override
  Future<InterModuleCommunicationResponse<Map<String, Object?>>> handle(
    Map<String, Object?> parameters,
  ) async => InterModuleCommunicationResponse.success({
    'accountId': parameters['accountId'],
    'balance': 120.5,
  });
}

/// Widget endpoint `/accounts/v1/summary-card`.
final class AccountsSummaryCardProvider implements WidgetEndpointProvider {
  /// Creates the provider.
  const AccountsSummaryCardProvider();

  @override
  InterModuleEndpoint get endpoint =>
      const InterModuleEndpoint(url: '/accounts/v1/summary-card');

  @override
  InterModuleCommunicationResponse<Widget> build(
    Map<String, Object?> parameters,
  ) => const InterModuleCommunicationResponse.success(
    SampleScreen(title: 'Summary card'),
  );
}

/// Sample `accounts` micro app.
base class AccountsSample implements MicroApp {
  /// Creates the sample.
  AccountsSample();

  /// Contexts read from `Injector.I` by [initialize], in order.
  final List<MicroAppContext> initializedWith = [];

  /// Number of times [dispose] ran.
  int disposeCount = 0;

  /// Flag that [readFlag] reads.
  static const newDashboard = BoolFeatureFlag(
    key: 'accounts.new_dashboard',
    defaultValue: false,
  );

  /// State that the tab group owns, closed when the user leaves it.
  final AppState<int> tabVisits = AppState<int>.grouped(
    () => 0,
    debugName: 'accounts.tab_visits',
  );

  /// Context from the last [initialize].
  MicroAppContext get context => initializedWith.last;

  @override
  String get id => 'accounts';

  @override
  Set<String> get storedKeys => const {
    'accounts.last_viewed',
    'accounts.pin_hint',
  };

  @override
  Future<void> initialize() async =>
      initializedWith.add(Injector.I.get<MicroAppContext>(instanceName: id)!);

  @override
  List<MicroAppRouteNode> get routes => [
    MicroAppRoute(
      path: '/accounts',
      requiresAuthentication: false,
      builder: (context, parameters, body) =>
          SampleScreen(title: 'Accounts', parameters: parameters, body: body),
      routes: [
        MicroAppRoute(
          path: 'details/:accountId',
          builder: (context, parameters, body) => SampleScreen(
            title: 'Account details',
            parameters: parameters,
            body: body,
          ),
        ),
      ],
    ),
    MicroAppRoute(
      path: '/accounts/picker',
      requiresAuthentication: false,
      builder: (context, parameters, body) =>
          SampleAccountPicker(navigator: this.context.navigator),
    ),
    MicroAppRoute(
      path: '/accounts/settings',
      builder: (context, parameters, body) =>
          const SampleScreen(title: 'Account settings'),
    ),
    MicroAppRoute(
      path: '/accounts/statement',
      requiresAuthentication: false,
      presentation: RoutePresentation.fullscreenDialog,
      builder: (context, parameters, body) =>
          SampleScreen(title: 'Statement', parameters: parameters, body: body),
    ),
    MicroAppRouteGroup(
      builder: (context, child) =>
          StateScope.group(owns: [tabVisits], child: child),
      routes: [
        for (final tab in const ['overview', 'history'])
          MicroAppRoute(
            path: '/accounts/tabs/$tab',
            requiresAuthentication: false,
            builder: (context, parameters, body) =>
                SampleScreen(title: 'Tab $tab'),
          ),
      ],
    ),
  ];

  @override
  List<LocalizationsDelegate<Object?>> get localizationsDelegates => const [];

  @override
  List<DataEndpointProvider> get dataEndpoints => const [
    AccountsBalancesProvider(),
  ];

  @override
  List<WidgetEndpointProvider> get widgetEndpoints => const [
    AccountsSummaryCardProvider(),
  ];

  @override
  Future<void> dispose() async => disposeCount++;

  // Helpers that make each type of call through the micro app's context.

  /// Logs the `accounts_opened` event.
  Future<void> logEvent() => context.analytics.logEvent(
    'accounts_opened',
    properties: const {'source': 'home'},
  );

  /// Logs the `accounts_list` screen view.
  Future<void> logScreenView() =>
      context.analytics.logScreenView('accounts_list');

  /// Reports a handled error.
  Future<void> reportError(Object error, [StackTrace? stackTrace]) =>
      context.crashReporter.recordError(
        error,
        stackTrace ?? StackTrace.current,
        reason: 'balance refresh failed',
        context: const {'accountCount': 2},
      );

  /// Writes an info log entry.
  void logInfo(String message) =>
      context.logger.info(message, context: const {'screen': 'accounts'});

  /// Reads [newDashboard].
  bool readFlag() => context.featureFlags.valueOf(newDashboard);

  /// Calls the backend for the accounts list.
  Future<Result<ApiResponse, ApiException>> loadAccounts() =>
      context.apiClient.get('/accounts', queryParams: const {'page': '2'});

  /// Asks the transfers micro app for its pending transfers.
  Future<InterModuleCommunicationResponse<Map<String, Object?>>>
  requestPendingTransfers() => context.communication.request(
    endpoint: const InterModuleEndpoint(
      url: '/transfers/v1/pending',
      parameters: {'accountId': 'a1'},
    ),
  );

  /// Writes the last viewed account to the general store.
  Future<Result<void, StorageException>> rememberLastViewed(String accountId) =>
      context.keyValueStore.write('accounts.last_viewed', accountId);

  /// Writes a hint to the secure store.
  Future<Result<void, StorageException>> rememberPinHint(String hint) =>
      context.secureKeyValueStore.write('accounts.pin_hint', hint);
}
