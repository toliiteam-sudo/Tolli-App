import 'package:flutter/material.dart';
import '../../catalog/models/catalog_models.dart';
import '../../chat/models/chat_module_models.dart';

/// Community item returned by `GET /api/communities` (Module 4).
class CommunityDto {
  final String id;
  final String title;
  final String description;
  final String sportCategory;
  final String city;
  final String avatarInitials;
  final String iconKey;
  final String iconColorHex;
  final String iconBgHex;
  final bool isDiscoverable;
  final int memberCount;
  final int unreadCount;
  final bool isJoined;

  const CommunityDto({
    required this.id,
    required this.title,
    required this.description,
    this.sportCategory = 'sports',
    this.city = 'Bhavnagar',
    required this.avatarInitials,
    this.iconKey = 'groups',
    this.iconColorHex = '#063E9E',
    this.iconBgHex = '#E0F2FE',
    this.isDiscoverable = true,
    this.memberCount = 0,
    this.unreadCount = 0,
    this.isJoined = false,
  });

  factory CommunityDto.fromJson(Map<String, dynamic> json) {
    final title = (json['title'] ?? '').toString();
    final initialsRaw = (json['avatarInitials'] ?? '').toString().trim();
    final fallbackInitials = title.trim().length >= 2
        ? title.trim().substring(0, 2).toUpperCase()
        : (title.isNotEmpty ? title[0].toUpperCase() : 'CM');

    return CommunityDto(
      id: (json['id'] ?? '').toString(),
      title: title,
      description: (json['description'] ?? '').toString(),
      sportCategory: (json['sportCategory'] ?? 'sports').toString(),
      city: (json['city'] ?? 'Bhavnagar').toString(),
      avatarInitials: initialsRaw.isNotEmpty ? initialsRaw : fallbackInitials,
      iconKey: (json['iconKey'] ?? 'groups').toString(),
      iconColorHex: (json['iconColorHex'] ?? '#063E9E').toString(),
      iconBgHex: (json['iconBgHex'] ?? '#E0F2FE').toString(),
      isDiscoverable: json['isDiscoverable'] == true || json['isDiscoverable'] == null,
      memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      isJoined: json['isJoined'] == true,
    );
  }

  static IconData resolveIcon(String iconKey) {
    switch (iconKey.trim().toLowerCase()) {
      case 'cricket':
      case 'box_cricket':
        return Icons.sports_cricket_rounded;
      case 'cycling':
      case 'bike':
        return Icons.directions_bike_rounded;
      case 'pickleball':
      case 'tennis':
        return Icons.sports_tennis_rounded;
      case 'football':
      case 'soccer':
        return Icons.sports_soccer_rounded;
      case 'hiking':
      case 'walk':
        return Icons.hiking_rounded;
      case 'badminton':
        return Icons.sports_baseball_rounded;
      case 'basketball':
        return Icons.sports_basketball_rounded;
      default:
        return Icons.groups_rounded;
    }
  }

  ChatGroupItem toChatGroupItem() {
    final membersLabel =
        memberCount > 0 ? '$memberCount members' : 'Open Community';
    return ChatGroupItem(
      id: id,
      title: title,
      lastMessage: isJoined ? 'Tap to view live chat' : 'Tap to join group chat',
      time: '',
      unreadCount: unreadCount,
      icon: resolveIcon(iconKey),
      iconColor: parseHexColor(iconColorHex, fallback: const Color(0xFF063E9E)),
      iconBgColor: parseHexColor(iconBgHex, fallback: const Color(0xFFE0F2FE)),
      avatarInitials: avatarInitials,
      membersCount: membersLabel,
      description: description,
      isActivityGroup: false,
      isHostGroup: false,
    );
  }
}

class CommunitiesFeedResponse {
  final List<CommunityDto> joinedCommunities;
  final List<CommunityDto> discoverCommunities;

  const CommunitiesFeedResponse({
    this.joinedCommunities = const [],
    this.discoverCommunities = const [],
  });
}
