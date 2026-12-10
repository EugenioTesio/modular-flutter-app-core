/// @docImport '../console/core_quoted_input_scrubber.dart';
library;

/// Exception that stands in for an error whose message quoted the input that
/// caused it.
///
/// Use this where Core hands an error to a host's crash reporting or logging
/// implementation: it carries the scrubbed text and the original stack trace,
/// but not the original error, which holds the input.
///
/// This is **not** exported: hosts receive it only as an `Object` error, and
/// read it through its [toString].
///
/// Built-in: [CoreQuotedInputScrubber.scrub] returns it for a [FormatException]
/// and an [ArgumentError], whose `source` and `invalidValue` can hold a
/// password, a card number, or a token.
final class CoreScrubbedErrorException implements Exception {
  /// Creates a scrubbed error.
  ///
  /// Parameters:
  /// * [description] - The scrubbed text, starting with the original error's
  ///   type name.
  /// * [stackTrace] - The stack trace of the original error.
  const CoreScrubbedErrorException({
    required this.description,
    required this.stackTrace,
  });

  /// Scrubbed text of the original error, starting with its type name, such
  /// as `FormatException: Unexpected character`.
  final String description;

  /// Stack trace of the original error.
  final StackTrace stackTrace;

  /// Returns [description], the scrubbed text.
  @override
  String toString() => description;
}
