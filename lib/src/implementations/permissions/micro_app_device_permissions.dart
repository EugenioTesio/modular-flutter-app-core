import 'package:foundations/foundations.dart';

import '../../console/core_console.dart';
import '../../console/core_console_line.dart';
import 'device_permissions_stand_in.dart';

/// [DevicePermissions] of one micro app, over the implementation in use,
/// that logs each call.
///
/// Built-in: Core wraps the platform's permissions, or the host's
/// replacement, once per micro app as its
/// [MicroAppContext.devicePermissions].
///
/// Rules:
/// * Each [status], [request], and [serviceStatus] logs one `permissions`
///   record: `<call> <permission> -> <result>`, named after the micro app.
/// * [openAppSettings] logs nothing.
/// * Every call goes to the inner implementation unchanged, and its result
///   comes back unchanged.
final class MicroAppDevicePermissions implements DevicePermissions {
  /// Creates the permissions of one micro app.
  ///
  /// Parameters:
  /// * [inner] - The implementation in use.
  /// * [owner] - The micro app id that the records name, or `host`.
  /// * [console] - Optional console that receives the records; `null` logs
  ///   nothing.
  const MicroAppDevicePermissions({
    required this.inner,
    required this.owner,
    this.console,
  });

  /// Implementation that answers every call.
  final DevicePermissions inner;

  /// Micro app id that the records name, or `host`.
  final String owner;

  /// Optional console that receives the records.
  final CoreConsole? console;

  @override
  Future<DevicePermissionStatus> status(DevicePermission permission) async =>
      _logged('status', permission, await inner.status(permission));

  @override
  Future<DevicePermissionStatus> request(DevicePermission permission) async =>
      _logged('request', permission, await inner.request(permission));

  @override
  Future<DevicePermissionServiceStatus> serviceStatus(
    DevicePermission permission,
  ) async => _logged(
    'serviceStatus',
    permission,
    await inner.serviceStatus(permission),
  );

  @override
  Future<bool> openAppSettings() => inner.openAppSettings();

  T _logged<T extends Enum>(
    String call,
    DevicePermission permission,
    T result,
  ) {
    console?.emit(
      CoreConsoleLine(
        tag: CoreConsoleTag.permissions,
        owner: owner,
        direction: CoreConsoleDirection.received,
        details: '$call $permission -> ${result.name}',
        marks: [if (inner is DevicePermissionsStandIn) CoreConsoleMark.standIn],
      ),
    );
    return result;
  }
}
