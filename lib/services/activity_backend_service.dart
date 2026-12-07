import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/activity_model.dart';

class ActivityActionResult {
  final bool success;
  final String code;
  final String message;
  final String? status; // 'joined', 'pending', 'waitlisted', 'accepted', 'rejected'
  final String? conflictingActivityId;
  final String? conflictingActivityTitle;
  final bool allowWaitlist;
  final bool chatSystemEventLogged;
  final bool notificationDispatched;

  const ActivityActionResult({
    required this.success,
    required this.code,
    required this.message,
    this.status,
    this.conflictingActivityId,
    this.conflictingActivityTitle,
    this.allowWaitlist = false,
    this.chatSystemEventLogged = false,
    this.notificationDispatched = false,
  });
}

class PublicActivityFetchResult {
  final bool found;
  final bool restricted;
  final String availabilityState;
  final String? message;
  final ActivityModel? activity;

  const PublicActivityFetchResult({
    required this.found,
    this.restricted = false,
    required this.availabilityState,
    this.message,
    this.activity,
  });
}

class ActivityBackendService {
  static final ActivityBackendService _instance = ActivityBackendService._internal();
  factory ActivityBackendService() => _instance;
  ActivityBackendService._internal();

  static String baseUrl = 'https://tolli-app.onrender.com';

  static void setBaseUrl(String url) {
    baseUrl = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  Future<Map<String, String>> _buildHeaders() async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    } catch (_) {}
    return headers;
  }

  Map<String, dynamic>? _tryParseJson(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  /// Fetch publicly shareable activity metadata (handles invalid/deleted/cancelled/expired/private states safely)
  Future<PublicActivityFetchResult> fetchPublicActivity(String activityId) async {
    try {
      final headers = await _buildHeaders();
      final response = await http
          .get(
            Uri.parse('$baseUrl/api/activities/${Uri.encodeComponent(activityId)}/public'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 12));

      final data = _tryParseJson(response.body);
      if (data == null) {
        return const PublicActivityFetchResult(
          found: false,
          availabilityState: 'ERROR',
          message: 'Unable to load shared activity details.',
        );
      }

      final state = (data['availabilityState'] as String?) ?? 'NOT_FOUND';
      final actMap = data['activity'] as Map<String, dynamic>?;
      ActivityModel? parsedActivity;

      if (actMap != null) {
        final startMs = (actMap['startTimestampMs'] as num?)?.toInt();
        final catName = (actMap['sportCategory'] as String?) ?? 'boxCricket';
        final category = SportCategory.values.firstWhere(
          (e) => e.name == catName,
          orElse: () => SportCategory.boxCricket,
        );

        parsedActivity = ActivityModel(
          id: (actMap['id'] as String?) ?? activityId,
          title: (actMap['title'] as String?) ?? 'Sports Activity',
          subtitle: (actMap['subtitle'] as String?) ?? '',
          iconAsset: ActivityModel.getIconForCategory(category),
          sportCategory: category,
          skillLevel: SkillLevel.allLevels,
          joinedPlayers: (actMap['joinedPlayers'] as num?)?.toInt() ?? 1,
          totalPlayers: (actMap['totalPlayers'] as num?)?.toInt() ?? 8,
          pricePerPerson: (actMap['pricePerPerson'] as num?)?.toInt() ?? 0,
          note: (actMap['description'] as String?) ?? '',
          date: startMs != null ? DateTime.fromMillisecondsSinceEpoch(startMs) : null,
          hostName: (actMap['hostDisplayName'] as String?) ?? 'TOLII Host',
          hostUsername: (actMap['hostUsername'] as String?) ?? '',
          venueName: (actMap['venueName'] as String?) ?? 'Local Venue',
          venueLocation: (actMap['venueLocation'] as String?) ?? 'Bhavnagar',
          isInviteOnly: actMap['isInviteOnly'] as bool? ?? true,
          city: (actMap['venueCity'] as String?) ?? 'Bhavnagar',
          durationMinutes: (actMap['durationMinutes'] as num?)?.toInt() ?? 60,
          status: (actMap['status'] as String?) ?? 'scheduled',
        );
      }

      return PublicActivityFetchResult(
        found: data['found'] == true,
        restricted: data['restricted'] == true,
        availabilityState: state,
        message: data['message'] as String?,
        activity: parsedActivity,
      );
    } catch (e) {
      debugPrint('[ActivityBackendService] fetchPublicActivity error: $e');
      return const PublicActivityFetchResult(
        found: false,
        availabilityState: 'NETWORK_ERROR',
        message: 'Could not reach server. Please check your internet connection.',
      );
    }
  }

  /// Atomically join an open activity with backend schedule overlap & capacity enforcement
  Future<ActivityActionResult> joinActivity({
    required String activityId,
    required String userName,
    required String userUsername,
    String? userPhotoUrl,
    bool joinWaitlist = false,
    bool paymentVerified = false,
    bool viaShareLink = false,
    int? travelBufferMinutes,
  }) async {
    return _postJoinOrRequest(
      path: '/api/activities/${Uri.encodeComponent(activityId)}/join',
      body: {
        'userName': userName,
        'userUsername': userUsername,
        'userPhotoUrl': userPhotoUrl,
        'joinWaitlist': joinWaitlist,
        'paymentVerified': paymentVerified,
        'viaShareLink': viaShareLink,
        'travelBufferMinutes': ?travelBufferMinutes,
      },
    );
  }

  /// Request to join an invite-only activity with backend schedule overlap & capacity enforcement
  Future<ActivityActionResult> requestToJoinActivity({
    required String activityId,
    required String userName,
    required String userUsername,
    String? userPhotoUrl,
    int? travelBufferMinutes,
  }) async {
    return _postJoinOrRequest(
      path: '/api/activities/${Uri.encodeComponent(activityId)}/request-join',
      body: {
        'userName': userName,
        'userUsername': userUsername,
        'userPhotoUrl': userPhotoUrl,
        'travelBufferMinutes': ?travelBufferMinutes,
      },
    );
  }

  /// Host / Co-host approves or declines a pending join request (re-validates overlap atomically)
  Future<ActivityActionResult> respondToJoinRequest({
    required String activityId,
    required String targetUid,
    required bool accept,
    required String userName,
    String? userPhotoUrl,
  }) async {
    return _postJoinOrRequest(
      path: '/api/activities/${Uri.encodeComponent(activityId)}/respond-request',
      body: {
        'targetUid': targetUid,
        'accept': accept,
        'userName': userName,
        'userPhotoUrl': userPhotoUrl,
      },
    );
  }

  /// Leave an activity or remove a participant atomically, freeing their schedule lock
  Future<ActivityActionResult> leaveActivity({
    required String activityId,
    String? targetUid,
  }) async {
    return _postJoinOrRequest(
      path: '/api/activities/${Uri.encodeComponent(activityId)}/leave',
      body: {
        if (targetUid != null && targetUid.isNotEmpty) 'targetUid': targetUid,
      },
    );
  }

  /// Record share attribution events (silently non-fatal on failure)
  Future<void> trackShareEvent({
    required String activityId,
    required String eventType,
    String? visitorId,
  }) async {
    try {
      final headers = await _buildHeaders();
      await http
          .post(
            Uri.parse('$baseUrl/api/activities/${Uri.encodeComponent(activityId)}/share-events'),
            headers: headers,
            body: jsonEncode({
              'eventType': eventType,
              'visitorId': ?visitorId,
            }),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {}
  }

  /// Notify joined participants when key activity fields change (non-fatal fallback)
  Future<bool> notifyActivityUpdated({
    required String activityId,
    required List<String> changedFields,
    required String summary,
    required String title,
    required String updateVersion,
    List<String>? participantIds,
  }) async {
    try {
      final headers = await _buildHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/activities/${Uri.encodeComponent(activityId)}/notify-update'),
            headers: headers,
            body: jsonEncode({
              'changedFields': changedFields,
              'summary': summary,
              'title': title,
              'updateVersion': updateVersion,
              'participantIds': ?participantIds,
            }),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Dispatch coalesced chat notifications via backend (returns false when unavailable for client fallback)
  Future<bool> notifyChatMessage({
    required String roomId,
    required bool isActivityGroup,
    required String roomTitle,
    required String senderName,
    String? senderPhotoUrl,
    required String messagePreview,
    required String messageType,
    String? messageId,
    List<String>? recipientIds,
  }) async {
    try {
      final headers = await _buildHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/chat/notify'),
            headers: headers,
            body: jsonEncode({
              'roomId': roomId,
              'isActivityGroup': isActivityGroup,
              'roomTitle': roomTitle,
              'senderName': senderName,
              'senderPhotoUrl': senderPhotoUrl,
              'messagePreview': messagePreview,
              'messageType': messageType,
              'messageId': ?messageId,
              'recipientIds': ?recipientIds,
            }),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Sync notification read/delete state with backend (non-fatal)
  Future<bool> markNotificationReadRemote(String notificationId) async {
    try {
      final headers = await _buildHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/notifications/${Uri.encodeComponent(notificationId)}/read'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 6));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> markAllNotificationsReadRemote() async {
    try {
      final headers = await _buildHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/notifications/read-all'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 6));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> clearAllNotificationsRemote() async {
    try {
      final headers = await _buildHeaders();
      final response = await http
          .delete(
            Uri.parse('$baseUrl/api/notifications/clear-all'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 6));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<ActivityActionResult> _postJoinOrRequest({
    required String path,
    required Map<String, dynamic> body,
  }) async {
    try {
      final headers = await _buildHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl$path'),
            headers: headers,
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));

      final data = _tryParseJson(response.body);
      if (data == null) {
        return ActivityActionResult(
          success: false,
          code: response.statusCode == 404 ? 'ENDPOINT_UNAVAILABLE' : 'INVALID_RESPONSE',
          message: response.statusCode == 404
              ? 'Activity validation endpoint is not deployed on server yet.'
              : 'Unexpected server response (${response.statusCode}).',
        );
      }

      final conflict = data['conflictingActivity'] as Map<String, dynamic>?;
      return ActivityActionResult(
        success: data['success'] == true,
        code: (data['code'] as String?) ?? (data['success'] == true ? 'OK' : 'ERROR'),
        message: (data['message'] as String?) ?? 'Request processed.',
        status: data['status'] as String?,
        conflictingActivityId: conflict?['id'] as String?,
        conflictingActivityTitle: conflict?['title'] as String?,
        allowWaitlist: data['allowWaitlist'] == true,
        chatSystemEventLogged: data['chatSystemEventLogged'] == true,
        notificationDispatched: data['notificationDispatched'] == true,
      );
    } on TimeoutException {
      return const ActivityActionResult(
        success: false,
        code: 'TIMEOUT',
        message: 'Server took too long to respond. Please try again.',
      );
    } catch (e) {
      debugPrint('[ActivityBackendService] POST $path error: $e');
      return const ActivityActionResult(
        success: false,
        code: 'NETWORK_ERROR',
        message: 'Unable to reach server. Please check your internet connection.',
      );
    }
  }
}
