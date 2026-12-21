import 'package:core_kit/core_kit.dart';
import 'package:flutter/widgets.dart';

/// Test-only micro app that registers a data source under the auth micro
/// app's id before the auth micro app initializes.
///
/// The auth micro app then uses [dataSource] instead of its own demo. List
/// this micro app before the auth micro app, so after `.withAuth()`. Each
/// start and retry of Core runs [initialize] again, on a new injector.
final class CoreKitTestDataSourceMicroApp implements MicroApp {
  /// Creates the micro app.
  ///
  /// Parameters:
  /// * [dataSource] - The data source to register under `auth`.
  CoreKitTestDataSourceMicroApp(this.dataSource);

  /// Data source it registers under the auth micro app's id.
  final AuthRemoteDataSource dataSource;

  @override
  String get id => 'core_kit_test_data_source';

  @override
  Set<String> get storedKeys => const {};

  @override
  Future<void> initialize() async =>
      Injector.I.registerSingleton<AuthRemoteDataSource>(
        dataSource,
        instanceName: AuthMicroApp.microAppId,
      );

  @override
  List<MicroAppRouteNode> get routes => const [];

  @override
  List<LocalizationsDelegate<Object?>> get localizationsDelegates => const [];

  @override
  List<DataEndpointProvider> get dataEndpoints => const [];

  @override
  List<WidgetEndpointProvider> get widgetEndpoints => const [];

  @override
  Future<void> dispose() async {}
}
