// Feature: An example reproduces any permission state with
// DevicePermissionsStandIn, whose records are marked, and production
// refuses it.
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/core_test_host.dart';
import '../../support/platform_fakes.dart';
import '../../support/sample_micro_apps/transfers_sample.dart';

const _camera = CameraDevicePermission();

DevicePermissionsStandIn _standIn({
  DevicePermissionServiceStatus Function(DevicePermission)? serviceStatusOf,
  bool openAppSettingsResult = true,
}) => DevicePermissionsStandIn(
  statusOf: (permission) => switch (permission) {
    CameraDevicePermission() => DevicePermissionStatus.permanentlyDenied,
    _ => DevicePermissionStatus.granted,
  },
  serviceStatusOf: serviceStatusOf,
  openAppSettingsResult: openAppSettingsResult,
);

void main() {
  group('Given a permissions stand-in', () {
    test('When status and request are asked, '
        'Then both answer from its function', () async {
      // Given
      final standIn = _standIn();

      // Then
      expect(
        await standIn.status(_camera),
        DevicePermissionStatus.permanentlyDenied,
      );
      expect(
        await standIn.request(_camera),
        DevicePermissionStatus.permanentlyDenied,
      );
      expect(
        await standIn.request(const ContactsDevicePermission()),
        DevicePermissionStatus.granted,
      );
    });

    test(
      'When service status is asked without an answer, Then location, '
      'Bluetooth, and phone are enabled, and the rest not applicable',
      () async {
        // Given
        final standIn = _standIn();

        // Then
        expect(
          await standIn.serviceStatus(const LocationDevicePermission()),
          DevicePermissionServiceStatus.enabled,
        );
        expect(
          await standIn.serviceStatus(const BluetoothDevicePermission()),
          DevicePermissionServiceStatus.enabled,
        );
        expect(
          await standIn.serviceStatus(const PhoneDevicePermission()),
          DevicePermissionServiceStatus.enabled,
        );
        expect(
          await standIn.serviceStatus(_camera),
          DevicePermissionServiceStatus.notApplicable,
        );
      },
    );

    test('When the example sets service status and the settings result, '
        'Then those answers come back', () async {
      // Given
      final standIn = _standIn(
        serviceStatusOf: (_) => DevicePermissionServiceStatus.disabled,
        openAppSettingsResult: false,
      );

      // Then
      expect(
        await standIn.serviceStatus(const LocationDevicePermission()),
        DevicePermissionServiceStatus.disabled,
      );
      expect(await standIn.openAppSettings(), isFalse);
    });
  });

  group(
    'Given an example that overrides device permissions with a stand-in',
    () {
      testWidgets('When a micro app requests a permission, '
          'Then the record is marked (stand-in)', (tester) async {
        // Given
        PlatformFakes.install();
        final transfers = TransfersSample();
        final records = <String>[];
        await CoreTestHost.start(
          tester,
          CoreTestHost.configuration(microApps: [transfers]).copyWith(
            overrides: (injector) =>
                injector.registerSingleton<DevicePermissions>(_standIn()),
          ),
          printed: records,
        );

        // When
        await transfers.context.devicePermissions.request(_camera);

        // Then
        expect(
          records.last,
          '[permissions] transfers received request CameraDevicePermission() '
          '-> permanentlyDenied (stand-in)',
        );
        expect(
          records.firstWhere(
            (r) => r.startsWith('[startup] host environment:'),
          ),
          contains('device permissions: stand-in'),
        );
      });

      testWidgets('When the environment is production, '
          'Then startup stops with standInInProduction', (tester) async {
        // Given
        PlatformFakes.install();
        Object? exception;

        // When
        await CoreTestHost.start(
          tester,
          CoreTestHost.configuration(
            microApps: [TransfersSample()],
            environment: AppInfoEnvironment.production,
          ).copyWith(
            overrides: (injector) =>
                injector.registerSingleton<DevicePermissions>(_standIn()),
          ),
          onStartupException: (error, _) => exception = error,
        );

        // Then
        expect([
          for (final problem in (exception! as CoreStartupException).problems)
            problem.type,
        ], contains(CoreStartupProblemType.standInInProduction));
      });
    },
  );
}
