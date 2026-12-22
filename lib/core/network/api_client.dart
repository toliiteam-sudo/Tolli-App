import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../storage/secure_token_storage.dart';
import 'api_exception.dart';

/// Centralized REST client for `https://api.tolii.in` with JWT injection
/// and single-flight refresh token rotation on `401 TOKEN_EXPIRED`.
class ApiClient {
  static final ApiClient instance = ApiClient._internal();

  http.Client? _httpClient;
  TokenStorage _tokenStorage;
  String _baseUrl;
  VoidCallback? onSessionExpired;
  VoidCallback? onTokenRefreshed;
  Future<bool>? _refreshInFlight;

  ApiClient._internal()
      : _tokenStorage = SecureTokenStorage(),
        _baseUrl = ApiConfig.normalizedBaseUrl;

  /// Injectable constructor for isolated testing.
  ApiClient({
    http.Client? httpClient,
    TokenStorage? tokenStorage,
    String? baseUrl,
    this.onSessionExpired,
    this.onTokenRefreshed,
  })  : _httpClient = httpClient,
        _tokenStorage = tokenStorage ?? SecureTokenStorage(),
        _baseUrl = (baseUrl ?? ApiConfig.normalizedBaseUrl).replaceAll(RegExp(r'/+$'), '');

  http.Client get _client => _httpClient ??= http.Client();

  TokenStorage get tokenStorage => _tokenStorage;
  String get baseUrl => _baseUrl;

  void configure({
    http.Client? httpClient,
    TokenStorage? tokenStorage,
    String? baseUrl,
    VoidCallback? onSessionExpired,
    VoidCallback? onTokenRefreshed,
  }) {
    if (httpClient != null) _httpClient = httpClient;
    if (tokenStorage != null) _tokenStorage = tokenStorage;
    if (baseUrl != null) _baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), '');
    if (onSessionExpired != null) this.onSessionExpired = onSessionExpired;
    if (onTokenRefreshed != null) this.onTokenRefreshed = onTokenRefreshed;
  }

  Uri _buildUri(String path, [Map<String, dynamic>? query]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$_baseUrl$normalizedPath');
    if (query == null || query.isEmpty) return uri;
    final params = <String, String>{};
    query.forEach((k, v) {
      if (v != null && v.toString().isNotEmpty) {
        params[k] = v.toString();
      }
    });
    return uri.replace(queryParameters: params.isEmpty ? null : params);
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
    bool requiresAuth = true,
    Duration? timeout,
  }) =>
      _sendJson(
        'GET',
        path,
        query: query,
        requiresAuth: requiresAuth,
        timeout: timeout,
      );

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
    bool requiresAuth = true,
    Duration? timeout,
  }) =>
      _sendJson(
        'POST',
        path,
        body: body,
        query: query,
        requiresAuth: requiresAuth,
        timeout: timeout,
      );

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
    bool requiresAuth = true,
    Duration? timeout,
  }) =>
      _sendJson(
        'PATCH',
        path,
        body: body,
        query: query,
        requiresAuth: requiresAuth,
        timeout: timeout,
      );

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
    bool requiresAuth = true,
    Duration? timeout,
  }) =>
      _sendJson(
        'PUT',
        path,
        body: body,
        query: query,
        requiresAuth: requiresAuth,
        timeout: timeout,
      );

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
    bool requiresAuth = true,
    Duration? timeout,
  }) =>
      _sendJson(
        'DELETE',
        path,
        body: body,
        query: query,
        requiresAuth: requiresAuth,
        timeout: timeout,
      );

  Future<Map<String, dynamic>> postMultipart(
    String path, {
    required String fileField,
    required List<int> fileBytes,
    required String filename,
    Map<String, String>? fields,
    bool requiresAuth = true,
    Duration? timeout,
  }) async {
    Future<http.StreamedResponse> dispatch() async {
      final request = http.MultipartRequest('POST', _buildUri(path));
      if (requiresAuth) {
        final token = await _tokenStorage.getAccessToken();
        if (token != null && token.isNotEmpty) {
          request.headers['Authorization'] = 'Bearer $token';
        }
      }
      if (fields != null) request.fields.addAll(fields);
      request.files.add(
        http.MultipartFile.fromBytes(fileField, fileBytes, filename: filename),
      );
      return _client
          .send(request)
          .timeout(timeout ?? ApiConfig.uploadTimeout);
    }

    try {
      var streamed = await dispatch();
      var response = await http.Response.fromStream(streamed);
      if (requiresAuth && response.statusCode == 401 && await refreshSession()) {
        streamed = await dispatch();
        response = await http.Response.fromStream(streamed);
      }
      return _decodeAndValidate(response);
    } on TimeoutException {
      throw const ApiException(
        statusCode: 408,
        code: 'TIMEOUT',
        message: 'Upload timed out. Please try again.',
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(
        statusCode: 0,
        code: 'NETWORK_ERROR',
        message: 'Unable to reach server. Please check your internet connection.',
        details: {'raw': e.toString()},
      );
    }
  }

  Future<Map<String, dynamic>> _sendJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
    required bool requiresAuth,
    Duration? timeout,
  }) async {
    final uri = _buildUri(path, query);
    final effectiveTimeout = timeout ?? ApiConfig.defaultTimeout;

    Future<http.Response> dispatch() async {
      final headers = <String, String>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      if (requiresAuth) {
        final token = await _tokenStorage.getAccessToken();
        if (token != null && token.isNotEmpty) {
          headers['Authorization'] = 'Bearer $token';
        }
      }
      final encoded = body != null ? jsonEncode(body) : null;
      switch (method) {
        case 'GET':
          return _client.get(uri, headers: headers).timeout(effectiveTimeout);
        case 'POST':
          return _client.post(uri, headers: headers, body: encoded).timeout(effectiveTimeout);
        case 'PATCH':
          return _client.patch(uri, headers: headers, body: encoded).timeout(effectiveTimeout);
        case 'PUT':
          return _client.put(uri, headers: headers, body: encoded).timeout(effectiveTimeout);
        case 'DELETE':
          return _client.delete(uri, headers: headers, body: encoded).timeout(effectiveTimeout);
        default:
          throw UnsupportedError('Unsupported HTTP method: $method');
      }
    }

    try {
      var response = await dispatch();
      if (requiresAuth && response.statusCode == 401 && await refreshSession()) {
        response = await dispatch();
      }
      return _decodeAndValidate(response);
    } on TimeoutException {
      throw const ApiException(
        statusCode: 408,
        code: 'TIMEOUT',
        message: 'Server took too long to respond. Please try again.',
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(
        statusCode: 0,
        code: 'NETWORK_ERROR',
        message: 'Could not connect to server. Please check your internet connection.',
        details: {'raw': e.toString()},
      );
    }
  }

  /// Single-flight refresh lock so concurrent 401 responses rotate the token once.
  Future<bool> refreshSession() {
    if (_refreshInFlight != null) return _refreshInFlight!;
    final future = _performRefresh();
    _refreshInFlight = future;
    return future.whenComplete(() => _refreshInFlight = null);
  }

  Future<bool> _performRefresh() async {
    final refreshToken = await _tokenStorage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      return false;
    }

    try {
      final response = await _client
          .post(
            _buildUri('/api/auth/refresh'),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'refreshToken': refreshToken}),
          )
          .timeout(ApiConfig.defaultTimeout);

      final parsed = _tryDecodeMap(response.body);
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          parsed != null &&
          parsed['success'] == true &&
          parsed['accessToken'] is String) {
        final newAccess = parsed['accessToken'] as String;
        final newRefresh = (parsed['refreshToken'] as String?) ?? refreshToken;
        final existingUid = await _tokenStorage.getUserId() ?? '';
        final userMap = parsed['user'] is Map<String, dynamic>
            ? parsed['user'] as Map<String, dynamic>
            : null;
        final uid = (userMap?['id'] ?? userMap?['uid'] ?? existingUid).toString();
        await _tokenStorage.saveSession(
          accessToken: newAccess,
          refreshToken: newRefresh,
          userId: uid,
        );
        onTokenRefreshed?.call();
        return true;
      }
    } catch (e) {
      debugPrint('[ApiClient] refreshSession error: $e');
    }

    await _tokenStorage.clearSession();
    onSessionExpired?.call();
    return false;
  }

  Map<String, dynamic>? _tryDecodeMap(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  Map<String, dynamic> _decodeAndValidate(http.Response response) {
    final data = _tryDecodeMap(response.body);
    final isOk = response.statusCode >= 200 && response.statusCode < 300;
    if (isOk && (data == null || data['success'] != false)) {
      return data ?? <String, dynamic>{'success': true};
    }

    final code = (data?['code'] as String?) ??
        (response.statusCode == 401
            ? 'UNAUTHORIZED'
            : response.statusCode == 404
                ? 'NOT_FOUND'
                : 'HTTP_${response.statusCode}');
    final message = (data?['message'] as String?) ??
        'Request failed with status ${response.statusCode}.';
    final details = data?['details'] is Map<String, dynamic>
        ? data!['details'] as Map<String, dynamic>
        : null;

    throw ApiException(
      statusCode: response.statusCode,
      code: code,
      message: message,
      details: details,
    );
  }
}
