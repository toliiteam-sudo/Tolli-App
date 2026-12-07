import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_colors.dart';
import '../constants/app_typography.dart';
import '../controllers/auth_controller.dart';
import '../modules/chat/models/chat_module_models.dart';
import '../modules/chat/presenters/chat_hub_presenter.dart';
import '../modules/chat/widgets/chat_tab_slider.dart';
import '../repositories/activity_repository.dart';
import '../repositories/community_repository.dart';
import '../utils/app_transitions.dart';
import '../widgets/toli_header.dart';
import '../widgets/toli_refresh_indicator.dart';
import 'community_chat_screen.dart';

class CommunityModel {
  final String id;
  final String title;
  final String lastMessage;
  final String time;
  final int unreadCount;
  final IconData icon;
  final Color iconColor;
  final Color iconBgColor;
  final String avatarInitials;
  final String membersCount;
  final String description;
  final bool isActivityGroup;
  final bool isHostGroup;

  const CommunityModel({
    required this.id,
    required this.title,
    required this.lastMessage,
    required this.time,
    this.unreadCount = 0,
    required this.icon,
    required this.iconColor,
    required this.iconBgColor,
    required this.avatarInitials,
    this.membersCount = '120+ members',
    this.description =
        'Connect with local players, share match updates, and organize games in Bhavnagar!',
    this.isActivityGroup = false,
    this.isHostGroup = false,
  });
}

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final ChatHubPresenter _presenter;

  @override
  void initState() {
    super.initState();
    _presenter = ChatHubPresenter()..init();
    _searchController.addListener(() {
      _presenter.setSearchQuery(_searchController.text);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _presenter.dispose();
    super.dispose();
  }

  void _openChat(ChatGroupItem item) {
    HapticFeedback.lightImpact();
    final VoidCallback? onLeave = (item.isActivityGroup && item.isHostGroup)
        ? null
        : () async {
            final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
            if (uid.isEmpty) return;
            if (item.isActivityGroup) {
              await ActivityRepository().leaveActivity(item.id, uid);
            } else {
              await CommunityRepository().leaveCommunity(
                communityId: item.id,
                uid: uid,
              );
            }
          };

    Navigator.of(context).push(
      AppTransitions.slidePageRoute(
        CommunityChatScreen(
          communityId: item.id,
          title: item.title,
          membersCount: item.membersCount,
          avatarInitials: item.avatarInitials,
          isActivityGroup: item.isActivityGroup,
          initialActivity: item.activity,
          onLeaveGroup: onLeave,
        ),
      ),
    );
  }

  void _showJoinCommunityDialog(ChatGroupItem community) {
    HapticFeedback.lightImpact();
    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: community.iconBgColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(community.icon, color: community.iconColor, size: 28),
              ),
              const SizedBox(height: 14),
              Text(
                community.title,
                textAlign: TextAlign.center,
                style: AppTypography.headline.copyWith(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  community.membersCount,
                  style: AppTypography.caption.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                community.description,
                textAlign: TextAlign.center,
                style: AppTypography.bodySubtitle.copyWith(
                  fontSize: 13.5,
                  color: const Color(0xFF64748B),
                  height: 1.38,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(dialogCtx),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        'Cancel',
                        style: AppTypography.buttonText.copyWith(
                          color: const Color(0xFF475569),
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(dialogCtx);
                        _joinCommunity(community);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        'Join Group',
                        style: AppTypography.buttonText.copyWith(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _joinCommunity(ChatGroupItem community) async {
    String uid = '';
    try {
      uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    } catch (_) {}

    final name = AuthController.instance.state.displayName.isNotEmpty
        ? AuthController.instance.state.displayName
        : 'Sports Player';

    if (uid.isNotEmpty) {
      await CommunityRepository().joinCommunity(
        communityId: community.id,
        uid: uid,
        userName: name,
        userPhotoUrl: AuthController.instance.state.avatarUrl,
        communityTitle: community.title,
      );
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Successfully joined ${community.title}!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      _openChat(community);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: _presenter,
            builder: (context, _) {
              final activityGroups = _presenter.filteredActivityGroups;
              final joinedCommunities = _presenter.filteredJoinedCommunities;
              final discoverCommunities = _presenter.filteredDiscoverCommunities;
              final isActivitiesTab = _presenter.selectedTab == ChatFilterTab.activities;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Header
                  Container(
                    color: const Color(0xFFF8FAFC),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: ListenableBuilder(
                      listenable: AuthController.instance,
                      builder: (context, _) {
                        final state = AuthController.instance.state;
                        final firstName = state.firstName.trim();
                        final title = firstName.isNotEmpty ? 'Hey $firstName!' : 'Hey!';
                        final city = state.selectedCity.trim().isNotEmpty
                            ? state.selectedCity.trim()
                            : 'Bhavnagar';
                        return ToliHeader(title: title, subtitle: city);
                      },
                    ),
                  ),

                  // 2. Search Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: Container(
                      height: 50,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(25),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Row(
                        children: [
                          const Icon(Icons.search_rounded, color: AppColors.primary, size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              maxLength: 100,
                              style: AppTypography.bodySubtitle.copyWith(
                                fontSize: 14,
                                color: const Color(0xFF0F172A),
                              ),
                              decoration: InputDecoration(
                                hintText: isActivitiesTab
                                    ? 'Search active activity chats'
                                    : 'Search communities',
                                hintStyle: AppTypography.caption.copyWith(
                                  fontSize: 14,
                                  color: const Color(0xFF94A3B8),
                                  fontWeight: FontWeight.w400,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                counterText: '',
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                          if (_presenter.searchQuery.isNotEmpty)
                            GestureDetector(
                              onTap: _searchController.clear,
                              child: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // 3. Slide Bar Separating Activities & Communities
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: ChatTabSlider(
                      selectedTab: _presenter.selectedTab,
                      activityCount: _presenter.allActiveActivityGroups.length,
                      communityCount: _presenter.allJoinedCommunities.length,
                      activityUnreadCount: _presenter.totalUnreadActivityChats,
                      communityUnreadCount: _presenter.totalUnreadCommunityChats,
                      onTabChanged: _presenter.selectTab,
                    ),
                  ),

                  // 4. Tab Content Area
                  Expanded(
                    child: ToliRefreshIndicator(
                      onRefresh: () async {
                        _presenter.refresh();
                        await Future.delayed(const Duration(milliseconds: 500));
                      },
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: ClampingScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                        child: isActivitiesTab
                            ? _buildActivitiesSection(activityGroups)
                            : _buildCommunitiesSection(
                                joinedCommunities,
                                discoverCommunities,
                              ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildActivitiesSection(List<ChatGroupItem> activityGroups) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Active Activity Chats',
          style: AppTypography.headline.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 12),
        if (activityGroups.isEmpty)
          _buildEmptyCard(
            icon: _presenter.searchQuery.isNotEmpty
                ? Icons.search_off_rounded
                : Icons.sports_cricket_outlined,
            title: _presenter.searchQuery.isNotEmpty
                ? 'No matching active activity chats'
                : 'No active activity chats yet',
            subtitle: _presenter.searchQuery.isNotEmpty
                ? 'Try searching a different activity name.'
                : 'Join or create an upcoming activity to chat with players.',
          )
        else
          _buildChatGroupList(activityGroups),
        SizedBox(height: MediaQuery.of(context).padding.bottom + 90),
      ],
    );
  }

  Widget _buildCommunitiesSection(
    List<ChatGroupItem> joinedCommunities,
    List<ChatGroupItem> discoverCommunities,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Your Communities',
          style: AppTypography.headline.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 12),
        if (joinedCommunities.isEmpty)
          _buildEmptyCard(
            icon: _presenter.searchQuery.isNotEmpty
                ? Icons.search_off_rounded
                : Icons.groups_outlined,
            title: _presenter.searchQuery.isNotEmpty
                ? 'No matching communities'
                : 'No joined communities yet',
            subtitle: _presenter.searchQuery.isNotEmpty
                ? 'Try searching a different community name.'
                : 'Join a community below to connect with local players.',
          )
        else
          _buildChatGroupList(joinedCommunities),
        const SizedBox(height: 26),
        if (discoverCommunities.isNotEmpty) ...[
          Text(
            'Discover Communities',
            style: AppTypography.headline.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              ...discoverCommunities.asMap().entries.map((entry) {
                final idx = entry.key;
                final comm = entry.value;
                final isLast = idx == discoverCommunities.length - 1;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: isLast ? 0 : 10),
                    child: _buildDiscoverCard(comm),
                  ),
                );
              }),
              if (discoverCommunities.length == 1)
                const Spacer(flex: 2)
              else if (discoverCommunities.length == 2)
                const Spacer(flex: 1),
            ],
          ),
        ],
        SizedBox(height: MediaQuery.of(context).padding.bottom + 90),
      ],
    );
  }

  Widget _buildEmptyCard({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 36, color: const Color(0xFF94A3B8)),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.titleMedium.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: AppTypography.caption.copyWith(
              fontSize: 12,
              color: const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatGroupList(List<ChatGroupItem> items) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: items.asMap().entries.map((entry) {
          final idx = entry.key;
          final comm = entry.value;
          final isLast = idx == items.length - 1;

          return Column(
            children: [
              InkWell(
                onTap: () => _openChat(comm),
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(idx == 0 ? 18 : 0),
                  bottom: Radius.circular(isLast ? 18 : 0),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: comm.iconBgColor,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(comm.icon, color: comm.iconColor, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    comm.title,
                                    style: AppTypography.titleMedium.copyWith(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF0F172A),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (comm.isActivityGroup) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEFF6FF),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'Activity',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              comm.lastMessage,
                              style: AppTypography.caption.copyWith(
                                fontSize: 12.5,
                                color: const Color(0xFF64748B),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            comm.time,
                            style: AppTypography.caption.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: comm.unreadCount > 0
                                  ? AppColors.primary
                                  : const Color(0xFF94A3B8),
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (comm.unreadCount > 0)
                            Container(
                              width: 20,
                              height: 20,
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '${comm.unreadCount}',
                                style: AppTypography.caption.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            )
                          else
                            const SizedBox(height: 20),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (!isLast)
                const Divider(color: Color(0xFFF1F5F9), height: 1, indent: 74),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDiscoverCard(ChatGroupItem comm) {
    return GestureDetector(
      onTap: () => _showJoinCommunityDialog(comm),
      child: Container(
        height: 106,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        decoration: BoxDecoration(
          color: comm.iconBgColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: Icon(comm.icon, color: comm.iconColor, size: 20),
            ),
            const SizedBox(height: 10),
            Text(
              comm.title,
              style: AppTypography.caption.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
