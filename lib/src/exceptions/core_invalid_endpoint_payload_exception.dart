/// @docImport '../../core.dart';
library;

/// Exception reported, in debug builds, when a provider returns data outside
/// the payload rule.
///
/// Use this to find a provider whose answer another micro app can't read
/// without importing the provider's types, such as one that returns a model
/// object or a `DateTime` instead of maps, lists, and JSON primitives.
///
/// This is **not** thrown, and the caller still gets the data unchanged:
/// Core only reports it, so the mistake shows during development.
///
/// Built-in: in debug builds, Core checks every successful data answer with
/// [InterModuleValidator.isValidPayload] and reports an exception through the
/// providing micro app's [CrashReporter]. The report names the [url] only,
/// never the data.
///
/// Usage from a provider:
/// ```dart
/// // Returns maps and primitives, so no report is made.
/// return InterModuleCommunicationResponse.success({
///   'balance': balance.amount,
///   'currency': balance.currency.code,
/// });
/// ```
final class CoreInvalidEndpointPayloadException implements Exception {
  /// Creates an invalid-payload exception.
  ///
  /// Parameters:
  /// * [url] - The address of the endpoint whose answer broke the rule.
  const CoreInvalidEndpointPayloadException({required this.url});

  /// Address of the endpoint whose answer broke the payload rule.
  final String url;

  @override
  String toString() =>
      'CoreInvalidEndpointPayloadException: "$url" answered with data outside '
      'the payload rule. Use maps with string keys, lists, and JSON '
      'primitives only.';
}
