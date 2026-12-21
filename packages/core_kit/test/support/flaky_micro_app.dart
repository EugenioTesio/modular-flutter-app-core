import 'package:core_kit/core_kit.dart';
import 'package:flutter/widgets.dart';

/// Micro app whose [initialize] throws on the first call only, for Core's
/// startup retry.
final class FlakyMicroApp implements MicroApp {
  /// Number of times [initialize] was called.
  int initializeCount = 0;

  @override
  String get id => 'flaky';

  @override
  Set<String> get storedKeys => const {};

  @override
  Future<void> initialize() async {
    initializeCount++;
    if (initializeCount == 1) {
      throw StateError('flaky: first initialize fails on purpose');
    }
  }

  @override
  List<MicroAppRouteNode> get routes => const [];

  @override
  List<LocalizationsDelegate<Object?>> get localizationsDelegates => const [];

  @override
  List<DataEndpointProvider> get dataEndpoints => const [];

  @override
  List<WidgetEndpointProvider> get widgetEndpoints => const [];

  @override
  Future<void> dispose() async {}
}
