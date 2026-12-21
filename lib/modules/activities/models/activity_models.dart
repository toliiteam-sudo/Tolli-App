import '../../../models/activity_model.dart';

export '../../../models/activity_model.dart';
export '../../../models/activity_request_model.dart';

class ActivityActionResult {
  final bool success;
  final String code;
  final String message;
  final String? status; // 'joined', 'pending', 'waitlisted', 'accepted', 'rejected', 'left'
  final ActivityModel? activity;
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
    this.activity,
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

class MyActivitiesResponse {
  final List<ActivityModel> hosted;
  final List<ActivityModel> upcomingJoined;
  final List<ActivityModel> pendingRequests;

  const MyActivitiesResponse({
    this.hosted = const [],
    this.upcomingJoined = const [],
    this.pendingRequests = const [],
  });
}
