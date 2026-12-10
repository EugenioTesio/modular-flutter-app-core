// Feature: Core's inter-module communication passes Foundations'
// conformance cases C01–C17 (FR-035, SC-007; contracts/inter-module.md I5).
import 'package:core/src/implementations/inter_module/core_inter_module_facade.dart';
import 'package:core/src/implementations/inter_module/core_inter_module_registry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foundations/testing.dart';

import '../../support/core_test_host.dart';

void main() {
  group('Given a fresh registry and facade for every case', () {
    test('When the cases are listed, Then C01 to C17 are all present', () {
      // When
      final ids = InterModuleConformance.cases.map((c) => c.id).toList();

      // Then
      expect(ids, [
        for (var n = 1; n <= 17; n++) 'C${n.toString().padLeft(2, '0')}',
      ]);
    });

    for (final conformanceCase in InterModuleConformance.cases) {
      test('When case ${conformanceCase.id} runs, Then it passes', () async {
        // Given
        final injector = CoreTestHost.initInjector();
        CoreInterModuleFacade create() {
          injector.registerCoreService(CoreInterModuleRegistry());
          return CoreInterModuleFacade();
        }

        // When
        final result = await conformanceCase.run(create);

        // Then
        expect(result.passed, isTrue, reason: result.message);
      });
    }
  });
}
