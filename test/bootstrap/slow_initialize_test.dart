// Feature: Outside release builds, Core names a micro app whose initialize
// still runs after 10 seconds, and sets no time limit.
import 'package:core/core.dart';
import 'package:core/src/bootstrap/core_startup.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/core_test_host.dart';
import '../support/platform_fakes.dart';
import '../support/sample_micro_apps/transfers_sample.dart';

/// Transfers sample whose `initialize` takes [duration].
final class _SlowTransfers extends TransfersSample {
  _SlowTransfers(this.duration);

  final Duration duration;

  @override
  Future<void> initialize() async {
    await Future<void>.delayed(duration);
    await super.initialize();
  }
}

/// Starts Core while advancing fake time, so slow initializers finish.
Future<CoreRuntime> _startSlow(
  WidgetTester tester,
  CoreConfiguration configuration, {
  bool isReleaseBuild = false,
  List<String>? printed,
}) async {
  final started = CoreStartup.run(
    (_) {},
    configuration: configuration,
    isReleaseBuild: isReleaseBuild,
    consoleSink: printed?.add ?? (_) {},
  );
  for (var second = 0; second < 20; second++) {
    await tester.pump(const Duration(seconds: 1));
  }
  final runtime = await started;
  addTearDown(runtime.dispose);
  return runtime;
}

void main() {
  setUp(PlatformFakes.install);

  group('Given a micro app whose initialize takes 15 seconds', () {
    testWidgets('When Core starts outside a release build, '
        'Then one warning names it and startup still completes', (
      tester,
    ) async {
      // Given
      final printed = <String>[];

      // When
      final runtime = await _startSlow(
        tester,
        CoreTestHost.configuration(
          microApps: [_SlowTransfers(const Duration(seconds: 15))],
        ),
        printed: printed,
      );

      // Then
      expect(printed.where((record) => record.contains('still initializing')), [
        '[startup] host WARNING micro app transfers is still initializing '
            'after 10 s',
      ]);
      expect(runtime.state, CoreRuntimeState.running);
    });

    testWidgets('When Core starts in a release build, '
        'Then no warning prints', (tester) async {
      // Given
      final printed = <String>[];

      // When
      await _startSlow(
        tester,
        CoreTestHost.configuration(
          microApps: [_SlowTransfers(const Duration(seconds: 15))],
        ),
        isReleaseBuild: true,
        printed: printed,
      );

      // Then
      expect(
        printed.where((record) => record.startsWith('[startup]')),
        isEmpty,
      );
    });
  });

  group('Given a micro app whose initialize takes 5 seconds', () {
    testWidgets('When Core starts, Then no warning prints', (tester) async {
      // Given
      final printed = <String>[];

      // When
      await _startSlow(
        tester,
        CoreTestHost.configuration(
          microApps: [_SlowTransfers(const Duration(seconds: 5))],
        ),
        printed: printed,
      );

      // Then
      expect(
        printed.where((record) => record.contains('still initializing')),
        isEmpty,
      );
    });
  });
}
