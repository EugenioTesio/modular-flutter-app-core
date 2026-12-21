import 'dart:async';

import 'package:core_kit/core_kit.dart';
import 'package:flutter/widgets.dart';

import 'sample_screen.dart';

/// Micro app that stands for any other micro app of a host: its only screen
/// needs sign-in, and it never sees a token.
final class SampleMicroApp implements MicroApp {
  /// Identifier of the sample: `sample`.
  static const String microAppId = 'sample';

  /// Path of the sample's only route, which needs sign-in.
  static const String homePath = '/sample';

  MicroAppContext? _context;

  /// Context Core registered under the sample's id.
  MicroAppContext get context => _context!;

  @override
  String get id => microAppId;

  @override
  Set<String> get storedKeys => const {};

  @override
  Future<void> initialize() async =>
      _context = Injector.I.get<MicroAppContext>(instanceName: microAppId)!;

  @override
  List<MicroAppRouteNode> get routes => [
    MicroAppRoute(
      path: homePath,
      builder: (_, _, _) => SampleScreen(
        session: context.session,
        apiClient: context.apiClient,
        communication: context.communication,
      ),
    ),
  ];

  @override
  List<LocalizationsDelegate<Object?>> get localizationsDelegates => const [];

  @override
  List<DataEndpointProvider> get dataEndpoints => const [];

  @override
  List<WidgetEndpointProvider> get widgetEndpoints => const [];

  @override
  Future<void> dispose() async => _context = null;
}

/// Second micro app of the host, with no screens. It records every session
/// change its own context gives it.
final class SecondSampleMicroApp implements MicroApp {
  /// Identifier of the second sample: `second_sample`.
  static const String microAppId = 'second_sample';

  /// Session changes received, in order.
  final List<SessionState> changes = [];

  MicroAppContext? _context;
  StreamSubscription<SessionState>? _subscription;

  /// Context Core registered under the second sample's id.
  MicroAppContext get context => _context!;

  @override
  String get id => microAppId;

  @override
  Set<String> get storedKeys => const {};

  @override
  Future<void> initialize() async {
    final context = Injector.I.get<MicroAppContext>(instanceName: microAppId)!;
    _context = context;
    _subscription = context.session.changes.listen(changes.add);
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
  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    _context = null;
  }
}
