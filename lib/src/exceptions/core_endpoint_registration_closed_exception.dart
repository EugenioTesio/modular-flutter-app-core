/// @docImport '../../core.dart';
library;

import 'package:foundations/foundations.dart';

/// Exception thrown when code registers an endpoint after startup.
///
/// Use this to find a wiring mistake: an endpoint registered from a micro
/// app's `initialize` callback after it returned, from a button, or from any
/// other code that runs once the app has started.
///
/// This is **not** returned in an [Err]: it is thrown, because the
/// registration can never succeed at that point. Declare endpoints through
/// [MicroApp.dataEndpoints] and [MicroApp.widgetEndpoints] instead.
///
/// Built-in: Core closes both endpoint registries once the host's single
/// registration ends, so a 404 `endpoint_not_registered` always means that
/// the micro app isn't in this build. A later
/// [InterModuleCommunication.register] or
/// [InterModuleCommunication.registerWidget] throws this exception, and the
/// registry doesn't change.
///
/// Usage from a micro app's test:
/// ```dart
/// expect(
///   () => communication.register(endpoint: endpoint, handler: handler),
///   throwsA(isA<CoreEndpointRegistrationClosedException>()),
/// );
/// ```
final class CoreEndpointRegistrationClosedException implements Exception {
  /// Creates a registration-closed exception.
  ///
  /// Parameters:
  /// * [url] - The address that was registered too late.
  /// * [type] - The registry, data or UI, that it was registered in.
  const CoreEndpointRegistrationClosedException({
    required this.url,
    required this.type,
  });

  /// Address that was registered too late, such as `/accounts/v1/details`.
  final String url;

  /// Registry, data or UI, that the address was registered in.
  final EndpointType type;

  @override
  String toString() =>
      'CoreEndpointRegistrationClosedException: "$url" was registered as a '
      '${type.name} endpoint after startup. Declare it in the micro app '
      'instead.';
}
