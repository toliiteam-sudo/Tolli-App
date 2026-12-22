import 'dart:async';
import 'package:flutter/foundation.dart';
import '../core/realtime/socket_service.dart';
import '../models/notification_model.dart';
import '../modules/chat/services/chat_api_service.dart';
import '../modules/notifications/services/notifications_api_service.dart';

/// Module 5 REST + Socket.IO NotificationRepository replacing legacy Firestore streams.
class NotificationRepository {
  NotificationsApiService _api;
  ChatApiService _chatApi;
  SocketService _socket;

  List<NotificationModel> _cachedItems = [];
  StreamController<List<NotificationModel>>? _activeController;

  NotificationRepository({
    NotificationsApiService? apiService,
    ChatApiService? chatApiService,
    SocketService? socketService,
  })  : _api = apiService ?? NotificationsApiService(),
        _chatApi = chatApiService ?? ChatApiService(),
        _socket = socketService ?? SocketService.instance;

  @visibleForTesting
  void configureForTest({
    NotificationsApiService? apiService,
    ChatApiService? chatApiService,
    SocketService? socketService,
  }) {
    if (apiService != null) _api = apiService;
    if (chatApiService != null) _chatApi = chatApiService;
    if (socketService != null) _socket = socketService;
    _cachedItems = [];
  }

  List<NotificationModel> _sortedCopy(List<NotificationModel> source) {
    final list = List<NotificationModel>.from(source);
    list.sort((a, b) {
      final aTime = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bTime = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bTime.compareTo(aTime);
    });
    return list;
  }

  void _emitCache() {
    final ctrl = _activeController;
    if (ctrl != null && !ctrl.isClosed) {
      ctrl.add(_sortedCopy(_cachedItems));
    }
  }

  /// Real-time + REST stream of notifications for [recipientUid] sorted newest first.
  Stream<List<NotificationModel>> watchNotifications(String recipientUid) {
    if (recipientUid.isEmpty) return Stream.value(const []);

    late StreamController<List<NotificationModel>> controller;
    StreamSubscription<Map<String, dynamic>>? newSub;
    StreamSubscription<Map<String, dynamic>>? updSub;
    StreamSubscription<Map<String, dynamic>>? delSub;
    bool disposed = false;

    controller = StreamController<List<NotificationModel>>(
      onListen: () {
        _activeController = controller;
        unawaited(() async {
          await _socket.connect();
          try {
            final res = await _api.fetchNotifications();
            if (disposed || controller.isClosed) return;
            _cachedItems = _sortedCopy(res.notifications);
            controller.add(List<NotificationModel>.unmodifiable(_cachedItems));
          } catch (e) {
            if (!disposed && !controller.isClosed) {
              controller.addError(e);
            }
          }
        }());

        newSub = _socket.onNotificationNew.listen((raw) {
          final item = NotificationModel.fromMap(raw);
          if (item.recipientId.isNotEmpty && item.recipientId != recipientUid) {
            return;
          }
          final next = List<NotificationModel>.from(_cachedItems)
            ..removeWhere((n) =>
                (item.id.isNotEmpty && n.id == item.id) ||
                (item.eventKey != null &&
                    item.eventKey!.isNotEmpty &&
                    n.eventKey == item.eventKey))
            ..add(item);
          _cachedItems = _sortedCopy(next);
          _emitCache();
        });

        updSub = _socket.onNotificationUpdated.listen((raw) {
          final id = raw['id']?.toString() ?? '';
          if (id.isEmpty) return;
          final idx = _cachedItems.indexWhere((n) => n.id == id);
          if (idx == -1) {
            final incoming = NotificationModel.fromMap(raw);
            if (incoming.title.isNotEmpty || incoming.body.isNotEmpty) {
              _cachedItems = _sortedCopy([..._cachedItems, incoming]);
              _emitCache();
            }
            return;
          }
          final existing = _cachedItems[idx];
          if (raw.containsKey('title') || raw.containsKey('body')) {
            final incoming = NotificationModel.fromMap(raw);
            _cachedItems[idx] = existing.copyWith(
              title: incoming.title.isNotEmpty ? incoming.title : existing.title,
              body: incoming.body.isNotEmpty ? incoming.body : existing.body,
              isRead: raw.containsKey('isRead') ? incoming.isRead : existing.isRead,
              messageCount: raw.containsKey('messageCount')
                  ? incoming.messageCount
                  : existing.messageCount,
              createdAt: incoming.createdAt ?? existing.createdAt,
            );
          } else if (raw.containsKey('isRead')) {
            _cachedItems[idx] = existing.copyWith(isRead: raw['isRead'] == true);
          }
          _cachedItems = _sortedCopy(_cachedItems);
          _emitCache();
        });

        delSub = _socket.onNotificationDeleted.listen((raw) {
          final id = raw['id']?.toString() ?? '';
          if (id.isEmpty) return;
          _cachedItems =
              _cachedItems.where((n) => n.id != id).toList(growable: false);
          _emitCache();
        });
      },
      onCancel: () {
        disposed = true;
        newSub?.cancel();
        updSub?.cancel();
        delSub?.cancel();
        if (identical(_activeController, controller)) {
          _activeController = null;
        }
        if (!controller.isClosed) controller.close();
      },
    );

    return controller.stream;
  }

  /// Real-time stream of unread notification count for [recipientUid].
  Stream<int> watchUnreadCount(String recipientUid) {
    return watchNotifications(recipientUid)
        .map((items) => items.where((n) => !n.isRead).length);
  }

  Future<bool> markRoomNotificationsAsRead({
    required String recipientUid,
    required String roomId,
    bool? isActivityGroup,
  }) async {
    if (recipientUid.isEmpty || roomId.isEmpty) return false;
    try {
      await _chatApi.markRead(roomId: roomId);
      _cachedItems = _cachedItems.map((n) {
        if (n.isChatNotification &&
            n.effectiveChatRoomId == roomId &&
            (isActivityGroup == null || n.isActivityGroup == isActivityGroup)) {
          return n.copyWith(isRead: true);
        }
        return n;
      }).toList();
      _emitCache();
      return true;
    } catch (e) {
      debugPrint('[NotificationRepository] markRoomNotificationsAsRead error: $e');
      return false;
    }
  }

  Future<bool> deleteNotification(String notificationId) async {
    if (notificationId.isEmpty) return false;
    try {
      final ok = await _api.deleteNotification(notificationId);
      if (ok) {
        _cachedItems =
            _cachedItems.where((n) => n.id != notificationId).toList();
        _emitCache();
      }
      return ok;
    } catch (e) {
      debugPrint('[NotificationRepository] deleteNotification error: $e');
      return false;
    }
  }

  Future<bool> deleteJoinRequestNotifications({
    required String recipientUid,
    String? notificationId,
    String? activityId,
    String? senderUid,
  }) async {
    final idsToDelete = <String>{
      if (notificationId != null && notificationId.isNotEmpty) notificationId,
    };

    if (activityId != null &&
        activityId.isNotEmpty &&
        senderUid != null &&
        senderUid.isNotEmpty) {
      for (final n in _cachedItems) {
        if (n.type == NotificationTypes.joinRequest &&
            n.relatedActivityId == activityId &&
            n.senderId == senderUid &&
            n.id.isNotEmpty) {
          idsToDelete.add(n.id);
        }
      }
    }

    if (idsToDelete.isEmpty) return true;

    bool allOk = true;
    for (final id in idsToDelete) {
      try {
        await _api.deleteNotification(id);
      } catch (e) {
        allOk = false;
        debugPrint('[NotificationRepository] deleteJoinRequest error ($id): $e');
      }
    }
    _cachedItems =
        _cachedItems.where((n) => !idsToDelete.contains(n.id)).toList();
    _emitCache();
    return allOk;
  }

  Future<bool> markAsRead(String notificationId) async {
    if (notificationId.isEmpty) return false;
    try {
      final ok = await _api.markAsRead(notificationId);
      _cachedItems = _cachedItems
          .map((n) => n.id == notificationId ? n.copyWith(isRead: true) : n)
          .toList();
      _emitCache();
      return ok;
    } catch (e) {
      debugPrint('[NotificationRepository] markAsRead error: $e');
      return false;
    }
  }

  Future<bool> clearAllNotifications(String recipientUid) async {
    if (recipientUid.isEmpty) return false;
    try {
      final ok = await _api.clearAll();
      if (ok) {
        _cachedItems = [];
        _emitCache();
      }
      return ok;
    } catch (e) {
      debugPrint('[NotificationRepository] clearAllNotifications error: $e');
      return false;
    }
  }

  Future<bool> markAllAsRead(String recipientUid) async {
    if (recipientUid.isEmpty) return false;
    try {
      final ok = await _api.markAllAsRead();
      if (ok) {
        _cachedItems =
            _cachedItems.map((n) => n.copyWith(isRead: true)).toList();
        _emitCache();
      }
      return ok;
    } catch (e) {
      debugPrint('[NotificationRepository] markAllAsRead error: $e');
      return false;
    }
  }
}
