import '../exceptions/core_scrubbed_error_exception.dart';

/// Rules that remove the input an error quotes before the error leaves Core.
///
/// Use this through Core's console and error handling, before an error is
/// printed, shown on the startup exception screen, or handed to a host's crash
/// reporting or logging implementation.
///
/// This is **not** masking of known secrets: it removes whatever input the
/// error quoted, because that input may hold a password, a card number, or a
/// token.
///
/// Rules:
/// * A [FormatException] keeps its type and message, and loses its `source`
///   and `offset`.
/// * An [ArgumentError], a [RangeError] included, keeps its type, its name,
///   and its message, and loses its `invalidValue`.
/// * Any other error passes unchanged.
abstract final class CoreQuotedInputScrubber {
  /// Returns the text of [error] without the input it quotes.
  ///
  /// Parameters:
  /// * [error] - Any error or exception.
  ///
  /// The text starts with the error's type name for the errors that lose
  /// their input, and is `error.toString()` for any other error. Never
  /// throws.
  static String describe(Object error) => switch (error) {
    FormatException(:final message) =>
      message.isEmpty ? 'FormatException' : 'FormatException: $message',
    final ArgumentError argumentError => _describeArgumentError(argumentError),
    _ => error.toString(),
  };

  /// Returns [error] without the input it quotes, ready to hand to a host's
  /// implementation.
  ///
  /// Parameters:
  /// * [error] - Any error or exception.
  /// * [stackTrace] - The stack trace of [error].
  ///
  /// Returns a [CoreScrubbedErrorException] that holds the [describe] text and
  /// [stackTrace] for a [FormatException] or an [ArgumentError], and [error]
  /// itself for any other error. Never throws.
  static Object scrub(Object error, StackTrace stackTrace) => quotesInput(error)
      ? CoreScrubbedErrorException(
          description: describe(error),
          stackTrace: stackTrace,
        )
      : error;

  /// Returns whether [error] is of a type that quotes its input.
  ///
  /// Parameters:
  /// * [error] - Any error or exception.
  static bool quotesInput(Object error) =>
      error is FormatException || error is ArgumentError;

  static String _describeArgumentError(ArgumentError error) {
    final type = error is RangeError ? 'RangeError' : 'ArgumentError';
    final name = error.name == null ? '' : ' (${error.name})';
    final Object? message = error.message;
    return message == null ? '$type$name' : '$type$name: $message';
  }
}
