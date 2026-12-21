import 'dart:async';

import 'package:core_kit/core_kit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'core_kit_test_data_source_micro_app.dart';
import 'core_kit_test_store.dart';
import 'sample_host_screens.dart';
import 'sample_host_startup.dart';

/// Host that core_kit's tests start: the real Core, from the configuration
/// that [SampleHostStartup] builds with `.withAuth()`.
///
/// Its stores are in memory, registered through
/// `CoreConfiguration.overrides`. A test-only micro app, listed before the
/// auth micro app, registers a demo data source with no delay, unless the
/// test keeps the auth micro app's own.
///
/// Core reads app information through plugins that `flutter test` doesn't
/// register. Core goes on without them, but their replies arrive on the real
/// event loop, which a widget test doesn't run while it waits. So the host
/// starts Core without awaiting it, and alternates turns of the real event
/// loop with pumps until Core hands over its app.
final class CoreKitTestHost {
  CoreKitTestHost._({required this.secureStore});

  /// Address used by tests that send no call. `.invalid` never resolves.
  static final Uri defaultBaseUrl = Uri.parse('https://api.core-kit.invalid');

  /// Secure store, which holds the auth micro app's session.
  final CoreKitTestStore secureStore;

  /// General store, which Core also reads.
  final CoreKitTestStore generalStore = CoreKitTestStore();

  /// Errors that stopped a startup, in order.
  final List<Object> startupExceptions = [];

  CoreRuntime? _runtime;
  Widget? _pendingApp;

  /// Starts the host, and settles on its first screen.
  ///
  /// Parameters:
  /// * [tester] - The widget tester to pump the app with.
  /// * [microApps] - The host's micro apps, without the auth micro app.
  /// * [baseUrl] - Optional address; defaults to [defaultBaseUrl].
  /// * [environment] - Environment to start in; defaults to development.
  /// * [apiInterceptors] - The host's own interceptors; defaults to none.
  /// * [dataSource] - Optional data source to register first; defaults to a
  ///   demo with no delay.
  /// * [keepsDefaultDataSource] - Whether nothing is registered first, so
  ///   the auth micro app uses its own; defaults to `false`.
  /// * [secureStore] - Optional secure store, such as an earlier host's;
  ///   defaults to an empty one.
  static Future<CoreKitTestHost> start(
    WidgetTester tester, {
    required List<MicroApp> microApps,
    Uri? baseUrl,
    AppInfoEnvironment environment = AppInfoEnvironment.development,
    List<ApiCallInterceptor> apiInterceptors = const [],
    AuthRemoteDataSource? dataSource,
    bool keepsDefaultDataSource = false,
    CoreKitTestStore? secureStore,
  }) async {
    final host = CoreKitTestHost._(
      secureStore: secureStore ?? CoreKitTestStore(),
    );
    addTearDown(() async => host._runtime?.dispose());
    final configuration = SampleHostStartup.configuration(
      microApps: microApps,
      baseUrl: baseUrl ?? defaultBaseUrl,
      notFoundBuilder: SampleHostScreens.notFound,
      startupExceptionBuilder: SampleHostScreens.startupFailed,
      environment: environment,
      apiInterceptors: apiInterceptors,
    );
    final registrar = CoreKitTestDataSourceMicroApp(
      dataSource ?? AuthDemoRemoteDataSource(delay: Duration.zero),
    );
    CoreRuntime? runtime;
    unawaited(
      CoreBootstrap.run(
        (app) => host._pendingApp = app,
        configuration: configuration.copyWith(
          microApps: [
            if (!keepsDefaultDataSource) registrar,
            ...configuration.microApps,
          ],
          overrides: (injector) => injector
            ..registerSingleton<KeyValueStore>(host.generalStore)
            ..registerSingleton<SecureKeyValueStore>(host.secureStore),
        ),
        onStartupException: (error, stackTrace) =>
            host.startupExceptions.add(error),
      ).then((value) => runtime = value),
    );
    await driveUntil(tester, () => runtime != null);
    host._runtime = runtime;
    await host._pumpPendingApp(tester);
    return host;
  }

  /// Fills the sign-in form, submits it, and settles.
  ///
  /// Parameters:
  /// * [tester] - The widget tester to drive the form with.
  /// * [username] - Demo username; defaults to `ada`.
  /// * [password] - Its password; defaults to `ada`'s.
  static Future<void> signIn(
    WidgetTester tester, {
    String username = 'ada',
    String password = 'demo-pass-1',
  }) async {
    await tester.enterText(find.byType(EditableText).at(0), username);
    await tester.enterText(find.byType(EditableText).at(1), password);
    await tester.tap(signInAction);
    await tester.pumpAndSettle();
  }

  /// Finder of the sign-in screen's action, there only on that screen.
  static Finder get signInAction => find.widgetWithText(DsButton, 'Sign in');

  /// Alternates a turn of the real event loop with a pump until [isDone].
  ///
  /// Each pump moves the test's fake time by 1 ms: a pump with no duration
  /// runs no timers, and Core's network client waits on some.
  ///
  /// Parameters:
  /// * [tester] - The widget tester to pump with.
  /// * [isDone] - Whether to stop.
  static Future<void> driveUntil(
    WidgetTester tester,
    bool Function() isDone,
  ) async {
    for (var turn = 0; turn < 500 && !isDone(); turn++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 1));
    }
    if (!isDone()) fail('Not done within 500 turns');
  }

  /// Taps "Try again" on the startup failed screen, and settles on what
  /// Core's retry shows.
  ///
  /// Parameters:
  /// * [tester] - The widget tester to tap and pump with.
  Future<void> retry(WidgetTester tester) async {
    await tester.tap(find.text('Try again'));
    await driveUntil(tester, () => _pendingApp != null);
    await _pumpPendingApp(tester);
  }

  /// Disposes Core and removes its app, as closing the app does.
  ///
  /// Parameters:
  /// * [tester] - The widget tester to pump with.
  Future<void> stop(WidgetTester tester) async {
    final runtime = _runtime!;
    _runtime = null;
    var isDisposed = false;
    unawaited(runtime.dispose().then((_) => isDisposed = true));
    await driveUntil(tester, () => isDisposed);
    await tester.pumpWidget(const SizedBox.shrink());
  }

  Future<void> _pumpPendingApp(WidgetTester tester) async {
    final app = _pendingApp;
    _pendingApp = null;
    if (app != null) await tester.pumpWidget(app);
    await tester.pumpAndSettle();
  }
}
