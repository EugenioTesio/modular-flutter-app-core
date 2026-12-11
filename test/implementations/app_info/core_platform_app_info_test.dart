// Feature: App information comes from the platform, with the environment
// from the configuration, and falls back to empty values with a warning.
import 'package:core/src/implementations/app_info/core_platform_app_info.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foundations/foundations.dart';

import '../../support/platform_fakes.dart';

void main() {
  group('Given a platform that answers', () {
    test(
      'When the app information is read, '
      'Then the platform fields and the configured environment come back',
      () async {
        // Given
        PlatformFakes.install(
          appName: 'Bank',
          appVersion: '2.1.0',
          buildNumber: '7',
        );
        final warnings = <String>[];

        // When
        final info = await CorePlatformAppInfo.read(
          environment: AppInfoEnvironment.staging,
          onWarning: warnings.add,
        );

        // Then
        expect(info.appName, 'Bank');
        expect(info.version, '2.1.0');
        expect(info.buildNumber, '7');
        expect(info.environment, AppInfoEnvironment.staging);
        expect(warnings, isEmpty);
      },
    );
  });

  group('Given a platform that fails', () {
    test('When the app information is read, '
        'Then the fields are empty and a warning is logged', () async {
      // Given
      final warnings = <String>[];

      // When
      final info = await CorePlatformAppInfo.read(
        environment: AppInfoEnvironment.development,
        onWarning: warnings.add,
        load: () => throw PlatformException(code: 'failed'),
      );

      // Then
      expect(info.appName, isEmpty);
      expect(info.version, isEmpty);
      expect(info.buildNumber, isEmpty);
      expect(info.environment, AppInfoEnvironment.development);
      expect(warnings, hasLength(1));
    });
  });
}
