// Feature: Device permissions answer from the platform, never prompt on a
// status check, and map every Foundations permission per platform.
import 'package:core/src/implementations/permissions/core_permission_support_table.dart';
import 'package:core/src/implementations/permissions/core_platform_device_permissions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foundations/foundations.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart'
    as geo;
import 'package:permission_handler_platform_interface/permission_handler_platform_interface.dart';

import '../../support/platform_fakes.dart';

void main() {
  late PlatformFakes fakes;
  const permissions = CorePlatformDevicePermissions();

  setUp(() {
    fakes = PlatformFakes.install();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  group('Given the camera permission on Android', () {
    test('When its status is read, '
        'Then the plugin status comes back and nothing is requested', () async {
      // Given
      fakes.permissions.statuses[Permission.camera] = PermissionStatus.granted;

      // When
      final status = await permissions.status(const CameraDevicePermission());

      // Then
      expect(status, DevicePermissionStatus.granted);
      expect(fakes.permissions.requested, isEmpty);
    });

    test('When it is requested while denied, '
        'Then the system is asked and its answer comes back', () async {
      // Given
      fakes.permissions.requestAnswers[Permission.camera] =
          PermissionStatus.granted;

      // When
      final status = await permissions.request(const CameraDevicePermission());

      // Then
      expect(status, DevicePermissionStatus.granted);
      expect(fakes.permissions.requested, [Permission.camera]);
    });

    test('When it is requested while permanently denied, '
        'Then the current status comes back without a prompt', () async {
      // Given
      fakes.permissions.statuses[Permission.camera] =
          PermissionStatus.permanentlyDenied;

      // When
      final status = await permissions.request(const CameraDevicePermission());

      // Then
      expect(status, DevicePermissionStatus.permanentlyDenied);
      expect(fakes.permissions.requested, isEmpty);
    });

    test('When the plugin fails, Then the status is unsupported', () async {
      // Given
      fakes.throwing.add(PlatformFakeTarget.permissions);

      // When
      final status = await permissions.status(const CameraDevicePermission());

      // Then
      expect(status, DevicePermissionStatus.unsupported);
    });
  });

  group('Given permissions a platform lacks', () {
    test('When local network is read on iOS, '
        'Then it is unsupported and the plugin is not asked', () async {
      // Given
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      // When
      final status = await permissions.request(
        const LocalNetworkDevicePermission(),
      );

      // Then
      expect(status, DevicePermissionStatus.unsupported);
      expect(fakes.permissions.requested, isEmpty);
    });

    test('When any permission is read on macOS, '
        'Then it is unsupported and its service is not applicable', () async {
      // Given
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;

      // When
      final status = await permissions.status(const CameraDevicePermission());
      final service = await permissions.serviceStatus(
        const LocationDevicePermission(),
      );

      // Then
      expect(status, DevicePermissionStatus.unsupported);
      expect(service, DevicePermissionServiceStatus.notApplicable);
    });
  });

  group('Given the location permission', () {
    test('When always access is requested, '
        'Then while-in-use is asked for first', () async {
      // Given
      fakes.permissions.requestAnswers[Permission.locationWhenInUse] =
          PermissionStatus.granted;
      fakes.permissions.requestAnswers[Permission.locationAlways] =
          PermissionStatus.granted;

      // When
      final status = await permissions.request(
        const LocationDevicePermission(
          access: LocationDevicePermissionAccess.always,
        ),
      );

      // Then
      expect(status, DevicePermissionStatus.granted);
      expect(fakes.permissions.requested, [
        Permission.locationWhenInUse,
        Permission.locationAlways,
      ]);
    });

    test('When always access is requested and while-in-use is denied, '
        'Then always is not asked for', () async {
      // Given
      fakes.permissions.requestAnswers[Permission.locationWhenInUse] =
          PermissionStatus.denied;

      // When
      final status = await permissions.request(
        const LocationDevicePermission(
          access: LocationDevicePermissionAccess.always,
        ),
      );

      // Then
      expect(status, DevicePermissionStatus.denied);
      expect(fakes.permissions.requested, [Permission.locationWhenInUse]);
    });

    test('When precise location is read and only approximate is allowed, '
        'Then the status is limited', () async {
      // Given
      fakes.permissions.statuses[Permission.locationWhenInUse] =
          PermissionStatus.granted;
      fakes.location.accuracy = geo.LocationAccuracyStatus.reduced;

      // When
      final status = await permissions.status(const LocationDevicePermission());

      // Then
      expect(status, DevicePermissionStatus.limited);
    });

    test('When precise location is requested on iOS with a purpose key, '
        'Then temporary precise location is asked for', () async {
      // Given
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      fakes.permissions.statuses[Permission.locationWhenInUse] =
          PermissionStatus.granted;
      fakes.location.accuracy = geo.LocationAccuracyStatus.reduced;

      // When
      final status = await permissions.request(
        const LocationDevicePermission(
          temporaryPrecisePurposeKey: 'NearbyBranches',
        ),
      );

      // Then
      expect(status, DevicePermissionStatus.granted);
      expect(fakes.location.temporaryAccuracyRequests, ['NearbyBranches']);
    });

    test('When the location service is off, '
        'Then its service status is disabled', () async {
      // Given
      fakes.location.serviceEnabled = false;

      // When
      final service = await permissions.serviceStatus(
        const LocationDevicePermission(),
      );

      // Then
      expect(service, DevicePermissionServiceStatus.disabled);
    });
  });

  group('Given the other service statuses', () {
    test(
      'When Bluetooth is off and the camera is read, '
      'Then Bluetooth is disabled and the camera is not applicable',
      () async {
        // Given
        fakes.permissions.serviceStatuses[Permission.bluetooth] =
            ServiceStatus.disabled;

        // When
        final bluetooth = await permissions.serviceStatus(
          const BluetoothDevicePermission(),
        );
        final camera = await permissions.serviceStatus(
          const CameraDevicePermission(),
        );

        // Then
        expect(bluetooth, DevicePermissionServiceStatus.disabled);
        expect(camera, DevicePermissionServiceStatus.notApplicable);
      },
    );
  });

  group('Given the app settings', () {
    test('When they are opened, Then the plugin opens them', () async {
      // When
      final opened = await permissions.openAppSettings();

      // Then
      expect(opened, isTrue);
      expect(fakes.permissions.openedSettings, 1);
    });
  });

  group('Given the support table', () {
    test('When Android media permissions are looked up, '
        'Then the Android 13+ permissions are used', () {
      // When
      final videos = CorePermissionSupportTable.permissionFor(
        const VideosDevicePermission(),
        TargetPlatform.android,
      );
      final audio = CorePermissionSupportTable.permissionFor(
        const AudioFilesDevicePermission(),
        TargetPlatform.android,
      );

      // Then
      expect(videos, Permission.videos);
      expect(audio, Permission.audio);
    });

    test('When every plugin status is mapped, '
        'Then each has its own Foundations status', () {
      // When
      final mapped = PermissionStatus.values
          .map(CorePermissionSupportTable.statusOf)
          .toSet();

      // Then
      expect(mapped, hasLength(PermissionStatus.values.length));
    });
  });
}
