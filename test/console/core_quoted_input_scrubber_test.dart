// Feature: Quoted-input removal from errors before they leave Core
// (FR-068; research R8).
import 'package:core/src/console/core_quoted_input_scrubber.dart';
import 'package:core/src/exceptions/core_scrubbed_error_exception.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final stackTrace = StackTrace.fromString('#0 main (file.dart:1:1)');

  group('Given a FormatException that quotes its input', () {
    const error = FormatException(
      'Unexpected character',
      '{"password": "hunter2"',
      14,
    );

    test('When it is described, '
        'Then it keeps its type and message and loses its source and '
        'offset', () {
      // When
      final text = CoreQuotedInputScrubber.describe(error);

      // Then
      expect(text, 'FormatException: Unexpected character');
      expect(text, isNot(contains('hunter2')));
      expect(text, isNot(contains('14')));
    });

    test('When it is scrubbed, '
        'Then a CoreScrubbedErrorException holds the text and the stack', () {
      // When
      final scrubbed = CoreQuotedInputScrubber.scrub(error, stackTrace);

      // Then
      expect(scrubbed, isA<CoreScrubbedErrorException>());
      final exception = scrubbed as CoreScrubbedErrorException;
      expect(exception.toString(), 'FormatException: Unexpected character');
      expect(exception.stackTrace, same(stackTrace));
      expect(exception, isA<Exception>());
    });
  });

  group('Given an ArgumentError that quotes its invalid value', () {
    final error = ArgumentError.value(
      '4111 1111 1111 1111',
      'card',
      'Bad card',
    );

    test('When it is described, '
        'Then it keeps its type, name, and message, and loses the value', () {
      // When
      final text = CoreQuotedInputScrubber.describe(error);

      // Then
      expect(text, 'ArgumentError (card): Bad card');
      expect(text, isNot(contains('4111')));
    });

    test('When a RangeError is described, Then it loses the value too', () {
      // Given
      final rangeError = RangeError.value(987654, 'pin', 'Out of range');

      // When
      final text = CoreQuotedInputScrubber.describe(rangeError);

      // Then
      expect(text, startsWith('RangeError (pin): Out of range'));
      expect(text, isNot(contains('987654')));
    });

    test('When it is scrubbed, '
        'Then the exception text starts with the original type name', () {
      // When
      final scrubbed = CoreQuotedInputScrubber.scrub(error, stackTrace);

      // Then
      expect(scrubbed.toString(), startsWith('ArgumentError'));
      expect(scrubbed.toString(), isNot(contains('4111')));
    });
  });

  group('Given any other error', () {
    final error = StateError('Already disposed');

    test('When it is described, Then its text is unchanged', () {
      // When
      final text = CoreQuotedInputScrubber.describe(error);

      // Then
      expect(text, error.toString());
    });

    test('When it is scrubbed, Then the same error is returned', () {
      // When
      final scrubbed = CoreQuotedInputScrubber.scrub(error, stackTrace);

      // Then
      expect(scrubbed, same(error));
    });
  });
}
