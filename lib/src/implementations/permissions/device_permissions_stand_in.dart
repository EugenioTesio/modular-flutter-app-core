import 'package:foundations/foundations.dart';

/// Stand-in for device permissions, with answers the example sets.
///
/// Use this in a micro app's example to reproduce any permission state,
/// such as a denied camera or a location service that is off, without a
/// device.
///
/// This is **not** for production: startup stops with
/// `standInInProduction` when the production environment uses it.
///
/// Built-in: the example passes it through `CoreConfiguration.overrides`,
/// and Core wraps it like the platform's permissions, so every call prints a
/// `permissions` record, marked `(stand-in)`.
///
/// Rules:
/// * [status] and [request] both answer from `statusOf`.
/// * [serviceStatus] answers from `serviceStatusOf`, or `enabled` for
///   location, Bluetooth, and phone, and `notApplicable` for the rest.
/// * [openAppSettings] answers [openAppSettingsResult].
///
/// Usage from a micro app's example:
/// ```dart
/// final configuration = CoreConfiguration(
///   // …
///   overrides: (injector) => injector.registerSingleton<DevicePermissions>(
///     DevicePermissionsStandIn(
///       statusOf: (permission) => switch (permission) {
///         CameraDevicePermission() => DevicePermissionStatus.denied,
///         _ => DevicePermissionStatus.granted,
///       },
///     ),
///   ),
/// );
/// ```
final class DevicePermissionsStandIn implements DevicePermissions {
  /// Creates a permissions stand-in.
  ///
  /// Parameters:
  /// * [statusOf] - Answer for each permission's status and request.
  /// * [serviceStatusOf] - Optional answer for each service status; defaults
  ///   to `enabled` for location, Bluetooth, and phone, and `notApplicable`
  ///   for the rest.
  /// * [openAppSettingsResult] - Optional answer of [openAppSettings];
  ///   defaults to `true`.
  const DevicePermissionsStandIn({
    required this.statusOf,
    this.serviceStatusOf,
    this.openAppSettingsResult = true,
  });

  /// Answer for each permission's status and request.
  final DevicePermissionStatus Function(DevicePermission permission) statusOf;

  /// Optional answer for each service status.
  final DevicePermissionServiceStatus Function(DevicePermission permission)?
  serviceStatusOf;

  /// Answer of [openAppSettings].
  final bool openAppSettingsResult;

  @override
  Future<DevicePermissionStatus> status(DevicePermission permission) async =>
      statusOf(permission);

  @override
  Future<DevicePermissionStatus> request(DevicePermission permission) async =>
      statusOf(permission);

  @override
  Future<DevicePermissionServiceStatus> serviceStatus(
    DevicePermission permission,
  ) async =>
      serviceStatusOf?.call(permission) ?? defaultServiceStatusOf(permission);

  @override
  Future<bool> openAppSettings() async => openAppSettingsResult;

  /// Returns `enabled` for location, Bluetooth, and phone, and
  /// `notApplicable` for any other permission.
  ///
  /// Parameters:
  /// * [permission] - The permission whose service is asked about.
  static DevicePermissionServiceStatus defaultServiceStatusOf(
    DevicePermission permission,
  ) => switch (permission) {
    LocationDevicePermission() ||
    BluetoothDevicePermission() ||
    PhoneDevicePermission() => DevicePermissionServiceStatus.enabled,
    _ => DevicePermissionServiceStatus.notApplicable,
  };
}
