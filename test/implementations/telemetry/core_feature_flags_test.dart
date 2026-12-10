// Feature: Core's default feature flags hold values an example sets in code,
// change them while the app runs, log each change, and notify listeners.
import 'dart:async';

import 'package:core/core.dart';
import 'package:core/src/implementations/telemetry/core_telemetry_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const newTransfers = BoolFeatureFlag(
    key: 'new_transfers',
    defaultValue: false,
  );
  const greeting = StringFeatureFlag(key: 'greeting', defaultValue: 'Hi');
  const limit = NumberFeatureFlag(key: 'transfer_limit', defaultValue: 100);

  group('Given flags set in code', () {
    late CoreFeatureFlags flags;
    late List<String> printed;

    /// Runs [body] where the flags' log records go to [printed].
    T logged<T>(T Function() body) =>
        runZoned(body, zoneValues: {CoreTelemetryLog.sinkKey: printed.add});

    setUp(() {
      printed = [];
      flags = CoreFeatureFlags({
        'new_transfers': true,
        'transfer_limit': 250,
        'greeting': 42,
      });
    });

    tearDown(() => flags.dispose());

    test('When a configured flag is read, Then its value is returned', () {
      // When
      final values = logged(
        () => (flags.valueOf(newTransfers), flags.valueOf(limit)),
      );

      // Then
      expect(values, (true, 250));
      expect(printed, isEmpty);
    });

    test(
      'When a missing key or a value of another type is read twice, '
      'Then the default is returned and the fallback is logged once per key',
      () {
        // When
        logged(() {
          for (var i = 0; i < 2; i++) {
            flags
              ..valueOf(greeting)
              ..valueOf(
                const BoolFeatureFlag(key: 'missing', defaultValue: true),
              );
          }
        });

        // Then
        expect(logged(() => flags.valueOf(greeting)), 'Hi');
        expect(printed, [
          '[flags] host received greeting fell back to default Hi',
          '[flags] host received missing fell back to default true',
        ]);
      },
    );

    test(
      'When a value is set, '
      'Then the change is logged, listeners are notified, and reads see it',
      () async {
        // Given
        var notified = 0;
        final subscription = flags.changes.listen((_) => notified++);
        addTearDown(subscription.cancel);

        // When
        logged(() => flags.set('new_transfers', false));
        await pumpEventQueue();

        // Then
        expect(notified, 1);
        expect(printed, ['[flags] host received new_transfers: true -> false']);
        expect(flags.valueOf(newTransfers), isFalse);
      },
    );

    test('When a key is set to the value it holds, '
        'Then nothing is logged and nobody is notified', () async {
      // Given
      var notified = 0;
      final subscription = flags.changes.listen((_) => notified++);
      addTearDown(subscription.cancel);

      // When
      logged(() => flags.set('transfer_limit', 250));
      await pumpEventQueue();

      // Then
      expect(notified, 0);
      expect(printed, isEmpty);
    });

    test('When a value is removed, '
        'Then the change is logged and reads give the default again', () {
      // When
      logged(() => flags.remove('transfer_limit'));

      // Then
      expect(
        printed.first,
        '[flags] host received transfer_limit: 250 -> unset',
      );
      expect(flags.valueOf(limit), 100);
      expect(flags.valueCount, 2);
    });

    test('When a value is set after disposal, '
        'Then reads see it and nobody is notified', () async {
      // Given
      await flags.dispose();

      // When
      flags.set('greeting', 'Hello');

      // Then
      expect(flags.valueOf(greeting), 'Hello');
    });
  });
}
