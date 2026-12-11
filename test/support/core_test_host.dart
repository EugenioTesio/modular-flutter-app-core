// Configuration of a test host over the sample micro apps: a `/home` host
// route, Core's default telemetry, and screens that show plain text.
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/bootstrap/core_startup.dart';
import 'package:core/src/injection/injector_impl.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:switchable_state_bloc/switchable_state_bloc.dart';

import 'sample_micro_apps/accounts_sample.dart';
import 'sample_micro_apps/transfers_sample.dart';

/// Test host over the sample micro apps.
abstract final class CoreTestHost {
  /// Initializes an empty [InjectorImpl] as `Injector.I` for the current
  /// test, so a test can register Core's services with
  /// [InjectorImpl.registerCoreService] and build a facade over them.
  ///
  /// The injector is disposed and closed when the test ends.
  static InjectorImpl initInjector() {
    final injector = InjectorImpl(
      hostType: CoreHostType.example,
      storedKeysByMicroApp: const {},
      onWarning: (_) {},
    );
    final instance = Injector.init(injector);
    addTearDown(() async {
      instance.dispose();
      await injector.close();
    });
    return injector;
  }

  /// Base address of the development environment.
  static final baseUrl = Uri.parse('https://dev.api.example.com');

  /// Host route at `/home`.
  static final home = MicroAppRoute(
    path: '/home',
    requiresAuthentication: false,
    builder: (context, parameters, body) => const SampleScreen(title: 'Home'),
  );

  /// Host route at `/sign-in`, which needs no sign-in.
  static final signIn = MicroAppRoute(
    path: '/sign-in',
    requiresAuthentication: false,
    builder: (context, parameters, body) =>
        const SampleScreen(title: 'Sign in'),
  );

  /// User that the default session stream signs in.
  static const tester = Authenticated(UserIdentity(userId: 'tester'));

  /// Returns a stream that publishes [state] and stays open.
  ///
  /// Parameters:
  /// * [state] - The state to publish; defaults to [tester].
  static Stream<SessionState> sessionOf([SessionState state = tester]) =>
      Stream.multi((controller) => controller.add(state));

  /// Returns a configuration over [microApps], opening at [initialLocation],
  /// for a micro app's example unless [hostType] says otherwise. The user is
  /// signed in as [tester] unless [withSession] is `false`, and sign-in is
  /// at [signInPath].
  static CoreConfiguration configuration({
    required List<MicroApp> microApps,
    CoreHostType hostType = CoreHostType.example,
    String initialLocation = '/home',
    AppInfoEnvironment environment = AppInfoEnvironment.development,
    bool withSession = true,
    String? signInPath = '/sign-in',
  }) => CoreConfiguration(
    hostType: hostType,
    microApps: microApps,
    host: ModularAppHost(routes: [home, signIn]),
    sessionChanges: withSession ? sessionOf() : null,
    signInPath: signInPath,
    environment: environment,
    environmentValues: {environment: CoreEnvironmentValues(baseUrl: baseUrl)},
    stateAdapter: const CubitStateAdapter(),
    initialLocation: initialLocation,
    notFoundBuilder: (context, location) =>
        SampleScreen(title: 'No screen at $location'),
    startupExceptionBuilder: (context, details, retry) => GestureDetector(
      onTap: retry,
      child: SampleScreen(title: 'Startup failed: $details'),
    ),
  );

  /// Starts [configuration] with `tester.pumpWidget`, settles, and tears
  /// down at the end of the test. Core's console records go to [printed],
  /// or nowhere.
  static Future<CoreRuntime> start(
    WidgetTester tester,
    CoreConfiguration configuration, {
    bool isReleaseBuild = false,
    void Function(Object error, StackTrace stackTrace)? onStartupException,
    FutureOr<void> Function(Widget app)? runner,
    List<String>? printed,
  }) async {
    final runtime = await CoreStartup.run(
      runner ?? tester.pumpWidget,
      configuration: configuration,
      onStartupException: onStartupException,
      isReleaseBuild: isReleaseBuild,
      consoleSink: printed?.add ?? (_) {},
    );
    addTearDown(runtime.dispose);
    await tester.pumpAndSettle();
    return runtime;
  }

  /// Returns the sample micro apps: accounts, then transfers.
  static (AccountsSample, TransfersSample) samples() =>
      (AccountsSample(), TransfersSample());
}
