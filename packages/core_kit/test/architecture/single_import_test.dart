// Feature: One import for a host with sign-in
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group("Given the test host's startup code", () {
    test('When its imports are read, '
        'Then they are only core_kit and the state adapter', () {
      // Given
      final source = File('test/support/sample_host_startup.dart')
          .readAsStringSync();
      // When
      final imports = RegExp(
        r"^import\s+'([^']+)'",
        multiLine: true,
      ).allMatches(source).map((match) => match.group(1)!).toSet();
      // Then
      expect(imports, {
        'package:core_kit/core_kit.dart',
        'package:switchable_state_riverpod/switchable_state_riverpod.dart',
      });
    });
  });
}
