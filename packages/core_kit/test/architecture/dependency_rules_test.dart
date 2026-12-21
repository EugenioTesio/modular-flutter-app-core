// Feature: Dependency rules
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  group('Given the package pubspec', () {
    late YamlMap dependencies;
    setUp(() {
      final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync());
      dependencies = (pubspec as YamlMap)['dependencies'] as YamlMap;
    });

    test('When its runtime dependencies are read, '
        'Then they are only Flutter, Core, and the auth micro app', () {
      // When
      final names = dependencies.keys.toSet();
      // Then
      expect(names, {'flutter', 'core', 'auth_microapp'});
    });

    test('When the Core dependency is read, '
        'Then it is the Core of the same commit, by path', () {
      // When
      final core = dependencies['core'] as YamlMap;
      // Then
      expect(core, {'path': '../..'});
    });

    test('When the auth micro app dependency is read, '
        'Then it is pinned to the v0.1.1 tag', () {
      // When
      final git = (dependencies['auth_microapp'] as YamlMap)['git'] as YamlMap;
      // Then
      expect(git['ref'], 'v0.1.1');
    });
  });
}
