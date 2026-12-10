/// @docImport 'package:foundations/foundations.dart';
library;

import 'package:flutter/foundation.dart';
import 'package:foundations/foundations.dart';

/// Value that adds one header to every backend call.
///
/// Use this for a tool that needs its header on every call, such as a fraud
/// prevention SDK's per-call device token.
///
/// This is **not** for credentials: Core refuses an API header named
/// `Authorization`. Credentials belong to the micro app that owns
/// authentication.
///
/// Built-in: Core asks for the value before each call, with the call's
/// method and resolved address. It masks the value in console records, and
/// never puts it in logs, analytics, crash reports, or traces.
///
/// Rules:
/// * [name] must be a valid header name, unique among the host's headers
///   without case, and not `Authorization`, or startup stops.
/// * A `null` answer leaves the header out of that call.
/// * An answer that fails or takes longer than [timeLimit] skips the header
///   for that call, and Core logs a warning that names it, never its value.
/// * An API header replaces a header of the same name that the request
///   carries.
///
/// Usage from a host:
/// ```dart
/// apiHeaders: [
///   CoreApiHeader(
///     name: 'X-Device-Token',
///     value: (method, address) => fraudSdk.tokenFor(address.path),
///   ),
/// ],
/// ```
@immutable
final class CoreApiHeader {
  /// Creates an API header.
  ///
  /// Parameters:
  /// * [name] - The header's name; not `Authorization`, and unique among the
  ///   host's headers without case.
  /// * [value] - Function that gives the value for one call, or `null` to
  ///   leave the header out of it.
  /// * [timeLimit] - Optional time that [value] may take; defaults to 2
  ///   seconds.
  const CoreApiHeader({
    required this.name,
    required this.value,
    this.timeLimit = const Duration(seconds: 2),
  });

  /// Header's name, such as `X-Device-Token`.
  final String name;

  /// Function that gives the header's value for one call, from the call's
  /// [ApiMethod] and resolved address, or `null` to leave the header out.
  final Future<String?> Function(ApiMethod method, Uri address) value;

  /// Time that [value] may take before Core skips the header for that call.
  final Duration timeLimit;

  @override
  bool operator ==(Object other) =>
      other is CoreApiHeader &&
      other.name == name &&
      other.value == value &&
      other.timeLimit == timeLimit;

  @override
  int get hashCode => Object.hash(name, value, timeLimit);

  /// Returns a description with the name and the time limit, never a value.
  @override
  String toString() => 'CoreApiHeader($name, timeLimit: $timeLimit)';
}
