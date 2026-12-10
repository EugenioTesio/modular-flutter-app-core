// Feature: Credential masking, applied to everything that leaves Core
// (FR-025, FR-029, FR-058, FR-087; contracts/console-lines.md "Masking").
import 'package:core/src/console/core_credential_masker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const jwt =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9'
      '.eyJzdWIiOiJ1MSIsIm5hbWUiOiJBbmEifQ'
      '.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c';

  group('Given request headers with credentials and API headers', () {
    const headers = {
      'Authorization': 'Bearer abc',
      'proxy-authorization': 'Basic xyz',
      'COOKIE': 'session=1',
      'Set-Cookie': 'session=2',
      'X-Device-Token': 'device-secret',
      'Accept': 'application/json',
    };

    test('When they are masked, '
        'Then every credential and API header value is ***', () {
      // When
      final masked = CoreCredentialMasker.maskHeaders(
        headers,
        apiHeaderNames: {'x-device-token'},
      );

      // Then
      expect(masked, {
        'Authorization': '***',
        'proxy-authorization': '***',
        'COOKIE': '***',
        'Set-Cookie': '***',
        'X-Device-Token': '***',
        'Accept': 'application/json',
      });
    });
  });

  group('Given a body with sensitive fields', () {
    test('When it is masked, '
        'Then every sensitive field is masked, whatever its case', () {
      // Given
      final body = {
        for (final field in CoreCredentialMasker.sensitiveBodyFields)
          field.toUpperCase(): 'value-of-$field',
        'username': 'ana',
      };

      // When
      final masked =
          CoreCredentialMasker.maskBody(body)! as Map<String, Object?>;

      // Then
      expect(masked['username'], 'ana');
      expect(
        masked.entries.where((entry) => entry.key != 'username'),
        everyElement(
          isA<MapEntry<String, Object?>>().having(
            (entry) => entry.value,
            'value',
            '***',
          ),
        ),
      );
      expect(masked, hasLength(13));
    });

    test('When the fields sit in nested maps and lists, '
        'Then they are masked at every depth', () {
      // Given
      const body = {
        'user': {
          'credentials': {'Password': 'p1', 'hint': 'pet'},
        },
        'devices': [
          {'token': 't1', 'name': 'phone'},
          {'Token': 't2', 'name': 'tablet'},
        ],
      };

      // When
      final masked = CoreCredentialMasker.maskBody(body);

      // Then
      expect(masked, {
        'user': {
          'credentials': {'Password': '***', 'hint': 'pet'},
        },
        'devices': [
          {'token': '***', 'name': 'phone'},
          {'Token': '***', 'name': 'tablet'},
        ],
      });
    });

    test('When it holds fields outside the fixed list, '
        'Then those stay', () {
      // Given
      const body = {'cvv': '123', 'amount': 10};

      // When
      final masked = CoreCredentialMasker.maskBody(body);

      // Then
      expect(masked, body);
    });

    test('When the body is form-encoded, Then each sensitive value is '
        'masked and the keys stay', () {
      // Given
      const body =
          'grant_type=refresh_token&refresh_token=r-123&client_id=app'
          '&Client_Secret=s3cr3t';

      // When
      final masked = CoreCredentialMasker.maskBody(body);

      // Then
      expect(
        masked,
        'grant_type=refresh_token&refresh_token=***&client_id=app'
        '&Client_Secret=***',
      );
    });
  });

  group('Given text that holds a JWT', () {
    test('When it is masked, Then the JWT becomes *** wherever it appears', () {
      // Given
      const text = 'token $jwt expired; retry with $jwt';

      // When
      final masked = CoreCredentialMasker.maskJwts(text);

      // Then
      expect(masked, 'token *** expired; retry with ***');
    });

    test('When a body value under an ordinary key holds a JWT, '
        'Then the value is masked', () {
      // Given
      const body = {
        'note': 'Bearer $jwt',
        'items': [jwt],
      };

      // When
      final masked = CoreCredentialMasker.maskBody(body);

      // Then
      expect(masked, {
        'note': 'Bearer ***',
        'items': ['***'],
      });
    });

    test('When the text holds dotted names that are not JWTs, '
        'Then they stay', () {
      // Given
      const text = 'GET https://staging.api.example.com/v1.2.3/accounts';

      // When
      final masked = CoreCredentialMasker.maskJwts(text);

      // Then
      expect(masked, text);
    });
  });
}
