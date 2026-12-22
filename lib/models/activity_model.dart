import 'package:flutter/material.dart';
import '../constants/app_assets.dart';
import 'activity_request_model.dart';

enum SportCategory {
  boxCricket,
  pickleball,
  football,
  badminton,
  basketball,
  volleyball,
  tableTennis,
  running,
  cycling,
  yoga,
  gym,
  hiking,
  walking,
  cafeHangout,
  gaming,
  photography,
  movie,
  dance,
  shopping,
}

enum ActivityMembershipStatus {
  loading,
  host,
  joined,
  pending,
  waitlisted,
  notJoined,
}

enum SkillLevel {
  beginner('Beginner', Color(0xFFE8F0FE), Color(0xFF1E5BBF)),
  intermediate('Intermediate', Color(0xFFFEF3C7), Color(0xFFD97706)),
  allLevels('All Levels', Color(0xFFD1FAE5), Color(0xFF059669)),
  advanced('Advanced', Color(0xFFFFE4E6), Color(0xFFE11D48));

  final String label;
  final Color backgroundColor;
  final Color textColor;

  const SkillLevel(this.label, this.backgroundColor, this.textColor);

  static SkillLevel fromRaw(String? raw) {
    if (raw == null || raw.trim().isEmpty) return SkillLevel.allLevels;
    final clean = raw.trim().toLowerCase();
    for (final level in SkillLevel.values) {
      if (level.name.toLowerCase() == clean ||
          level.label.toLowerCase() == clean) {
        return level;
      }
    }
    return SkillLevel.allLevels;
  }
}

class ActivityModel {
  final String id;
  final String title;
  final String subtitle;
  final String iconAsset;
  final SportCategory sportCategory;
  final SkillLevel skillLevel;
  final int joinedPlayers;
  final int totalPlayers;
  final int pricePerPerson;
  final String note;
  final DateTime? date;
  final bool isHost;
  final String? hostId;
  final String? hostName;
  final String? hostUsername;
  final String? hostPhotoUrl;
  final String? venueId;
  final String? venueName;
  final String? venueLocation;
  final bool venueConfirmed;
  final List<PlayerModel>? players;
  final List<String>? participantIds;
  final List<ActivityRequestModel>? pendingRequests;
  final ActivityMembershipStatus? membershipStatus;
  final bool isInviteOnly;
  final String city;
  final double? latitude;
  final double? longitude;
  final double? distanceKm;
  final String equipment;
  final int durationMinutes;
  final String status; // 'scheduled', 'live', 'completed', 'cancelled'
  final List<String> coHostIds;
  final bool allowWaitlist;
  final bool isPrivate;
  final String? linkedBookingId;
  final String? shareUrl;

  const ActivityModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.iconAsset,
    this.sportCategory = SportCategory.boxCricket,
    required this.skillLevel,
    required this.joinedPlayers,
    required this.totalPlayers,
    required this.pricePerPerson,
    this.note = 'No equipment needed',
    this.date,
    this.isHost = false,
    this.hostId,
    this.hostName,
    this.hostUsername,
    this.hostPhotoUrl,
    this.venueId,
    this.venueName,
    this.venueLocation,
    this.venueConfirmed = true,
    this.players,
    this.participantIds,
    this.pendingRequests,
    this.membershipStatus,
    this.isInviteOnly = true,
    this.city = 'Bhavnagar',
    this.latitude,
    this.longitude,
    this.distanceKm,
    this.equipment = 'None',
    this.durationMinutes = 60,
    this.status = 'scheduled',
    this.coHostIds = const [],
    this.allowWaitlist = false,
    this.isPrivate = false,
    this.linkedBookingId,
    this.shareUrl,
  });

  DateTime? get endTimestamp =>
      date?.add(Duration(minutes: durationMinutes));

  bool get isExpired {
    if (status == 'cancelled' || status == 'completed' || status == 'expired') {
      return true;
    }
    if (date == null) {
      return true;
    }
    final now = DateTime.now();
    final effectiveEnd = endTimestamp ?? date!.add(Duration(minutes: durationMinutes));
    return effectiveEnd.isBefore(now);
  }

  static String _getMonthShort(int month) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return months[(month - 1) % 12];
  }

  static String _getWeekdayShort(int weekday) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[(weekday - 1) % 7];
  }

  String get displaySubtitle {
    if (date != null) {
      final now = DateTime.now();
      final isToday = date!.year == now.year && date!.month == now.month && date!.day == now.day;
      final tomorrow = now.add(const Duration(days: 1));
      final isTomorrow = date!.year == tomorrow.year && date!.month == tomorrow.month && date!.day == tomorrow.day;

      String datePrefix;
      if (isToday) {
        datePrefix = 'Today, ${date!.day} ${_getMonthShort(date!.month)}';
      } else if (isTomorrow) {
        datePrefix = 'Tomorrow, ${date!.day} ${_getMonthShort(date!.month)}';
      } else {
        datePrefix = '${_getWeekdayShort(date!.weekday)}, ${date!.day} ${_getMonthShort(date!.month)}';
      }

      final hour = date!.hour;
      final minute = date!.minute.toString().padLeft(2, '0');
      final period = hour >= 12 ? 'PM' : 'AM';
      final hour12 = hour % 12 == 0 ? 12 : hour % 12;
      final timeStr = '$hour12:$minute $period';

      final loc = (venueName != null && venueName!.isNotEmpty) ? venueName! : city;
      return '$datePrefix · $timeStr · $loc';
    }
    return subtitle;
  }

  double get progress =>
      totalPlayers > 0 ? (joinedPlayers / totalPlayers).clamp(0.0, 1.0) : 0.0;

  String get playersText => '$joinedPlayers/$totalPlayers players';

  String get priceText => '₹$pricePerPerson/person';

  static SportCategory parseSportCategory(String? raw) {
    if (raw == null || raw.trim().isEmpty) return SportCategory.boxCricket;
    final clean = raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    for (final cat in SportCategory.values) {
      if (cat.name.toLowerCase() == clean) return cat;
    }
    if (clean.contains('cricket')) return SportCategory.boxCricket;
    if (clean.contains('cafe') || clean.contains('coffee')) return SportCategory.cafeHangout;
    if (clean.contains('hangout')) return SportCategory.cafeHangout;
    return SportCategory.boxCricket;
  }

  static ActivityMembershipStatus? parseMembershipStatus(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    switch (raw.trim().toLowerCase()) {
      case 'host':
        return ActivityMembershipStatus.host;
      case 'joined':
        return ActivityMembershipStatus.joined;
      case 'pending':
        return ActivityMembershipStatus.pending;
      case 'waitlisted':
        return ActivityMembershipStatus.waitlisted;
      case 'notjoined':
      case 'not_joined':
        return ActivityMembershipStatus.notJoined;
      default:
        return null;
    }
  }

  static String getIconForCategory(SportCategory category) {
    switch (category) {
      case SportCategory.boxCricket:
        return AppAssets.actBoxCricket;
      case SportCategory.pickleball:
        return AppAssets.actPickleball;
      case SportCategory.football:
        return AppAssets.actFootball;
      case SportCategory.badminton:
        return AppAssets.actBadminton;
      case SportCategory.basketball:
        return AppAssets.actBasketball;
      case SportCategory.volleyball:
        return AppAssets.actVolleyball;
      case SportCategory.tableTennis:
        return AppAssets.actTableTennis;
      case SportCategory.running:
        return AppAssets.actRunning;
      case SportCategory.cycling:
        return AppAssets.actCycling;
      case SportCategory.yoga:
        return AppAssets.actYoga;
      case SportCategory.gym:
        return AppAssets.actGym;
      case SportCategory.hiking:
        return AppAssets.actHiking;
      case SportCategory.walking:
        return AppAssets.actWalking;
      case SportCategory.cafeHangout:
        return AppAssets.actCafeHangout;
      case SportCategory.gaming:
        return AppAssets.actGaming;
      case SportCategory.photography:
        return AppAssets.actPhotography;
      case SportCategory.movie:
        return AppAssets.actMovie;
      case SportCategory.dance:
        return AppAssets.actDance;
      case SportCategory.shopping:
        return AppAssets.actShopping;
    }
  }

  factory ActivityModel.fromJson(
    Map<String, dynamic> data, {
    String? idOverride,
    String? currentUid,
  }) {
    final String hostId = (data['hostId'] ?? data['host_id'] ?? '').toString();
    final category = parseSportCategory(
      (data['sportCategory'] ?? data['sport_category'])?.toString(),
    );
    final skill = SkillLevel.fromRaw(
      (data['skillLevel'] ?? data['skill_level'])?.toString(),
    );

    DateTime? date;
    final ts = data['startTimestampMs'] ??
        data['start_timestamp_ms'] ??
        data['startTimestamp'] ??
        data['date'];
    if (ts is DateTime) {
      date = ts;
    } else if (ts is num) {
      date = DateTime.fromMillisecondsSinceEpoch(ts.toInt());
    } else if (ts is String) {
      date = DateTime.tryParse(ts);
    }

    final rawPlayers = data['participants'] ?? data['players'];
    List<PlayerModel>? parsedPlayers;
    if (rawPlayers is List) {
      parsedPlayers = rawPlayers
          .whereType<Map>()
          .map((m) => PlayerModel.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    final rawParticipantIds = data['participantIds'];
    final List<String> participantIds = rawParticipantIds is List
        ? rawParticipantIds.map((e) => e.toString()).toList()
        : parsedPlayers != null
            ? parsedPlayers.map((p) => p.id).where((id) => id.isNotEmpty).toList()
            : (hostId.isNotEmpty ? [hostId] : <String>[]);

    final rawPendingReqs = data['pendingRequests'];
    List<ActivityRequestModel>? parsedRequests;
    if (rawPendingReqs is List) {
      parsedRequests = rawPendingReqs
          .whereType<Map>()
          .map(
            (m) => ActivityRequestModel.fromJson(
              Map<String, dynamic>.from(m),
              fallbackActivityId: (idOverride ?? data['id'] ?? '').toString(),
            ),
          )
          .toList();
    }

    final parsedMembership = parseMembershipStatus(
      (data['membershipStatus'] ?? data['membership_status'])?.toString(),
    );

    final bool derivedHost = parsedMembership == ActivityMembershipStatus.host ||
        (currentUid != null && currentUid.isNotEmpty && hostId == currentUid) ||
        data['isHost'] == true;

    String? resolvedHostName = data['hostName']?.toString() ?? data['hostDisplayName']?.toString();
    String? resolvedHostUsername = data['hostUsername']?.toString();
    String? resolvedHostPhoto = data['hostPhotoUrl']?.toString();
    if (parsedPlayers != null && parsedPlayers.isNotEmpty) {
      final hostPlayer = parsedPlayers.where((p) => p.isHost || p.id == hostId).toList();
      if (hostPlayer.isNotEmpty) {
        resolvedHostName ??= hostPlayer.first.name;
        resolvedHostPhoto ??= hostPlayer.first.avatarUrl;
      }
    }

    final String title = (data['title'] ?? 'Sports Activity').toString();
    final String? venueName = data['venueName']?.toString() ?? data['venue_name']?.toString();
    final String city = (data['city'] ?? 'Bhavnagar').toString();
    final String iconAsset =
        (data['iconAsset'] as String?) ?? getIconForCategory(category);
    final String subtitle = (data['subtitle']?.toString().isNotEmpty == true)
        ? data['subtitle'].toString()
        : '${venueName ?? city} · $city';

    return ActivityModel(
      id: (idOverride ?? data['id'] ?? '').toString(),
      title: title,
      subtitle: subtitle,
      iconAsset: iconAsset,
      sportCategory: category,
      skillLevel: skill,
      joinedPlayers:
          (data['joinedPlayers'] ?? data['joined_players'] as num?)?.toInt() ?? 1,
      totalPlayers:
          (data['totalPlayers'] ?? data['total_players'] as num?)?.toInt() ?? 8,
      pricePerPerson:
          (data['pricePerPerson'] ?? data['price_per_person'] as num?)?.toInt() ?? 0,
      note: (data['note'] ?? data['description'] ?? 'No equipment needed').toString(),
      date: date,
      isHost: derivedHost,
      hostId: hostId.isNotEmpty ? hostId : null,
      hostName: resolvedHostName ?? 'Host',
      hostUsername: resolvedHostUsername ?? '',
      hostPhotoUrl: resolvedHostPhoto,
      venueId: (data['venueId'] ?? data['venue_id'])?.toString(),
      venueName: venueName,
      venueLocation:
          (data['venueLocation'] ?? data['venue_location'] ?? venueName ?? city).toString(),
      venueConfirmed: data['venueConfirmed'] == null
          ? true
          : (data['venueConfirmed'] == true || data['venueConfirmed'] == 1),
      players: parsedPlayers,
      participantIds: participantIds,
      pendingRequests: parsedRequests,
      membershipStatus: parsedMembership,
      isInviteOnly: data['isInviteOnly'] == null
          ? true
          : (data['isInviteOnly'] == true || data['is_invite_only'] == 1),
      city: city,
      latitude: (data['latitude'] as num?)?.toDouble(),
      longitude: (data['longitude'] as num?)?.toDouble(),
      distanceKm: (data['distanceKm'] as num?)?.toDouble(),
      equipment: (data['equipment'] ?? 'None').toString(),
      durationMinutes:
          (data['durationMinutes'] ?? data['duration_minutes'] as num?)?.toInt() ?? 60,
      status: (data['status'] ?? 'scheduled').toString(),
      coHostIds: data['coHostIds'] is List
          ? (data['coHostIds'] as List).map((e) => e.toString()).toList()
          : const [],
      allowWaitlist: data['allowWaitlist'] == true || data['allow_waitlist'] == 1,
      isPrivate: data['isPrivate'] == true || data['is_private'] == 1,
      linkedBookingId: (data['linkedBookingId'] ?? data['linked_booking_id'])?.toString(),
      shareUrl: () {
        final raw = (data['shareUrl'] ?? data['share_url'])?.toString().trim();
        return (raw != null && raw.isNotEmpty) ? raw : null;
      }(),
    );
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = {
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'iconAsset': iconAsset,
      'sportCategory': sportCategory.name,
      'skillLevel': skillLevel.label,
      'joinedPlayers': joinedPlayers,
      'totalPlayers': totalPlayers,
      'pricePerPerson': pricePerPerson,
      'note': note,
      'hostId': hostId,
      'hostName': hostName,
      'hostUsername': hostUsername,
      'hostPhotoUrl': hostPhotoUrl,
      if (venueId != null && venueId!.isNotEmpty) 'venueId': venueId,
      'venueName': venueName,
      'venueLocation': venueLocation,
      'venueConfirmed': venueConfirmed,
      'participantIds': participantIds ?? (hostId != null && hostId!.isNotEmpty ? [hostId!] : []),
      'isInviteOnly': isInviteOnly,
      'city': city,
      'latitude': latitude,
      'longitude': longitude,
      'equipment': equipment,
      'durationMinutes': durationMinutes,
      'status': status,
      'coHostIds': coHostIds,
      'allowWaitlist': allowWaitlist,
      'isPrivate': isPrivate,
      if (linkedBookingId != null && linkedBookingId!.isNotEmpty)
        'linkedBookingId': linkedBookingId,
      if (shareUrl != null && shareUrl!.isNotEmpty) 'shareUrl': shareUrl,
    };

    if (date != null) {
      data['startTimestampMs'] = date!.millisecondsSinceEpoch;
    }
    return data;
  }

  Map<String, dynamic> toFirestore() => toJson();

  ActivityModel copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? iconAsset,
    SportCategory? sportCategory,
    SkillLevel? skillLevel,
    int? joinedPlayers,
    int? totalPlayers,
    int? pricePerPerson,
    String? note,
    DateTime? date,
    bool? isHost,
    String? hostId,
    String? hostName,
    String? hostUsername,
    String? hostPhotoUrl,
    String? venueId,
    String? venueName,
    String? venueLocation,
    bool? venueConfirmed,
    List<PlayerModel>? players,
    List<String>? participantIds,
    List<ActivityRequestModel>? pendingRequests,
    ActivityMembershipStatus? membershipStatus,
    bool? isInviteOnly,
    String? city,
    double? latitude,
    double? longitude,
    double? distanceKm,
    String? equipment,
    int? durationMinutes,
    String? status,
    List<String>? coHostIds,
    bool? allowWaitlist,
    bool? isPrivate,
    String? linkedBookingId,
    String? shareUrl,
  }) {
    return ActivityModel(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      iconAsset: iconAsset ?? this.iconAsset,
      sportCategory: sportCategory ?? this.sportCategory,
      skillLevel: skillLevel ?? this.skillLevel,
      joinedPlayers: joinedPlayers ?? this.joinedPlayers,
      totalPlayers: totalPlayers ?? this.totalPlayers,
      pricePerPerson: pricePerPerson ?? this.pricePerPerson,
      note: note ?? this.note,
      date: date ?? this.date,
      isHost: isHost ?? this.isHost,
      hostId: hostId ?? this.hostId,
      hostName: hostName ?? this.hostName,
      hostUsername: hostUsername ?? this.hostUsername,
      hostPhotoUrl: hostPhotoUrl ?? this.hostPhotoUrl,
      venueId: venueId ?? this.venueId,
      venueName: venueName ?? this.venueName,
      venueLocation: venueLocation ?? this.venueLocation,
      venueConfirmed: venueConfirmed ?? this.venueConfirmed,
      players: players ?? this.players,
      participantIds: participantIds ?? this.participantIds,
      pendingRequests: pendingRequests ?? this.pendingRequests,
      membershipStatus: membershipStatus ?? this.membershipStatus,
      isInviteOnly: isInviteOnly ?? this.isInviteOnly,
      city: city ?? this.city,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      distanceKm: distanceKm ?? this.distanceKm,
      equipment: equipment ?? this.equipment,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      status: status ?? this.status,
      coHostIds: coHostIds ?? this.coHostIds,
      allowWaitlist: allowWaitlist ?? this.allowWaitlist,
      isPrivate: isPrivate ?? this.isPrivate,
      linkedBookingId: linkedBookingId ?? this.linkedBookingId,
      shareUrl: shareUrl ?? this.shareUrl,
    );
  }
}

class PlayerModel {
  final String id;
  final String name;
  final String role; // 'HOST', 'CO_HOST', or 'MEMBER'
  final String skill; // 'Intermediate', 'Advanced', 'Beginner'
  final String? avatarAsset;
  final String? avatarUrl;
  final Color avatarBgColor;
  final bool isHost;
  final String? subtitle;
  final bool isInvited;

  const PlayerModel({
    required this.id,
    required this.name,
    this.role = 'MEMBER',
    this.skill = 'Intermediate',
    this.avatarAsset,
    this.avatarUrl,
    this.avatarBgColor = const Color(0xFF0D47A1),
    this.isHost = false,
    this.subtitle,
    this.isInvited = false,
  });

  factory PlayerModel.fromJson(Map<String, dynamic> data, [String? fallbackId]) {
    final role = (data['role'] ?? 'MEMBER').toString();
    final isHostFlag = data['isHost'] == true || data['is_host'] == 1 || role == 'HOST';
    final username = data['username']?.toString();
    return PlayerModel(
      id: (data['userId'] ?? data['user_id'] ?? data['id'] ?? fallbackId ?? '').toString(),
      name: (data['name'] ?? 'Player').toString(),
      role: role,
      skill: (data['skillLabel'] ?? data['skill'] ?? 'Intermediate').toString(),
      avatarUrl: (data['photoUrl'] ?? data['avatarUrl'])?.toString(),
      isHost: isHostFlag,
      subtitle: data['subtitle']?.toString() ??
          (username != null && username.isNotEmpty ? '@$username' : null),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userId': id,
      'name': name,
      'role': role,
      'skillLabel': skill,
      'photoUrl': avatarUrl,
      'isHost': isHost,
      'subtitle': subtitle,
    };
  }

  Map<String, dynamic> toFirestore() => toJson();

  PlayerModel copyWith({
    String? id,
    String? name,
    String? role,
    String? skill,
    String? avatarAsset,
    String? avatarUrl,
    Color? avatarBgColor,
    bool? isHost,
    String? subtitle,
    bool? isInvited,
  }) {
    return PlayerModel(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      skill: skill ?? this.skill,
      avatarAsset: avatarAsset ?? this.avatarAsset,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      avatarBgColor: avatarBgColor ?? this.avatarBgColor,
      isHost: isHost ?? this.isHost,
      subtitle: subtitle ?? this.subtitle,
      isInvited: isInvited ?? this.isInvited,
    );
  }
}

class DateItemModel {
  final String dayName;
  final String dayNumber;
  final DateTime date;
  final bool isSelected;

  const DateItemModel({
    required this.dayName,
    required this.dayNumber,
    required this.date,
    this.isSelected = false,
  });

  DateItemModel copyWith({
    String? dayName,
    String? dayNumber,
    DateTime? date,
    bool? isSelected,
  }) {
    return DateItemModel(
      dayName: dayName ?? this.dayName,
      dayNumber: dayNumber ?? this.dayNumber,
      date: date ?? this.date,
      isSelected: isSelected ?? this.isSelected,
    );
  }
}

class FilterChipModel {
  final String id;
  final String label;
  final IconData icon;
  final bool isSelected;

  const FilterChipModel({
    required this.id,
    required this.label,
    required this.icon,
    this.isSelected = false,
  });

  FilterChipModel copyWith({
    String? id,
    String? label,
    IconData? icon,
    bool? isSelected,
  }) {
    return FilterChipModel(
      id: id ?? this.id,
      label: label ?? this.label,
      icon: icon ?? this.icon,
      isSelected: isSelected ?? this.isSelected,
    );
  }
}
