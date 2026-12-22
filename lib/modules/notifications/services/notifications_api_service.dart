import '../../../core/network/api_client.dart';
import '../../../models/notification_model.dart';

class NotificationsFeedResponse {
  final int unreadCount;
  final List<NotificationModel> notifications;

  const NotificationsFeedResponse({
    required this.unreadCount,
    required this.notifications,
  });
}

/// REST client for `/api/notifications/*` (Module 5).
class NotificationsApiService {
  final ApiClient _client;

  NotificationsApiService({ApiClient? client})
      : _client = client ?? ApiClient.instance;

  Future<NotificationsFeedResponse> fetchNotifications({
    int limit = 50,
    int offset = 0,
  }) async {
    final data = await _client.get(
      '/api/notifications',
      query: {'limit': limit, 'offset': offset},
      requiresAuth: true,
    );
    final rawList = data['notifications'];
    final items = rawList is List
        ? rawList
            .whereType<Map>()
            .map((m) => NotificationModel.fromMap(Map<String, dynamic>.from(m)))
            .toList()
        : const <NotificationModel>[];

    return NotificationsFeedResponse(
      unreadCount: (data['unreadCount'] as num?)?.toInt() ??
          items.where((n) => !n.isRead).length,
      notifications: items,
    );
  }

  Future<bool> registerFcmToken({
    required String fcmToken,
    String platform = 'android',
  }) async {
    final clean = fcmToken.trim();
    if (clean.length < 10) return false;
    final normalizedPlatform =
        platform == 'ios' || platform == 'web' ? platform : 'android';
    final data = await _client.post(
      '/api/notifications/register-token',
      requiresAuth: true,
      body: {
        'fcmToken': clean,
        'platform': normalizedPlatform,
      },
    );
    return data['success'] == true;
  }

  Future<bool> markAsRead(String notificationId) async {
    final data = await _client.post(
      '/api/notifications/${Uri.encodeComponent(notificationId)}/read',
      requiresAuth: true,
      body: const {},
    );
    return data['success'] == true;
  }

  Future<bool> markAllAsRead() async {
    final data = await _client.post(
      '/api/notifications/read-all',
      requiresAuth: true,
      body: const {},
    );
    return data['success'] == true;
  }

  Future<bool> deleteNotification(String notificationId) async {
    final data = await _client.delete(
      '/api/notifications/${Uri.encodeComponent(notificationId)}',
      requiresAuth: true,
    );
    return data['success'] == true;
  }

  Future<bool> clearAll() async {
    final data = await _client.delete(
      '/api/notifications/clear-all',
      requiresAuth: true,
    );
    return data['success'] == true;
  }
}
