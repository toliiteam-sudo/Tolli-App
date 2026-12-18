import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/config/api_config.dart';

class OtpResponse {
  final bool success;
  final String message;
  final String? firebaseToken;
  final String? uid;

  OtpResponse({
    required this.success,
    required this.message,
    this.firebaseToken,
    this.uid,
  });
}

abstract class BaseOtpProvider {
  Future<void> warmUp();
  Future<OtpResponse> requestOtp(String target);
  Future<OtpResponse> verifyOtp(String target, String otp);
  Future<OtpResponse> staticLogin(String target) => Future.value(
        OtpResponse(success: false, message: 'Direct login unsupported'),
      );
}

class EmailOtpProvider implements BaseOtpProvider {
  static String baseUrl = ApiConfig.normalizedBaseUrl;

  static void setBaseUrl(String url) {
    baseUrl = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  @override
  Future<void> warmUp() async {
    try {
      await http.get(Uri.parse('$baseUrl/')).timeout(const Duration(seconds: 5));
    } catch (_) {
      // Silent catch for background server wake-up ping
    }
  }

  @override
  Future<OtpResponse> requestOtp(String email) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/auth/request-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email.trim()}),
      ).timeout(const Duration(seconds: 40));

      final Map<String, dynamic> data = jsonDecode(response.body);
      return OtpResponse(
        success: data['success'] == true,
        message: data['message'] ?? (data['success'] == true ? 'OTP sent successfully' : 'Failed to send OTP'),
      );
    } on TimeoutException {
      return OtpResponse(
        success: false,
        message: 'Server took too long to respond. Please try again.',
      );
    } catch (e) {
      debugPrint('[OtpService] Error sending OTP request: $e');
      return OtpResponse(
        success: false,
        message: 'Could not connect to authentication server. Please check your internet connection.',
      );
    }
  }

  @override
  Future<OtpResponse> verifyOtp(String email, String otp) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/auth/verify-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim(),
          'otp': otp.trim(),
        }),
      ).timeout(const Duration(seconds: 30));

      final Map<String, dynamic> data = jsonDecode(response.body);
      return OtpResponse(
        success: data['success'] == true,
        message: data['message'] ?? (data['success'] == true ? 'OTP verified' : 'Verification failed'),
        firebaseToken: data['firebaseToken'] as String?,
        uid: data['uid'] as String?,
      );
    } on TimeoutException {
      return OtpResponse(
        success: false,
        message: 'Server took too long to respond. Please try again.',
      );
    } catch (e) {
      debugPrint('[OtpService] Error verifying OTP: $e');
      return OtpResponse(
        success: false,
        message: 'Verification connection failed. Please try again.',
      );
    }
  }

  @override
  Future<OtpResponse> staticLogin(String email) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/auth/static-login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email.trim()}),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 404) {
        return OtpResponse(
          success: false,
          message: 'Direct login endpoint is not deployed on server yet. Please deploy the updated backend.',
        );
      }

      Map<String, dynamic>? data;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {}

      if (data == null) {
        return OtpResponse(
          success: false,
          message: 'Unexpected server response (${response.statusCode}). Please try again.',
        );
      }

      return OtpResponse(
        success: data['success'] == true,
        message: data['message'] ?? (data['success'] == true ? 'Signed in directly' : 'Direct login failed'),
        firebaseToken: data['firebaseToken'] as String?,
        uid: data['uid'] as String?,
      );
    } on TimeoutException {
      return OtpResponse(
        success: false,
        message: 'Server took too long to respond. Please try again.',
      );
    } catch (e) {
      debugPrint('[OtpService] Error in staticLogin: $e');
      return OtpResponse(
        success: false,
        message: 'Direct login connection failed. Please try again.',
      );
    }
  }
}

/// Central OTP Service with swappable providers (Email now, WhatsApp/AiSensy in future)
class OtpService {
  static final OtpService _instance = OtpService._internal();
  factory OtpService() => _instance;
  OtpService._internal();

  BaseOtpProvider _provider = EmailOtpProvider();

  void setProvider(BaseOtpProvider provider) {
    _provider = provider;
  }

  void warmUp() {
    _provider.warmUp();
  }

  Future<OtpResponse> requestOtp(String destination) {
    return _provider.requestOtp(destination);
  }

  Future<OtpResponse> verifyOtp(String destination, String otp) {
    return _provider.verifyOtp(destination, otp);
  }

  Future<OtpResponse> staticLogin(String destination) {
    return _provider.staticLogin(destination);
  }
}
