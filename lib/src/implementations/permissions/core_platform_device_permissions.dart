import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:foundations/foundations.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as handler;

import 'core_permission_support_table.dart';

/// Device permissions on the platform, through `permission_handler`, and
/// `geolocator` for location accuracy and service status.
///
/// Built-in: Core shares one between every micro app as its
/// [MicroAppContext.devicePermissions], unless the host replaces it.
///
/// Rules:
/// * [status] never prompts.
/// * [request] prompts only when the system allows it, and otherwise returns
///   the current status.
/// * Location asks for while-in-use access before `always`. When precise
///   location was asked for and only approximate is allowed, the status is
///   [DevicePermissionStatus.limited], after asking for temporary precise
///   location on iOS when a purpose key is given.
/// * A permission the platform lacks, a platform without the plugin, or a
///   plugin call that fails answers [DevicePermissionStatus.unsupported].
///   A failing service check answers
///   [DevicePermissionServiceStatus.notApplicable].
final class CorePlatformDevicePermissions implements DevicePermissions {
  /// Creates the platform's device permissions.
  const CorePlatformDevicePermissions();

  static TargetPlatform get _platform => defaultTargetPlatform;

  @override
  Future<DevicePermissionStatus> status(DevicePermission permission) =>
      _guard(() async {
        final plugin = CorePermissionSupportTable.permissionFor(
          permission,
          _platform,
        );
        if (plugin == null) return DevicePermissionStatus.unsupported;
        final status = CorePermissionSupportTable.statusOf(await plugin.status);
        return permission is LocationDevicePermission
            ? _withAccuracy(permission, status, prompt: false)
            : status;
      });

  @override
  Future<DevicePermissionStatus> request(DevicePermission permission) =>
      _guard(() async {
        final plugin = CorePermissionSupportTable.permissionFor(
          permission,
          _platform,
        );
        if (plugin == null) return DevicePermissionStatus.unsupported;
        if (permission is LocationDevicePermission &&
            permission.access == LocationDevicePermissionAccess.always) {
          final whileInUse = await _requestOne(
            handler.Permission.locationWhenInUse,
          );
          if (!_isAllowed(whileInUse)) return whileInUse;
        }
        final status = await _requestOne(plugin);
        return permission is LocationDevicePermission
            ? _withAccuracy(permission, status, prompt: true)
            : status;
      });

  @override
  Future<DevicePermissionServiceStatus> serviceStatus(
    DevicePermission permission,
  ) => _guardService(() async {
    final supported =
        CorePermissionSupportTable.permissionFor(permission, _platform) != null;
    if (!supported) return DevicePermissionServiceStatus.notApplicable;
    switch (permission) {
      case LocationDevicePermission():
        return await Geolocator.isLocationServiceEnabled()
            ? DevicePermissionServiceStatus.enabled
            : DevicePermissionServiceStatus.disabled;
      case BluetoothDevicePermission():
        return _serviceOf(await handler.Permission.bluetooth.serviceStatus);
      case PhoneDevicePermission():
        return _serviceOf(await handler.Permission.phone.serviceStatus);
      default:
        return DevicePermissionServiceStatus.notApplicable;
    }
  });

  @override
  Future<bool> openAppSettings() async {
    try {
      return await handler.openAppSettings();
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<DevicePermissionStatus> _requestOne(
    handler.Permission permission,
  ) async {
    final current = CorePermissionSupportTable.statusOf(
      await permission.status,
    );
    if (current == DevicePermissionStatus.permanentlyDenied ||
        current == DevicePermissionStatus.restricted ||
        _isAllowed(current)) {
      return current;
    }
    return CorePermissionSupportTable.statusOf(await permission.request());
  }

  static bool _isAllowed(DevicePermissionStatus status) =>
      status == DevicePermissionStatus.granted ||
      status == DevicePermissionStatus.limited ||
      status == DevicePermissionStatus.provisional;

  static Future<DevicePermissionStatus> _withAccuracy(
    LocationDevicePermission permission,
    DevicePermissionStatus status, {
    required bool prompt,
  }) async {
    if (status != DevicePermissionStatus.granted ||
        permission.accuracy != LocationDevicePermissionAccuracy.precise) {
      return status;
    }
    var accuracy = await Geolocator.getLocationAccuracy();
    final purposeKey = permission.temporaryPrecisePurposeKey;
    if (prompt &&
        accuracy == LocationAccuracyStatus.reduced &&
        purposeKey != null &&
        _platform == TargetPlatform.iOS) {
      accuracy = await Geolocator.requestTemporaryFullAccuracy(
        purposeKey: purposeKey,
      );
    }
    return accuracy == LocationAccuracyStatus.reduced
        ? DevicePermissionStatus.limited
        : DevicePermissionStatus.granted;
  }

  static DevicePermissionServiceStatus _serviceOf(
    handler.ServiceStatus status,
  ) => switch (status) {
    handler.ServiceStatus.enabled => DevicePermissionServiceStatus.enabled,
    handler.ServiceStatus.disabled => DevicePermissionServiceStatus.disabled,
    handler.ServiceStatus.notApplicable =>
      DevicePermissionServiceStatus.notApplicable,
  };

  static Future<DevicePermissionStatus> _guard(
    Future<DevicePermissionStatus> Function() body,
  ) async {
    try {
      return await body();
    } on MissingPluginException {
      return DevicePermissionStatus.unsupported;
    } on PlatformException {
      return DevicePermissionStatus.unsupported;
    }
  }

  static Future<DevicePermissionServiceStatus> _guardService(
    Future<DevicePermissionServiceStatus> Function() body,
  ) async {
    try {
      return await body();
    } on MissingPluginException {
      return DevicePermissionServiceStatus.notApplicable;
    } on PlatformException {
      return DevicePermissionServiceStatus.notApplicable;
    }
  }
}
