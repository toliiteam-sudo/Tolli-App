/// Centralized network and environment configuration for the TOLII backend API.
class ApiConfig {
  ApiConfig._();

  /// Production backend base URL (overridable via `--dart-define=API_BASE_URL=...`).
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.tolii.in',
  );

  static String get normalizedBaseUrl =>
      baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;

  static const Duration defaultTimeout = Duration(seconds: 20);
  static const Duration otpTimeout = Duration(seconds: 35);
  static const Duration uploadTimeout = Duration(seconds: 60);

  static Uri uri(String path, [Map<String, dynamic>? queryParameters]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final base = Uri.parse('$normalizedBaseUrl$normalizedPath');
    if (queryParameters == null || queryParameters.isEmpty) return base;
    final cleanQuery = <String, String>{};
    queryParameters.forEach((key, value) {
      if (value != null) {
        final str = value.toString();
        if (str.isNotEmpty) cleanQuery[key] = str;
      }
    });
    return base.replace(queryParameters: cleanQuery.isEmpty ? null : cleanQuery);
  }
}
