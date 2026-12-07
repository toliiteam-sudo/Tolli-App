import 'dart:async';
import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../../constants/app_colors.dart';
import '../../../controllers/activities_controller.dart';
import '../../../controllers/auth_controller.dart';
import '../../../controllers/notification_controller.dart';
import '../../../models/activity_model.dart';
import '../../../repositories/community_repository.dart';
import '../../../utils/activity_schedule_validator.dart';
import '../models/chat_module_models.dart';

/// Presenter for the Chat hub screen, separating active activity groups and public communities.
class ChatHubPresenter extends ChangeNotifier {
  final CommunityRepository _communityRepo;
  final ActivitiesController _activitiesController;

  ChatFilterTab _selectedTab = ChatFilterTab.activities;
  String _searchQuery = '';
  Set<String> _joinedCommunityIds = <String>{};
  List<ActivityConversationSummary> _activityConversations = [];
  final Map<String, int> _messageUnreadByRoom = {};
  final Map<String, String> _latestPreviewByRoom = {};
  final Map<String, String> _latestTimeByRoom = {};
  final Map<String, StreamSubscription<List<ChatMessageModel>>> _roomMsgSubs = {};
  StreamSubscription<List<String>>? _joinedSubscription;
  StreamSubscription<List<ActivityConversationSummary>>? _conversationsSubscription;

  static final Map<String, ChatGroupItem> discoverAndLocalCatalog = {
    'comm_1': const ChatGroupItem(
      id: 'comm_1',
      title: 'Box Cricket Bhavnagar',
      lastMessage: 'Tap to view live chat',
      time: '',
      icon: Icons.sports_cricket_rounded,
      iconColor: Color(0xFF0284C7),
      iconBgColor: Color(0xFFE0F2FE),
      avatarInitials: 'BC',
      membersCount: 'Local Group',
    ),
    'comm_2': const ChatGroupItem(
      id: 'comm_2',
      title: 'Weekend Cyclists 🚴',
      lastMessage: 'Tap to view live chat',
      time: '',
      icon: Icons.directions_bike_rounded,
      iconColor: Color(0xFF16A34A),
      iconBgColor: Color(0xFFDCFCE7),
      avatarInitials: 'WC',
      membersCount: 'Local Group',
    ),
    'comm_3': const ChatGroupItem(
      id: 'comm_3',
      title: 'Pickleball Players',
      lastMessage: 'Tap to view live chat',
      time: '',
      icon: Icons.sports_tennis_rounded,
      iconColor: Color(0xFFD97706),
      iconBgColor: Color(0xFFFEF3C7),
      avatarInitials: 'PB',
      membersCount: 'Local Group',
    ),
    'comm_4': const ChatGroupItem(
      id: 'comm_4',
      title: 'Bhavnagar Football',
      lastMessage: 'Tap to view live chat',
      time: '',
      icon: Icons.sports_soccer_rounded,
      iconColor: Color(0xFF7C3AED),
      iconBgColor: Color(0xFFF3E8FF),
      avatarInitials: 'BF',
      membersCount: 'Local Group',
    ),
    'disc_1': const ChatGroupItem(
      id: 'disc_1',
      title: 'Sports & Games',
      lastMessage: 'Tap to join group chat',
      time: '',
      icon: Icons.sports_cricket_rounded,
      iconColor: Color(0xFF0284C7),
      iconBgColor: Color(0xFFE8F0FE),
      avatarInitials: 'SG',
      membersCount: 'Open Community',
      description: 'Connect with local sports players in your city. Find players for cricket, football, badminton, and more.',
    ),
    'disc_2': const ChatGroupItem(
      id: 'disc_2',
      title: 'Cycling Crew',
      lastMessage: 'Morning rides planned!',
      time: 'Just now',
      icon: Icons.directions_bike_rounded,
      iconColor: Color(0xFF16A34A),
      iconBgColor: Color(0xFFE6F7ED),
      avatarInitials: 'CC',
      membersCount: '95+ members',
      description: 'Explore scenic routes around Bhavnagar with fellow cycling enthusiasts every weekend!',
    ),
    'disc_3': const ChatGroupItem(
      id: 'disc_3',
      title: 'Weekend Out',
      lastMessage: 'Takhteshwar hike coming up!',
      time: 'Just now',
      icon: Icons.hiking_rounded,
      iconColor: Color(0xFFEA580C),
      iconBgColor: Color(0xFFFFF1E8),
      avatarInitials: 'WO',
      membersCount: '110+ members',
      description: 'Outdoor meetups, nature walks, hikes, and weekend getaways with fun active groups!',
    ),
  };

  ChatHubPresenter({
    CommunityRepository? communityRepo,
    ActivitiesController? activitiesController,
  })  : _communityRepo = communityRepo ?? CommunityRepository(),
        _activitiesController = activitiesController ?? ActivitiesController();

  ChatFilterTab get selectedTab => _selectedTab;
  String get searchQuery => _searchQuery;
  Set<String> get joinedCommunityIds => _joinedCommunityIds;

  void init() {
    AuthController.instance.addListener(_onAuthChanged);
    _activitiesController.addListener(_onActivitiesChanged);
    NotificationController.instance.addListener(_onNotificationsChanged);
    _bindStreams();
  }

  @override
  void dispose() {
    AuthController.instance.removeListener(_onAuthChanged);
    _activitiesController.removeListener(_onActivitiesChanged);
    NotificationController.instance.removeListener(_onNotificationsChanged);
    _joinedSubscription?.cancel();
    _conversationsSubscription?.cancel();
    _clearRoomMessageSubs();
    super.dispose();
  }

  void _clearRoomMessageSubs() {
    for (final sub in _roomMsgSubs.values) {
      sub.cancel();
    }
    _roomMsgSubs.clear();
  }

  void selectTab(ChatFilterTab tab) {
    if (_selectedTab == tab) return;
    _selectedTab = tab;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    final trimmed = query.trim();
    if (_searchQuery == trimmed) return;
    _searchQuery = trimmed;
    notifyListeners();
  }

  void refresh() {
    _bindStreams();
    notifyListeners();
  }

  void _onAuthChanged() => _bindStreams();
  void _onActivitiesChanged() {
    _syncRoomUnreadWatchers();
    notifyListeners();
  }
  void _onNotificationsChanged() => notifyListeners();

  String _currentUid() {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? '';
    } catch (_) {
      return '';
    }
  }

  void _bindStreams() {
    _joinedSubscription?.cancel();
    _conversationsSubscription?.cancel();
    _clearRoomMessageSubs();
    _messageUnreadByRoom.clear();
    final uid = _currentUid();

    if (uid.isEmpty) {
      _joinedCommunityIds = <String>{};
      _activityConversations = [];
      notifyListeners();
      return;
    }

    _joinedSubscription = _communityRepo.watchJoinedCommunityIds(uid).listen((ids) {
      _joinedCommunityIds = ids.toSet();
      _syncRoomUnreadWatchers();
      notifyListeners();
    });

    _conversationsSubscription = _communityRepo.watchUserActivityConversations(uid).listen((convs) {
      _activityConversations = convs;
      _syncRoomUnreadWatchers();
      notifyListeners();
    });
    _syncRoomUnreadWatchers();
  }

  void _syncRoomUnreadWatchers() {
    final uid = _currentUid();
    if (uid.isEmpty) return;

    final desired = <String, bool>{};
    for (final id in _joinedCommunityIds) {
      desired['comm:$id'] = false;
    }
    for (final act in _activitiesController.userActivities) {
      if (isActivityActive(act)) {
        desired['act:${act.id}'] = true;
      }
    }
    for (final conv in _activityConversations) {
      if (conv.isActive) {
        desired['act:${conv.id}'] = true;
      }
    }

    for (final staleKey in _roomMsgSubs.keys.where((k) => !desired.containsKey(k)).toList()) {
      _roomMsgSubs.remove(staleKey)?.cancel();
      _messageUnreadByRoom.remove(staleKey);
    }

    for (final entry in desired.entries) {
      final key = entry.key;
      if (_roomMsgSubs.containsKey(key)) continue;
      final isGroup = entry.value;
      final roomId = key.substring(key.indexOf(':') + 1);
      _roomMsgSubs[key] = _communityRepo
          .watchCommunityMessages(
        communityId: roomId,
        currentUid: uid,
        limit: 40,
        isActivityGroup: isGroup,
      )
          .listen((msgs) {
        int unread = 0;
        ChatMessageModel? lastNonSystem;
        for (final m in msgs) {
          if (!m.isSystem) {
            lastNonSystem = m;
            if (m.senderId != uid && !m.readBy.contains(uid)) {
              unread++;
            }
          }
        }
        _messageUnreadByRoom[key] = unread;
        if (lastNonSystem != null) {
          _latestPreviewByRoom[key] = lastNonSystem.isMe
              ? 'You: ${lastNonSystem.text}'
              : '${lastNonSystem.sender}: ${lastNonSystem.text}';
          _latestTimeByRoom[key] = lastNonSystem.time;
        }
        notifyListeners();
      });
    }
  }

  static bool isActivityActive(ActivityModel act) {
    if (act.id.isEmpty) return false;
    if (ActivityScheduleValidator.isTerminalStatus(act.status)) return false;
    return !act.isExpired;
  }

  /// Pure helper for building active-only activity group chats (also directly unit-testable).
  static List<ChatGroupItem> buildActiveActivityGroups({
    required List<ActivityModel> activeUserActivities,
    required List<ActivityConversationSummary> conversations,
    required String currentUid,
    Map<String, int> unreadByRoom = const {},
  }) {
    final Map<String, ActivityModel> activeById = {
      for (final a in activeUserActivities)
        if (isActivityActive(a)) a.id: a,
    };

    final Map<String, ChatGroupItem> groups = {};

    // 1. Only attach conversations whose parent activity is confirmed ACTIVE.
    for (final conv in conversations) {
      if (!conv.isActive) continue;
      final act = activeById[conv.activityId];
      if (act == null) continue; // Strictly omit ended/cancelled/deleted activities

      final isHost = act.isHost || (currentUid.isNotEmpty && act.hostId == currentUid);
      final cleanTitle = act.title.isNotEmpty ? '${act.title} Chat' : conv.title;
      final initials = cleanTitle.trim().isNotEmpty
          ? cleanTitle.trim().substring(0, cleanTitle.trim().length >= 2 ? 2 : 1).toUpperCase()
          : 'AC';

      groups[act.id] = ChatGroupItem(
        id: conv.id,
        activityId: act.id,
        title: cleanTitle,
        lastMessage: conv.lastMessage,
        time: _formatConvTime(conv.lastMessageTime),
        unreadCount: unreadByRoom['act:${conv.id}'] ?? unreadByRoom['act:${act.id}'] ?? 0,
        icon: Icons.sports_rounded,
        iconColor: AppColors.primary,
        iconBgColor: const Color(0xFFE8F0FE),
        avatarInitials: initials,
        membersCount: '${act.joinedPlayers} players',
        description: act.subtitle,
        isActivityGroup: true,
        isHostGroup: isHost,
        activity: act,
      );
    }

    // 2. Include active upcoming user activities even before conversation snapshot arrives.
    for (final act in activeById.values) {
      if (groups.containsKey(act.id)) continue;
      final isHost = act.isHost || (currentUid.isNotEmpty && act.hostId == currentUid);
      final cleanTitle = '${act.title} Chat';
      final initials = act.title.trim().isNotEmpty
          ? act.title.trim().substring(0, act.title.trim().length >= 2 ? 2 : 1).toUpperCase()
          : 'AC';

      groups[act.id] = ChatGroupItem(
        id: act.id,
        activityId: act.id,
        title: cleanTitle,
        lastMessage: act.subtitle.isNotEmpty ? act.subtitle : 'Tap to open activity group chat',
        time: '',
        unreadCount: unreadByRoom['act:${act.id}'] ?? 0,
        icon: Icons.sports_rounded,
        iconColor: AppColors.primary,
        iconBgColor: const Color(0xFFE8F0FE),
        avatarInitials: initials,
        membersCount: '${act.joinedPlayers} players',
        description: act.subtitle,
        isActivityGroup: true,
        isHostGroup: isHost,
        activity: act,
      );
    }

    return groups.values.toList();
  }

  static String _formatConvTime(DateTime? dt) {
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${dt.day}/${dt.month}';
  }

  bool _matchesQuery(ChatGroupItem item) {
    if (_searchQuery.isEmpty) return true;
    final q = _searchQuery.toLowerCase();
    return item.title.toLowerCase().contains(q) ||
        item.lastMessage.toLowerCase().contains(q) ||
        item.description.toLowerCase().contains(q);
  }

  Map<String, int> get _mergedUnreadByRoom {
    final notifCounts = NotificationController.instance.unreadChatCountsByRoom;
    final merged = <String, int>{...notifCounts};
    for (final entry in _messageUnreadByRoom.entries) {
      merged[entry.key] = math.max(merged[entry.key] ?? 0, entry.value);
    }
    return merged;
  }

  List<ChatGroupItem> get allActiveActivityGroups => buildActiveActivityGroups(
        activeUserActivities: _activitiesController.userActivities,
        conversations: _activityConversations,
        currentUid: _currentUid(),
        unreadByRoom: _mergedUnreadByRoom,
      );

  List<ChatGroupItem> get filteredActivityGroups =>
      allActiveActivityGroups.where(_matchesQuery).toList();

  List<ChatGroupItem> get allJoinedCommunities {
    final unreadMap = _mergedUnreadByRoom;
    return _joinedCommunityIds.map((id) {
      final key = 'comm:$id';
      final unread = unreadMap[key] ?? 0;
      final base = discoverAndLocalCatalog[id] ??
          ChatGroupItem(
            id: id,
            title: id,
            lastMessage: 'Tap to view live chat',
            time: '',
            icon: Icons.groups_rounded,
            iconColor: AppColors.primary,
            iconBgColor: const Color(0xFFE0F2FE),
            avatarInitials: id.length >= 2 ? id.substring(0, 2).toUpperCase() : 'CM',
          );
      return base.copyWith(
        unreadCount: unread,
        lastMessage: _latestPreviewByRoom[key] ?? base.lastMessage,
        time: _latestTimeByRoom[key] ?? base.time,
      );
    }).toList();
  }

  int get totalUnreadActivityChats =>
      allActiveActivityGroups.fold<int>(0, (sum, item) => sum + item.unreadCount);

  int get totalUnreadCommunityChats =>
      allJoinedCommunities.fold<int>(0, (sum, item) => sum + item.unreadCount);

  List<ChatGroupItem> get filteredJoinedCommunities =>
      allJoinedCommunities.where(_matchesQuery).toList();

  List<ChatGroupItem> get filteredDiscoverCommunities {
    final discover = [
      discoverAndLocalCatalog['disc_1']!,
      discoverAndLocalCatalog['disc_2']!,
      discoverAndLocalCatalog['disc_3']!,
    ];
    return discover
        .where((item) => !_joinedCommunityIds.contains(item.id) && _matchesQuery(item))
        .toList();
  }
}
