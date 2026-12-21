import 'package:auth_microapp/auth_microapp.dart';
import 'package:core/core.dart';

import 'core_kit_auth_lifecycle_watcher.dart';
import 'exceptions/core_kit_auth_conflict_exception.dart';

/// Extension that adds the auth micro app to a host's Core configuration.
///
/// Use this when a host needs sign-in: the App Shell, or the example of a
/// micro app whose screens need a signed-in user.
///
/// This is **not** a way to start Core: the host still passes the result to
/// [CoreBootstrap.run].
///
/// Built-in: [withAuth] creates the [AuthMicroApp] and connects everything it
/// offers. The host passes it nothing, and keeps no reference to it.
///
/// Usage from a host:
/// ```dart
/// await CoreBootstrap.run(
///   runApp,
///   configuration: CoreConfiguration(
///     hostType: CoreHostType.example,
///     microApps: [AccountsMicroApp()],
///     // …
///   ).withAuth(),
/// );
/// ```
extension CoreKitAuth on CoreConfiguration {
  /// Returns a copy of this configuration with a new auth micro app wired in.
  ///
  /// The copy differs in five fields, and keeps every other one:
  /// * [CoreConfiguration.microApps] starts with the auth micro app, so the
  ///   session is restored before the others initialize;
  /// * [CoreConfiguration.sessionChanges] and [CoreConfiguration.signInPath]
  ///   are the auth micro app's;
  /// * [CoreConfiguration.appWrappers] starts with a widget that ends an
  ///   expired session each time the app returns to the foreground;
  /// * [CoreConfiguration.apiInterceptors] ends with the auth micro app's, so
  ///   its `Authorization` header replaces any the host's interceptors set.
  ///
  /// The auth micro app brings its own data source. For now that is
  /// [AuthDemoRemoteDataSource], so Core refuses to start in the production
  /// environment, with an [AuthDemoDataSourceInProductionException].
  ///
  /// Throws a [CoreKitAuthConflictException] that names every conflict when
  /// this configuration already has a session stream, a sign-in path, or a
  /// micro app with the id `auth`. A second call on the result finds all
  /// three.
  CoreConfiguration withAuth() {
    final conflicts = {
      if (sessionChanges != null) CoreKitAuthConflictType.sessionChanges,
      if (signInPath != null) CoreKitAuthConflictType.signInPath,
      if (microApps.any((app) => app.id == AuthMicroApp.microAppId))
        CoreKitAuthConflictType.authMicroApp,
    };
    if (conflicts.isNotEmpty) {
      throw CoreKitAuthConflictException(conflicts: conflicts);
    }
    final auth = AuthMicroApp();
    return copyWith(
      microApps: [auth, ...microApps],
      sessionChanges: auth.sessionChanges,
      signInPath: auth.signInPath,
      appWrappers: [
        CoreKitAuthLifecycleWatcher.wrapperFor(auth),
        ...appWrappers,
      ],
      apiInterceptors: [...apiInterceptors, auth.apiCallInterceptor],
    );
  }
}
