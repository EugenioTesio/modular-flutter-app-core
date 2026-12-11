// Feature: Core's dependency allow-list (FR-002, FR-004, SC-009;
// contracts/public-surface.md "Dependencies").
// Runtime dependencies are exactly the allow-list. Foundations is pinned by a
// release tag. No vendor SDK, state-management adapter, micro app, or App
// Shell is a runtime dependency.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// The allow-list and the forbidden names, from the public-surface contract.
abstract final class CoreDependencyRules {
  /// Runtime dependencies Core must have, and no others.
  static const allowedRuntime = {
    'flutter',
    'flutter_localizations',
    'foundations',
    'go_router',
    'dio',
    'shared_preferences',
    'flutter_secure_storage',
    'permission_handler',
    'geolocator',
    'package_info_plus',
    'clock',
    'get_it',
  };

  /// Whether [name] is a package that must never be a runtime dependency:
  /// a vendor SDK, a state-management adapter or library, a micro app, or
  /// the App Shell.
  static bool isForbidden(String name) =>
      name.startsWith('firebase_') ||
      name.startsWith('cloud_') ||
      name.startsWith('switchable_state_') ||
      name.endsWith('_microapp') ||
      name.endsWith('_micro_app') ||
      const {
        'app_shell',
        'sentry_flutter',
        'datadog_flutter_plugin',
        'amplitude_flutter',
        'mixpanel_flutter',
        'launchdarkly_flutter_client_sdk',
        'flutter_riverpod',
        'riverpod',
        'flutter_bloc',
        'bloc',
        'provider',
      }.contains(name);
}

void main() {
  group("Given Core's pubspec.yaml", () {
    late YamlMap dependencies;

    setUp(() {
      final pubspec =
          loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
      dependencies = pubspec['dependencies'] as YamlMap? ?? YamlMap();
    });

    test('When its runtime dependencies are read, '
        'Then they are exactly the allow-list', () {
      // When
      final runtime = dependencies.keys.cast<String>().toSet();

      // Then
      expect(runtime, CoreDependencyRules.allowedRuntime);
    });

    test('When the foundations dependency is read, '
        'Then it is a git dependency on a release tag', () {
      // When
      final foundations = dependencies['foundations'] as YamlMap;
      final git = foundations['git'] as YamlMap;

      // Then
      expect(
        git['url'],
        'https://github.com/EugenioTesio/modular-flutter-app-foundations.git',
      );
      expect(git['ref'], 'v0.5.0');
      expect(git['ref'] as String, matches(RegExp(r'^v\d+\.\d+\.\d+$')));
    });

    test('When its runtime dependencies are read, '
        'Then no vendor SDK, adapter, micro app, or App Shell is among '
        'them', () {
      // When
      final runtime = dependencies.keys.cast<String>();

      // Then
      expect(runtime.where(CoreDependencyRules.isForbidden), isEmpty);
    });
  });

  group('Given the forbidden-name check', () {
    test('When it checks vendor, adapter, and micro app names, '
        'Then it rejects each of them', () {
      // Given
      const names = [
        'firebase_analytics',
        'firebase_crashlytics',
        'switchable_state_riverpod',
        'accounts_microapp',
        'app_shell',
      ];

      // When
      final rejected = names.where(CoreDependencyRules.isForbidden);

      // Then
      expect(rejected, names);
    });

    test('When it checks the allow-list, Then it accepts every name', () {
      // When
      final rejected = CoreDependencyRules.allowedRuntime.where(
        CoreDependencyRules.isForbidden,
      );

      // Then
      expect(rejected, isEmpty);
    });
  });
}
