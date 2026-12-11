// Feature: Each permission status check, request, and service status logs
// one `permissions` record, named after the micro app, and the result comes
// back unchanged (FR-027).
import 'package:core/core.dart';
import 'package:core/src/console/core_console.dart';
import 'package:core/src/implementations/permissions/micro_app_device_permissions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> records;
  late MicroAppDevicePermissions permissions;

  setUp(() {
    records = [];
    permissions = MicroAppDevicePermissions(
      inner: const _FixedPermissions(),
      owner: 'transfers',
      console: CoreConsole(
        environment: AppInfoEnvironment.development,
        sink: records.add,
      ),
    );
  });

  group("Given a micro app's device permissions", () {
    test('When it checks, requests, and asks for the service status, '
        'Then each call logs one record with its result', () async {
      // When
      final status = await permissions.status(const CameraDevicePermission());
      final requested = await permissions.request(
        const CameraDevicePermission(),
      );
      final service = await permissions.serviceStatus(
        const CameraDevicePermission(),
      );

      // Then
      expect(status, DevicePermissionStatus.denied);
      expect(requested, DevicePermissionStatus.permanentlyDenied);
      expect(service, DevicePermissionServiceStatus.notApplicable);
      expect(records, [
        '[permissions] transfers received status CameraDevicePermission() '
            '-> denied',
        '[permissions] transfers received request CameraDevicePermission() '
            '-> permanentlyDenied',
        '[permissions] transfers received serviceStatus '
            'CameraDevicePermission() -> notApplicable',
      ]);
    });

    test('When it opens the app settings, Then nothing is logged', () async {
      // When
      await permissions.openAppSettings();

      // Then
      expect(records, isEmpty);
    });
  });
}

final class _FixedPermissions implements DevicePermissions {
  const _FixedPermissions();

  @override
  Future<DevicePermissionStatus> status(DevicePermission permission) async =>
      DevicePermissionStatus.denied;

  @override
  Future<DevicePermissionStatus> request(DevicePermission permission) async =>
      DevicePermissionStatus.permanentlyDenied;

  @override
  Future<DevicePermissionServiceStatus> serviceStatus(
    DevicePermission permission,
  ) async => DevicePermissionServiceStatus.notApplicable;

  @override
  Future<bool> openAppSettings() async => true;
}
