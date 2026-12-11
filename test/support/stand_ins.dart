// Stand-ins that the sample startups pass, so the transfers example runs
// without the accounts micro app, the auth micro app, or a device: a stub for
// `/accounts/v1/balances`, a permissions stand-in, and a test stream of
// session states (FR-077). SC-002's line count doesn't include this file.
import 'dart:async';

import 'package:core/core.dart';

/// Stand-ins for the transfers example.
final class SampleStandIns {
  /// Creates the stand-ins. The session stream first publishes [first].
  ///
  /// Parameters:
  /// * [first] - The first session state; defaults to [signedIn].
  SampleStandIns({SessionState first = signedIn}) {
    sessions.add(first);
  }

  /// User that the session stream signs in by default.
  static const signedIn = Authenticated(UserIdentity(userId: 'tester'));

  /// Balance that [balancesStub] answers.
  static const balance = <String, Object?>{'accountId': 'a1', 'balance': 120.5};

  /// Stub for the accounts micro app's `/accounts/v1/balances`.
  static const balancesStub = CoreInterModuleStubDataEndpoint.fixed(
    url: '/accounts/v1/balances',
    requiredParameters: {'accountId'},
    response: InterModuleCommunicationResponse.success(balance),
  );

  /// Permissions stand-in: the camera is denied for good, the rest granted.
  static const permissions = DevicePermissionsStandIn(statusOf: _statusOf);

  /// Stream of session states, standing in for the auth micro app.
  final StreamController<SessionState> sessions = StreamController();

  /// Registers [permissions] in place of Core's device permissions.
  static void overrides(InjectorAbstraction injector) =>
      injector.registerSingleton<DevicePermissions>(permissions);

  /// Closes the session stream.
  Future<void> close() => sessions.close();

  static DevicePermissionStatus _statusOf(DevicePermission permission) =>
      switch (permission) {
        CameraDevicePermission() => DevicePermissionStatus.permanentlyDenied,
        _ => DevicePermissionStatus.granted,
      };
}
