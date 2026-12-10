/// @docImport '../../bootstrap/core_configuration.dart';
library;

import 'dart:async';

import 'package:foundations/foundations.dart';

import 'core_telemetry_log.dart';

/// Feature flags whose values an example sets in code, and can change while
/// the app runs.
///
/// Use this to give an example's micro apps the flag values a scenario
/// needs, by passing it as [CoreConfiguration.featureFlags]. Keep the
/// instance to change values while the app runs, the way a remote
/// configuration service would.
///
/// This is **not** a remote configuration client: values come from code
/// only. The App Shell passes its own implementation, such as one over
/// Firebase Remote Config, for values from a server.
///
/// Built-in: [CoreConfiguration.featureFlags] defaults to an empty one, so
/// every flag gives its default. Each change logs one `flags` record
/// through `dart:developer`'s `log`, except in a release build, and
/// notifies [changes].
///
/// Rules:
/// * A key with no value, or with a value of another type than the flag's,
///   gives the flag's default, and logs `fell back to default` once per key
///   until the key is set.
/// * Setting a key to the value it already has changes nothing, and
///   notifies nothing.
/// * After [dispose], [set] and [remove] still change the values, and
///   notify nothing.
///
/// Usage from a micro app example:
/// ```dart
/// final flags = CoreFeatureFlags({'new_transfers': true});
/// // In the configuration:
/// featureFlags: flags,
/// // Later, from a debug button:
/// flags.set('new_transfers', false);
/// ```
final class CoreFeatureFlags implements FeatureFlags {
  /// Creates feature flags with values set in code.
  ///
  /// Parameters:
  /// * [values] - Optional value for each flag key: a `bool`, a `String`, or
  ///   a `num`; defaults to none.
  CoreFeatureFlags([Map<String, Object> values = const {}])
    : _values = Map.of(values);

  final Map<String, Object> _values;
  final Set<String> _fellBack = {};
  final StreamController<void> _changes = StreamController.broadcast();

  /// Number of flag keys that hold a value right now, which Core's startup
  /// summary shows.
  int get valueCount => _values.length;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  T valueOf<T extends Object>(FeatureFlag<T> flag) {
    if (_values[flag.key] case final T value) return value;
    if (_fellBack.add(flag.key)) {
      CoreTelemetryLog.write(
        CoreTelemetryLog.flags(
          '${flag.key} fell back to default ${flag.defaultValue}',
        ),
      );
    }
    return flag.defaultValue;
  }

  /// Sets the value of [key], logs the change, and notifies [changes].
  ///
  /// Parameters:
  /// * [key] - The flag's key.
  /// * [value] - The new value, of the flag's type: a `bool`, a `String`, or
  ///   a `num`.
  ///
  /// Does nothing when [key] already holds [value].
  void set(String key, Object value) {
    final previous = _values[key];
    if (previous == value) return;
    _values[key] = value;
    _fellBack.remove(key);
    _changed(key, previous, value);
  }

  /// Removes the value of [key], so reads give the flag's default again,
  /// logs the change, and notifies [changes].
  ///
  /// Parameters:
  /// * [key] - The flag's key.
  ///
  /// Does nothing when [key] holds no value.
  void remove(String key) {
    if (!_values.containsKey(key)) return;
    _changed(key, _values.remove(key), null);
  }

  /// Closes [changes], without waiting for its listeners.
  ///
  /// Core never calls it: the instance belongs to the configuration.
  Future<void> dispose() async => unawaited(_changes.close());

  void _changed(String key, Object? previous, Object? value) {
    CoreTelemetryLog.write(
      CoreTelemetryLog.flags(
        '$key: ${previous ?? 'unset'} -> ${value ?? 'unset'}',
      ),
    );
    if (!_changes.isClosed) _changes.add(null);
  }
}
