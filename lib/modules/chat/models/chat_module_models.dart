import 'package:flutter/material.dart';
import '../../../models/activity_model.dart';
export '../../../models/chat_message_model.dart';

enum ChatFilterTab {
  activities,
  communities,
}

class ChatGroupItem {
  final String id;
  final String activityId;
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
  final ActivityModel? activity;

  const ChatGroupItem({
    required this.id,
    this.activityId = '',
    required this.title,
    required this.lastMessage,
    required this.time,
    this.unreadCount = 0,
    required this.icon,
    required this.iconColor,
    required this.iconBgColor,
    required this.avatarInitials,
    this.membersCount = '120+ members',
    this.description = 'Connect with local players, share match updates, and organize games in Bhavnagar!',
    this.isActivityGroup = false,
    this.isHostGroup = false,
    this.activity,
  });

  ChatGroupItem copyWith({
    String? lastMessage,
    String? time,
    int? unreadCount,
  }) {
    return ChatGroupItem(
      id: id,
      activityId: activityId,
      title: title,
      lastMessage: lastMessage ?? this.lastMessage,
      time: time ?? this.time,
      unreadCount: unreadCount ?? this.unreadCount,
      icon: icon,
      iconColor: iconColor,
      iconBgColor: iconBgColor,
      avatarInitials: avatarInitials,
      membersCount: membersCount,
      description: description,
      isActivityGroup: isActivityGroup,
      isHostGroup: isHostGroup,
      activity: activity,
    );
  }
}
