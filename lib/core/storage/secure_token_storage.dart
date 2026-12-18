import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction for persisting JWT session tokens securely across app launches.
abstract class TokenStorage {
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required String userId,
  });

  Future<String?> getAccessToken();
  Future<String?> getRefreshToken();
  Future<String?> getUserId();
  Future<bool> hasSession();
  Future<void> clearSession();
}

/// Hardware-backed secure storage implementation with safe in-memory fallback for headless tests.
class SecureTokenStorage implements TokenStorage {
  static const String _keyAccessToken = 'tolii_access_token';
  static const String _keyRefreshToken = 'tolii_refresh_token';
  static const String _keyUserId = 'tolii_user_id';

  final FlutterSecureStorage _storage;
  final Map<String, String> _memoryFallback = {};

  SecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  Future<void> _write(String key, String value) async {
    _memoryFallback[key] = value;
    try {
      await _storage.write(key: key, value: value);
    } on MissingPluginException {
      // Headless unit test environment without platform secure storage channel.
    } catch (e) {
      debugPrint('[SecureTokenStorage] write warning ($key): $e');
    }
  }

  Future<String?> _read(String key) async {
    try {
      final val = await _storage.read(key: key);
      if (val != null && val.isNotEmpty) {
        _memoryFallback[key] = val;
        return val;
      }
    } on MissingPluginException {
      return _memoryFallback[key];
    } catch (e) {
      debugPrint('[SecureTokenStorage] read warning ($key): $e');
    }
    return _memoryFallback[key];
  }

  @override
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required String userId,
  }) async {
    await Future.wait([
      _write(_keyAccessToken, accessToken),
      _write(_keyRefreshToken, refreshToken),
      _write(_keyUserId, userId),
    ]);
  }

  @override
  Future<String?> getAccessToken() => _read(_keyAccessToken);

  @override
  Future<String?> getRefreshToken() => _read(_keyRefreshToken);

  @override
  Future<String?> getUserId() => _read(_keyUserId);

  @override
  Future<bool> hasSession() async {
    final access = await getAccessToken();
    final refresh = await getRefreshToken();
    return (access != null && access.isNotEmpty) ||
        (refresh != null && refresh.isNotEmpty);
  }

  @override
  Future<void> clearSession() async {
    _memoryFallback.clear();
    try {
      await Future.wait([
        _storage.delete(key: _keyAccessToken),
        _storage.delete(key: _keyRefreshToken),
        _storage.delete(key: _keyUserId),
      ]);
    } on MissingPluginException {
      // Ignore in headless tests.
    } catch (e) {
      debugPrint('[SecureTokenStorage] clear warning: $e');
    }
  }
}

/// Pure in-memory token storage for isolated unit and widget tests.
class MemoryTokenStorage implements TokenStorage {
  String? _accessToken;
  String? _refreshToken;
  String? _userId;

  MemoryTokenStorage({
    String? accessToken,
    String? refreshToken,
    String? userId,
  })  : _accessToken = accessToken,
        _refreshToken = refreshToken,
        _userId = userId;

  @override
  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required String userId,
  }) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    _userId = userId;
  }

  @override
  Future<String?> getAccessToken() async => _accessToken;

  @override
  Future<String?> getRefreshToken() async => _refreshToken;

  @override
  Future<String?> getUserId() async => _userId;

  @override
  Future<bool> hasSession() async =>
      (_accessToken?.isNotEmpty == true) || (_refreshToken?.isNotEmpty == true);

  @override
  Future<void> clearSession() async {
    _accessToken = null;
    _refreshToken = null;
    _userId = null;
  }
}
