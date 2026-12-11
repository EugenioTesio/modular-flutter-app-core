import 'package:flutter/foundation.dart';
import 'package:foundations/foundations.dart';
import 'package:permission_handler/permission_handler.dart';

/// Table of the `permission_handler` permission that carries each
/// Foundations [DevicePermission] on iOS and Android.
///
/// Rules:
/// * The `switch` over [DevicePermission] is exhaustive with no default
///   branch, so a variant that a later Foundations release adds breaks
///   Core's build, not the app.
/// * `null` means the platform has no such permission, so Core answers
///   [DevicePermissionStatus.unsupported] and never asks the plugin.
/// * Every platform other than iOS and Android answers `null`.
/// * Android 13+ media permissions (photos, videos, audio) are used as they
///   are: Core can't read the Android version without a device-information
///   plugin, so a micro app on Android 12 or lower asks for
///   [StorageDevicePermission] instead.
abstract final class CorePermissionSupportTable {
  /// Returns the plugin permission for a Foundations permission, or `null`
  /// when the platform doesn't support it.
  ///
  /// Parameters:
  /// * [permission] - The Foundations permission.
  /// * [platform] - The platform the app runs on.
  ///
  /// For [LocationDevicePermission], it returns the permission of the
  /// requested access: while-in-use or always.
  static Permission? permissionFor(
    DevicePermission permission,
    TargetPlatform platform,
  ) {
    final ios = platform == TargetPlatform.iOS;
    final android = platform == TargetPlatform.android;
    if (!ios && !android) return null;
    Permission? either(Permission? onIos, Permission? onAndroid) =>
        ios ? onIos : onAndroid;
    return switch (permission) {
      CameraDevicePermission() => Permission.camera,
      MicrophoneDevicePermission() => Permission.microphone,
      PhotosDevicePermission(:final access) => either(
        access == PhotosDevicePermissionAccess.addOnly
            ? Permission.photosAddOnly
            : Permission.photos,
        Permission.photos,
      ),
      VideosDevicePermission() => either(Permission.photos, Permission.videos),
      AudioFilesDevicePermission() => either(null, Permission.audio),
      MediaLibraryDevicePermission() => either(Permission.mediaLibrary, null),
      MediaLocationDevicePermission() => either(
        null,
        Permission.accessMediaLocation,
      ),
      StorageDevicePermission(:final scope) => either(
        null,
        scope == StorageDevicePermissionScope.manageAll
            ? Permission.manageExternalStorage
            : Permission.storage,
      ),
      ContactsDevicePermission() => Permission.contacts,
      CalendarDevicePermission(:final access) =>
        access == CalendarDevicePermissionAccess.writeOnly
            ? Permission.calendarWriteOnly
            : Permission.calendarFullAccess,
      RemindersDevicePermission() => either(Permission.reminders, null),
      SpeechRecognitionDevicePermission() => Permission.speech,
      AssistantDevicePermission() => either(Permission.assistant, null),
      LocationDevicePermission(:final access) =>
        access == LocationDevicePermissionAccess.always
            ? Permission.locationAlways
            : Permission.locationWhenInUse,
      SensorsDevicePermission(:final access) => either(
        Permission.sensors,
        access == SensorsDevicePermissionAccess.always
            ? Permission.sensorsAlways
            : Permission.sensors,
      ),
      ActivityRecognitionDevicePermission() => either(
        Permission.sensors,
        Permission.activityRecognition,
      ),
      BluetoothDevicePermission(:final access) => either(
        Permission.bluetooth,
        switch (access) {
          BluetoothDevicePermissionAccess.scan => Permission.bluetoothScan,
          BluetoothDevicePermissionAccess.connect =>
            Permission.bluetoothConnect,
          BluetoothDevicePermissionAccess.advertise =>
            Permission.bluetoothAdvertise,
        },
      ),
      NearbyWifiDevicesDevicePermission() => either(
        null,
        Permission.nearbyWifiDevices,
      ),
      LocalNetworkDevicePermission() => either(
        null,
        Permission.accessLocalNetwork,
      ),
      NotificationsDevicePermission() => Permission.notification,
      CriticalAlertsDevicePermission() => either(
        Permission.criticalAlerts,
        null,
      ),
      NotificationPolicyDevicePermission() => either(
        null,
        Permission.accessNotificationPolicy,
      ),
      PhoneDevicePermission() => either(null, Permission.phone),
      SmsDevicePermission() => either(null, Permission.sms),
      AppTrackingDevicePermission() => either(
        Permission.appTrackingTransparency,
        null,
      ),
      BackgroundRefreshDevicePermission() => either(
        Permission.backgroundRefresh,
        null,
      ),
      IgnoreBatteryOptimizationsDevicePermission() => either(
        null,
        Permission.ignoreBatteryOptimizations,
      ),
      ScheduleExactAlarmDevicePermission() => either(
        null,
        Permission.scheduleExactAlarm,
      ),
      SystemAlertWindowDevicePermission() => either(
        null,
        Permission.systemAlertWindow,
      ),
      InstallPackagesDevicePermission() => either(
        null,
        Permission.requestInstallPackages,
      ),
    };
  }

  /// Returns the Foundations status of a plugin status; the two map one to
  /// one.
  ///
  /// Parameters:
  /// * [status] - The plugin's status.
  static DevicePermissionStatus statusOf(PermissionStatus status) =>
      switch (status) {
        PermissionStatus.granted => DevicePermissionStatus.granted,
        PermissionStatus.limited => DevicePermissionStatus.limited,
        PermissionStatus.provisional => DevicePermissionStatus.provisional,
        PermissionStatus.denied => DevicePermissionStatus.denied,
        PermissionStatus.permanentlyDenied =>
          DevicePermissionStatus.permanentlyDenied,
        PermissionStatus.restricted => DevicePermissionStatus.restricted,
      };
}
