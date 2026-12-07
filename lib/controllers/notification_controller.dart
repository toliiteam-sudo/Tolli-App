import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/notification_model.dart';
import '../repositories/notification_repository.dart';
import '../services/push_notification_service.dart';

class NotificationController extends ChangeNotifier {
  static final NotificationController _instance = NotificationController._internal();
  factory NotificationController() => _instance;
  static NotificationController get instance => _instance;

  NotificationRepository _repository = NotificationRepository();

  StreamSubscription<List<NotificationModel>>? _notificationsSubscription;
  StreamSubscription<User?>? _authSubscription;

  List<NotificationModel> _notifications = [];
  int _unreadCount = 0;
  bool _isLoading = false;
  String? _errorMessage;
  String? _currentUid;
  String? _activeChatRoomId;
  bool _activeChatIsActivityGroup = false;
  VoidCallback? _testRetryHandler;
  bool _hasHydratedInitialStream = false;
  final Set<String> _shownLocalPushKeys = <String>{};

  List<NotificationModel> get notifications => _notifications;
  int get unreadCount => _unreadCount;
  bool get hasUnread => _unreadCount > 0;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get activeChatRoomId => _activeChatRoomId;
  bool get activeChatIsActivityGroup => _activeChatIsActivityGroup;

  static String _roomBadgeKey(String roomId, {required bool isActivityGroup}) =>
      '${isActivityGroup ? 'act' : 'comm'}:$roomId';

  /// Unread chat count per room derived from unread chat notifications
  Map<String, int> get unreadChatCountsByRoom {
    final Map<String, int> counts = {};
    for (final n in _notifications) {
      if (n.isRead || !n.isChatNotification) continue;
      final roomId = n.effectiveChatRoomId;
      if (roomId == null || roomId.isEmpty) continue;
      final key = _roomBadgeKey(roomId, isActivityGroup: n.isActivityGroup);
      counts[key] = (counts[key] ?? 0) + n.messageCount;
    }
    return counts;
  }

  int unreadChatCountForRoom(String roomId, {required bool isActivityGroup}) {
    if (roomId.isEmpty) return 0;
    return unreadChatCountsByRoom[_roomBadgeKey(roomId, isActivityGroup: isActivityGroup)] ?? 0;
  }

  int get totalUnreadActivityChatCount {
    int total = 0;
    for (final n in _notifications) {
      if (!n.isRead && n.isChatNotification && n.isActivityGroup) {
        total += n.messageCount;
      }
    }
    return total;
  }

  int get totalUnreadCommunityChatCount {
    int total = 0;
    for (final n in _notifications) {
      if (!n.isRead && n.isChatNotification && !n.isActivityGroup) {
        total += n.messageCount;
      }
    }
    return total;
  }

  int get totalUnreadChatCount =>
      totalUnreadActivityChatCount + totalUnreadCommunityChatCount;

  @visibleForTesting
  void setTestRepository(NotificationRepository repo) {
    _repository = repo;
  }

  @visibleForTesting
  void setTestRetryHandler(VoidCallback? handler) {
    _testRetryHandler = handler;
  }

  @visibleForTesting
  void setTestLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  @visibleForTesting
  void setTestError(String? error) {
    _errorMessage = error;
    _isLoading = false;
    notifyListeners();
  }

  @visibleForTesting
  void setTestNotifications(List<NotificationModel> items) {
    _isLoading = false;
    _errorMessage = null;
    _applyNotifications(items);
  }

  NotificationController._internal() {
    _initAuthListener();
  }

  void _initAuthListener() {
    _authSubscription?.cancel();
    try {
      _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
        _startSubscriptionForUser(user?.uid);
      });
      final currentUid = FirebaseAuth.instance.currentUser?.uid;
      _startSubscriptionForUser(currentUid);
    } catch (e) {
      debugPrint('NotificationController auth listener omitted in non-Firebase test environment: $e');
    }
  }

  void _startSubscriptionForUser(String? uid) {
    _notificationsSubscription?.cancel();
    _currentUid = uid;
    if (uid != null && uid.isNotEmpty) {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();

      _notificationsSubscription = _repository.watchNotifications(uid).listen((items) {
        _isLoading = false;
        _errorMessage = null;
        final isFirstSnapshot = !_hasHydratedInitialStream;
        _hasHydratedInitialStream = true;
        _applyNotifications(items, triggerOsAlert: !isFirstSnapshot);
      }, onError: (error) {
        _isLoading = false;
        _errorMessage = 'Could not load notifications. Please try again.';
        debugPrint('NotificationController stream error: $error');
        notifyListeners();
      });
    } else {
      _isLoading = false;
      _errorMessage = null;
      _hasHydratedInitialStream = false;
      _shownLocalPushKeys.clear();
      _notifications = [];
      _unreadCount = 0;
      notifyListeners();
    }
  }

  void retry() {
    if (_testRetryHandler != null) {
      _testRetryHandler!();
      return;
    }
    String? uid = _currentUid;
    try {
      uid ??= FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {}
    _startSubscriptionForUser(uid);
  }

  /// Registers the currently open chat room so redundant unread alerts are suppressed.
  void enterChatRoom(String roomId, {required bool isActivityGroup}) {
    if (roomId.isEmpty) return;
    _activeChatRoomId = roomId;
    _activeChatIsActivityGroup = isActivityGroup;
    unawaited(markRoomNotificationsAsRead(roomId, isActivityGroup: isActivityGroup));
  }

  void leaveChatRoom(String roomId) {
    if (_activeChatRoomId == roomId) {
      _activeChatRoomId = null;
      _activeChatIsActivityGroup = false;
    }
  }

  void _applyNotifications(
    List<NotificationModel> rawItems, {
    bool triggerOsAlert = false,
  }) {
    final sorted = List<NotificationModel>.from(rawItems)
      ..sort((a, b) {
        final aTime = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      });

    // Deduplicate identical IDs and identical non-empty eventKeys (preserving distinct items without eventKey)
    final Set<String> seenIds = {};
    final Set<String> seenEventKeys = {};
    final List<NotificationModel> deduped = [];
    final List<String> autoReadIds = [];
    final List<NotificationModel> newAlertsToDisplay = [];

    for (var item in sorted) {
      if (item.id.isNotEmpty && !seenIds.add(item.id)) {
        continue;
      }
      if (item.eventKey != null &&
          item.eventKey!.isNotEmpty &&
          !seenEventKeys.add(item.eventKey!)) {
        continue;
      }

      // Active-room suppression: auto-read incoming chat notifications for currently open room
      if (!item.isRead &&
          item.isChatNotification &&
          _activeChatRoomId != null &&
          item.effectiveChatRoomId == _activeChatRoomId &&
          item.isActivityGroup == _activeChatIsActivityGroup) {
        if (item.id.isNotEmpty) autoReadIds.add(item.id);
        item = item.copyWith(isRead: true);
      }

      final pushKey = '${item.deduplicationKey}_${item.messageCount}';
      if (!item.isRead && _shownLocalPushKeys.add(pushKey) && triggerOsAlert) {
        newAlertsToDisplay.add(item);
      }

      deduped.add(item);
    }

    _notifications = deduped;
    _unreadCount = _notifications.where((n) => !n.isRead).length;
    notifyListeners();

    for (final id in autoReadIds) {
      unawaited(_repository.markAsRead(id));
    }
    for (final alert in newAlertsToDisplay) {
      unawaited(PushNotificationService.instance.showForNotificationModel(alert));
    }
  }

  Future<void> markAsRead(String notificationId) async {
    final idx = _notifications.indexWhere((n) => n.id == notificationId);
    if (idx != -1 && _notifications[idx].isRead) return;

    if (idx != -1) {
      _notifications[idx] = _notifications[idx].copyWith(isRead: true);
      _unreadCount = _notifications.where((n) => !n.isRead).length;
      notifyListeners();
    }

    await _repository.markAsRead(notificationId);
  }

  Future<void> markAllAsRead() async {
    _notifications = _notifications.map((n) => n.copyWith(isRead: true)).toList();
    _unreadCount = 0;
    notifyListeners();

    String uid = '';
    try {
      uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    } catch (_) {}
    if (uid.isNotEmpty) {
      await _repository.markAllAsRead(uid);
    }
  }

  Future<void> clearAllNotifications() async {
    _notifications = [];
    _unreadCount = 0;
    notifyListeners();

    String uid = '';
    try {
      uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    } catch (_) {}
    if (uid.isNotEmpty) {
      await _repository.clearAllNotifications(uid);
    }
  }

  Future<void> deleteNotificationById(String notificationId) async {
    if (notificationId.isEmpty) return;
    _notifications = _notifications.where((n) => n.id != notificationId).toList();
    _unreadCount = _notifications.where((n) => !n.isRead).length;
    notifyListeners();
    await _repository.deleteNotification(notificationId);
  }

  Future<void> markRoomNotificationsAsRead(
    String roomId, {
    bool? isActivityGroup,
  }) async {
    if (roomId.isEmpty) return;

    bool changed = false;
    final next = <NotificationModel>[];
    for (final n in _notifications) {
      final matchesRoom = n.isChatNotification &&
          n.effectiveChatRoomId == roomId &&
          (isActivityGroup == null || n.isActivityGroup == isActivityGroup);
      if (matchesRoom && !n.isRead) {
        changed = true;
        next.add(n.copyWith(isRead: true));
      } else {
        next.add(n);
      }
    }

    if (changed) {
      _notifications = next;
      _unreadCount = _notifications.where((n) => !n.isRead).length;
      notifyListeners();
    }

    String uid = '';
    try {
      uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    } catch (_) {}
    if (uid.isNotEmpty) {
      await _repository.markRoomNotificationsAsRead(
        recipientUid: uid,
        roomId: roomId,
        isActivityGroup: isActivityGroup,
      );
    }
  }

  /// Remove a handled join-request notification (and any duplicate requests from the same sender/activity)
  Future<void> removeJoinRequestNotification({
    String? notificationId,
    String? activityId,
    String? senderId,
  }) async {
    _notifications = _notifications.where((n) {
      if (notificationId != null && notificationId.isNotEmpty && n.id == notificationId) {
        return false;
      }
      if (n.type == NotificationTypes.joinRequest &&
          activityId != null &&
          activityId.isNotEmpty &&
          senderId != null &&
          senderId.isNotEmpty &&
          n.relatedActivityId == activityId &&
          n.senderId == senderId) {
        return false;
      }
      return true;
    }).toList();
    _unreadCount = _notifications.where((n) => !n.isRead).length;
    notifyListeners();

    String uid = '';
    try {
      uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    } catch (_) {}

    if (uid.isNotEmpty) {
      await _repository.deleteJoinRequestNotifications(
        recipientUid: uid,
        notificationId: notificationId,
        activityId: activityId,
        senderUid: senderId,
      );
    } else if (notificationId != null && notificationId.isNotEmpty) {
      await _repository.deleteNotification(notificationId);
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _notificationsSubscription?.cancel();
    super.dispose();
  }
}
