import '../modules/activities/models/activity_models.dart';
import '../modules/activities/services/activities_api_service.dart';

export '../modules/activities/models/activity_models.dart'
    show ActivityActionResult, PublicActivityFetchResult;

/// Backward-compatible service delegating all Activity REST & attribution calls
/// to [ActivitiesApiService] against `https://api.tolii.in`.
class ActivityBackendService {
  static const String baseUrl = 'https://api.tolii.in';
  static final ActivityBackendService _instance = ActivityBackendService._internal();
  factory ActivityBackendService() => _instance;
  ActivityBackendService._internal() : _api = ActivitiesApiService();

  ActivitiesApiService _api;

  void setApiServiceForTest(ActivitiesApiService api) {
    _api = api;
  }

  Future<PublicActivityFetchResult> fetchPublicActivity(String activityId) {
    return _api.fetchPublicActivity(activityId);
  }

  Future<ActivityActionResult> joinActivity({
    required String activityId,
    String userName = '',
    String userUsername = '',
    String? userPhotoUrl,
    bool joinWaitlist = false,
    bool paymentVerified = false,
    bool viaShareLink = false,
    int? travelBufferMinutes,
  }) {
    return _api.joinActivity(
      activityId: activityId,
      viaShareLink: viaShareLink,
      optInWaitlist: joinWaitlist,
    );
  }

  Future<ActivityActionResult> requestToJoinActivity({
    required String activityId,
    String userName = '',
    String userUsername = '',
    String? userPhotoUrl,
    bool viaShareLink = false,
    int? travelBufferMinutes,
  }) {
    return _api.requestJoinActivity(
      activityId: activityId,
      viaShareLink: viaShareLink,
    );
  }

  Future<ActivityActionResult> respondToJoinRequest({
    required String activityId,
    required String targetUid,
    required bool accept,
    String userName = '',
    String? userPhotoUrl,
  }) {
    return _api.respondToJoinRequest(
      activityId: activityId,
      targetUid: targetUid,
      accept: accept,
    );
  }

  Future<ActivityActionResult> leaveActivity({
    required String activityId,
    String? targetUid,
  }) {
    return _api.leaveActivity(
      activityId: activityId,
      targetUid: targetUid,
    );
  }

  Future<void> trackShareEvent({
    required String activityId,
    required String eventType,
    String? visitorId,
  }) {
    return _api.trackShareEvent(
      activityId: activityId,
      eventType: eventType,
      visitorId: visitorId,
    );
  }

  // Compatibility hooks preserved for Notification / Chat modules until Module 5:
  Future<bool> notifyActivityUpdated({
    required String activityId,
    required String activityTitle,
    required String summary,
    required List<String> recipientIds,
  }) async =>
      true;

  Future<bool> notifyActivityCancelled({
    required String activityId,
    required String activityTitle,
    required List<String> recipientIds,
  }) async =>
      true;

  Future<bool> notifyChatMessage({
    required String roomId,
    required bool isActivityGroup,
    required String roomTitle,
    required String senderName,
    String? senderPhotoUrl,
    required String messagePreview,
    String messageType = 'text',
    String? messageId,
    required List<String> recipientIds,
  }) async =>
      false;

  Future<bool> markNotificationReadRemote(String notificationId) async => true;
  Future<bool> markAllNotificationsReadRemote() async => true;
  Future<bool> clearAllNotificationsRemote() async => true;
}
