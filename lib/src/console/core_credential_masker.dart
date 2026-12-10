/// Masking rules that Core applies to everything that leaves it: console
/// records, log entries, crash reports, breadcrumbs, traces, and the startup
/// exception screen's error text.
///
/// Use this through Core's console and its error handling. Values are
/// replaced with `***`.
///
/// This is **not** encryption or redaction of stored data: it changes only
/// copies made for output.
///
/// Rules:
/// * Headers: the credential headers ([credentialHeaders]) and every host
///   header, by name without case.
/// * Body fields: by name without case, from [sensitiveBodyFields].
///   Masking reaches into nested maps, lists, and form-encoded bodies.
/// * JWT-shaped strings: three base64url segments separated by dots, the
///   first a JSON header that starts with `eyJ`, wherever they appear.
abstract final class CoreCredentialMasker {
  /// Text that replaces every masked value.
  static const masked = '***';

  /// Lower-case names of the headers that carry credentials.
  static const credentialHeaders = {
    'authorization',
    'proxy-authorization',
    'cookie',
    'set-cookie',
  };

  /// Lower-case body field names that are always masked.
  static const sensitiveBodyFields = {
    'password',
    'passcode',
    'pin',
    'otp',
    'secret',
    'client_secret',
    'token',
    'access_token',
    'refresh_token',
    'id_token',
    'code_verifier',
    'assertion',
  };

  static RegExp get _jwt =>
      RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*');

  static RegExp get _formEncoded =>
      RegExp(r'^[\w.\-\[\]%+]+=[^&]*(?:&[\w.\-\[\]%+]+=[^&]*)*$');

  /// Returns a copy of [headers] with every credential header and host
  /// header value replaced by `***`.
  ///
  /// Parameters:
  /// * [headers] - The headers of a request or a response.
  /// * [apiHeaderNames] - Optional names of the host's headers, compared
  ///   without case; defaults to none.
  ///
  /// Other values are masked only where they hold a JWT. Never throws.
  static Map<String, String> maskHeaders(
    Map<String, String> headers, {
    Set<String> apiHeaderNames = const {},
  }) {
    final sensitive = {
      ...credentialHeaders,
      for (final name in apiHeaderNames) name.toLowerCase(),
    };
    return {
      for (final MapEntry(:key, :value) in headers.entries)
        key: sensitive.contains(key.toLowerCase()) ? masked : maskJwts(value),
    };
  }

  /// Returns a copy of [body] with every sensitive field and every JWT
  /// replaced by `***`.
  ///
  /// Parameters:
  /// * [body] - A decoded body: a map, a list, a string (form-encoded or
  ///   not), or a primitive.
  ///
  /// Maps come back with string keys, in their case and their order. Values
  /// that aren't maps, lists, or strings are returned unchanged. Never
  /// throws.
  static Object? maskBody(Object? body) => _maskValue(body);

  /// Returns [text] with every JWT-shaped string replaced by `***`.
  ///
  /// Parameters:
  /// * [text] - Any text, such as a whole console record.
  static String maskJwts(String text) => text.replaceAll(_jwt, masked);

  static Object? _maskValue(Object? value) => switch (value) {
    Map<Object?, Object?>() => <String, Object?>{
      for (final MapEntry(:key, value: entry) in value.entries)
        '$key': sensitiveBodyFields.contains('$key'.toLowerCase())
            ? masked
            : _maskValue(entry),
    },
    List<Object?>() => [for (final item in value) _maskValue(item)],
    String() when _formEncoded.hasMatch(value) => _maskForm(value),
    String() => maskJwts(value),
    _ => value,
  };

  static String _maskForm(String body) => body
      .split('&')
      .map((pair) {
        final separator = pair.indexOf('=');
        final key = pair.substring(0, separator);
        final name = Uri.decodeQueryComponent(key).toLowerCase();
        return sensitiveBodyFields.contains(name)
            ? '$key=$masked'
            : maskJwts(pair);
      })
      .join('&');
}
