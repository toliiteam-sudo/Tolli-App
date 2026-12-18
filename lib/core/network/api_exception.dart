/// Exception representing an HTTP or API-envelope error returned by the TOLII backend.
class ApiException implements Exception {
  final int statusCode;
  final String code;
  final String message;
  final Map<String, dynamic>? details;

  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.details,
  });

  bool get isTokenExpired =>
      statusCode == 401 &&
      (code == 'TOKEN_EXPIRED' || code == 'INVALID_TOKEN' || code == 'UNAUTHORIZED');

  bool get isNetworkOrTimeout => statusCode == 0 || statusCode == 408;

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}
