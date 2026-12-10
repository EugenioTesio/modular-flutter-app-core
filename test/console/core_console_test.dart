// Feature: Core's console (FR-020, FR-025, FR-028, FR-029; research
// R7; contracts/console-lines.md "Grammar"; data-model.md ConsoleLine.tag,
// ConsoleLine.callId, ConsoleLine.owner, ConsoleLine.direction,
// ConsoleLine.details, ConsoleLine.marks).
import 'package:core/core.dart';
import 'package:core/src/console/core_console.dart';
import 'package:core/src/console/core_console_line.dart';
import 'package:flutter_test/flutter_test.dart';

/// Console wired to a list, for one test.
final class CapturedConsole {
  /// Creates a console that collects its records.
  CapturedConsole({
    AppInfoEnvironment environment = AppInfoEnvironment.development,
    bool isReleaseBuild = false,
  }) {
    console = CoreConsole(
      environment: environment,
      isReleaseBuild: isReleaseBuild,
      sink: records.add,
    );
  }

  /// Every record given to the sink, in order.
  final List<String> records = [];

  /// Console under test.
  late final CoreConsole console;
}

void main() {
  group('Given a console in a development build', () {
    late CapturedConsole captured;

    setUp(() => captured = CapturedConsole());

    test('When a record with every part is logged, '
        'Then it follows the grammar', () {
      // When
      captured.console.emit(
        const CoreConsoleLine(
          tag: CoreConsoleTag.interModule,
          callId: 14,
          owner: 'transfers',
          direction: CoreConsoleDirection.sent,
          details: 'data /accounts/v1/balances params: {accountId: 42}',
          marks: [CoreConsoleMark.stub, CoreConsoleMark.standIn],
        ),
      );

      // Then
      expect(captured.records, [
        '[inter-module #14] transfers sent data /accounts/v1/balances '
            'params: {accountId: 42} (stub, stand-in)',
      ]);
    });

    test('When a record has no call id, direction, or marks, '
        'Then those parts are left out', () {
      // When
      captured.console.emit(
        const CoreConsoleLine(
          tag: CoreConsoleTag.startup,
          owner: CoreConsoleLine.hostOwner,
          details: 'environment: staging',
        ),
      );

      // Then
      expect(captured.records, ['[startup] host environment: staging']);
    });

    test('When a record has continuation lines, '
        'Then it is one sink call with lines indented by 4 spaces', () {
      // When
      captured.console.emit(
        const CoreConsoleLine(
          tag: CoreConsoleTag.crash,
          owner: 'accounts',
          direction: CoreConsoleDirection.sent,
          details: 'StateError: Bad state',
          marks: [CoreConsoleMark.uncaught],
          continuation: ['#0 main (a.dart:1:1)', '#1 run (b.dart:2:2)'],
        ),
      );

      // Then
      expect(captured.records, hasLength(1));
      expect(
        captured.records.single,
        '[crash] accounts sent StateError: Bad state (uncaught)\n'
        '    #0 main (a.dart:1:1)\n'
        '    #1 run (b.dart:2:2)',
      );
    });

    test('When the details hold a JWT, Then the record masks it', () {
      // Given
      const jwt =
          'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ1MSJ9.c2lnbmF0dXJlLXNlY3JldA';

      // When
      captured.console.emit(
        const CoreConsoleLine(
          tag: CoreConsoleTag.log,
          owner: 'auth',
          direction: CoreConsoleDirection.sent,
          details: 'info got $jwt',
        ),
      );

      // Then
      expect(captured.records.single, '[log] auth sent info got ***');
    });

    test('When call ids are handed out, Then each is unique', () {
      // When
      final ids = List.generate(50, (_) => captured.console.nextCallId());

      // Then
      expect(ids.toSet(), hasLength(50));
    });
  });

  group('Given the body limit of 1000 characters', () {
    test('When a long text is shortened, '
        'Then it is cut and ends with the count of chars left out', () {
      // When
      final text = CoreConsole.shorten('a' * 1010);

      // Then
      expect(text, '${'a' * 1000} … (+10 chars)');
    });

    test('When a short body is described, Then it is logged whole', () {
      // When
      final text = CoreConsole.describeBody({
        'page': 2,
        'tags': ['a', 'b'],
        'nested': {'ok': true, 'none': null},
      });

      // Then
      expect(text, '{page: 2, tags: [a, b], nested: {ok: true, none: null}}');
    });
  });

  group('Given values with credentials', () {
    test('When a body is described, Then its sensitive fields are ***', () {
      // When
      final text = CoreConsole.describeBody({
        'password': 'p',
        'cvv': '123',
        'amount': 5,
      });

      // Then
      expect(text, '{password: ***, cvv: 123, amount: 5}');
    });

    test('When headers are described, '
        'Then credentials and API headers are ***', () {
      // When
      final text = CoreConsole.describeHeaders(
        {'Authorization': 'Bearer x', 'X-Device': 'd', 'Accept': 'json'},
        apiHeaderNames: {'X-Device'},
      );

      // Then
      expect(text, '{Authorization: ***, X-Device: ***, Accept: json}');
    });
  });

  group('Given a release build', () {
    const line = CoreConsoleLine(
      tag: CoreConsoleTag.analytics,
      owner: 'accounts',
      direction: CoreConsoleDirection.sent,
      details: 'event opened {}',
    );

    test('When the environment is production, Then nothing is logged', () {
      // Given
      final captured = CapturedConsole(
        environment: AppInfoEnvironment.production,
        isReleaseBuild: true,
      );

      // When
      captured.console.emit(line);

      // Then
      expect(captured.records, isEmpty);
      expect(captured.console.isOn, isFalse);
    });

    test('When the environment is staging, Then the record is logged', () {
      // Given
      final captured = CapturedConsole(
        environment: AppInfoEnvironment.staging,
        isReleaseBuild: true,
      );

      // When
      captured.console.emit(line);

      // Then
      expect(captured.records, hasLength(1));
    });
  });
}
