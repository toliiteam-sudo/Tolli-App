import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../models/activity_models.dart';

/// REST client for `/api/activities/*` and `/api/activities/:id/share-events` (Module 4).
class ActivitiesApiService {
  final ApiClient _client;

  ActivitiesApiService({ApiClient? client}) : _client = client ?? ApiClient.instance;

  Future<List<ActivityModel>> listExploreActivities({
    String? city,
    String? sport,
    String? date,
    double? lat,
    double? lng,
    double? radiusKm,
    String? search,
    bool includeMine = true,
    String? currentUid,
  }) async {
    final hasSession = await _client.tokenStorage.hasSession();
    final query = <String, dynamic>{
      'includeMine': includeMine ? 'true' : 'false',
      if (city != null && city.trim().isNotEmpty && city.trim().toLowerCase() != 'all')
        'city': city.trim(),
      if (sport != null && sport.trim().isNotEmpty && sport.trim().toLowerCase() != 'all')
        'sport': sport.trim(),
      if (date != null && date.trim().isNotEmpty) 'date': date.trim(),
      'lat': ?lat,
      'lng': ?lng,
      if (radiusKm != null && radiusKm > 0) 'radiusKm': radiusKm,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
    };

    final data = await _client.get(
      '/api/activities',
      query: query,
      requiresAuth: hasSession,
    );
    final raw = data['activities'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (m) => ActivityModel.fromJson(
            Map<String, dynamic>.from(m),
            currentUid: currentUid,
          ),
        )
        .toList();
  }

  Future<MyActivitiesResponse> listMyActivities({String? currentUid}) async {
    final data = await _client.get('/api/activities/mine', requiresAuth: true);

    List<ActivityModel> parseList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map(
            (m) => ActivityModel.fromJson(
              Map<String, dynamic>.from(m),
              currentUid: currentUid,
            ),
          )
          .toList();
    }

    return MyActivitiesResponse(
      hosted: parseList(data['hosted']),
      upcomingJoined: parseList(data['upcomingJoined']),
      pendingRequests: parseList(data['pendingRequests']),
    );
  }

  Future<ActivityModel?> getActivityDetail(
    String activityId, {
    String? currentUid,
  }) async {
    final hasSession = await _client.tokenStorage.hasSession();
    try {
      final data = await _client.get(
        '/api/activities/${Uri.encodeComponent(activityId)}',
        requiresAuth: hasSession,
      );
      final raw = data['activity'];
      if (raw is! Map) return null;
      return ActivityModel.fromJson(
        Map<String, dynamic>.from(raw),
        idOverride: activityId,
        currentUid: currentUid,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<ActivityModel> createActivity({
    required ActivityModel activity,
    String? linkedBookingId,
  }) async {
    final startMs = (activity.date ?? DateTime.now().add(const Duration(hours: 1)))
        .millisecondsSinceEpoch;
    final payload = <String, dynamic>{
      'title': activity.title,
      'subtitle': activity.subtitle,
      'sportCategory': activity.sportCategory.name,
      'skillLevel': activity.skillLevel.label,
      'totalPlayers': activity.totalPlayers,
      'pricePerPerson': activity.pricePerPerson,
      'note': activity.note,
      'equipment': activity.equipment,
      if (activity.venueId != null && activity.venueId!.isNotEmpty)
        'venueId': activity.venueId,
      if (activity.venueName != null && activity.venueName!.isNotEmpty)
        'venueName': activity.venueName,
      if (activity.venueLocation != null && activity.venueLocation!.isNotEmpty)
        'venueLocation': activity.venueLocation,
      'venueConfirmed': activity.venueConfirmed,
      'city': activity.city,
      if (activity.latitude != null) 'latitude': activity.latitude,
      if (activity.longitude != null) 'longitude': activity.longitude,
      'startTimestampMs': startMs,
      'durationMinutes': activity.durationMinutes,
      'isInviteOnly': activity.isInviteOnly,
      'allowWaitlist': activity.allowWaitlist,
      'isPrivate': activity.isPrivate,
      if (linkedBookingId != null && linkedBookingId.isNotEmpty)
        'linkedBookingId': linkedBookingId
      else if (activity.linkedBookingId != null && activity.linkedBookingId!.isNotEmpty)
        'linkedBookingId': activity.linkedBookingId,
    };

    final data = await _client.post(
      '/api/activities',
      requiresAuth: true,
      body: payload,
    );
    final raw = data['activity'];
    if (raw is! Map) {
      throw const ApiException(
        statusCode: 500,
        code: 'INVALID_RESPONSE',
        message: 'Server did not return created activity.',
      );
    }
    return ActivityModel.fromJson(
      Map<String, dynamic>.from(raw),
      currentUid: activity.hostId,
    );
  }

  Future<ActivityModel> updateActivity(ActivityModel activity) async {
    final payload = <String, dynamic>{
      'title': activity.title,
      'subtitle': activity.subtitle,
      'note': activity.note,
      'equipment': activity.equipment,
      if (activity.venueId != null) 'venueId': activity.venueId,
      if (activity.venueName != null) 'venueName': activity.venueName,
      if (activity.venueLocation != null) 'venueLocation': activity.venueLocation,
      'venueConfirmed': activity.venueConfirmed,
      'pricePerPerson': activity.pricePerPerson,
      'totalPlayers': activity.totalPlayers,
      'skillLevel': activity.skillLevel.label,
      if (activity.date != null) 'startTimestampMs': activity.date!.millisecondsSinceEpoch,
      'durationMinutes': activity.durationMinutes,
      'isInviteOnly': activity.isInviteOnly,
      'allowWaitlist': activity.allowWaitlist,
      'isPrivate': activity.isPrivate,
    };

    final data = await _client.patch(
      '/api/activities/${Uri.encodeComponent(activity.id)}',
      requiresAuth: true,
      body: payload,
    );
    final raw = data['activity'];
    return raw is Map
        ? ActivityModel.fromJson(
            Map<String, dynamic>.from(raw),
            idOverride: activity.id,
            currentUid: activity.hostId,
          )
        : activity;
  }

  Future<bool> cancelActivity(String activityId) async {
    final data = await _client.post(
      '/api/activities/${Uri.encodeComponent(activityId)}/cancel',
      requiresAuth: true,
      body: const {},
    );
    return data['success'] == true;
  }

  Future<ActivityActionResult> joinActivity({
    required String activityId,
    bool viaShareLink = false,
    bool optInWaitlist = false,
  }) async {
    try {
      final data = await _client.post(
        '/api/activities/${Uri.encodeComponent(activityId)}/join',
        requiresAuth: true,
        body: {
          'viaShareLink': viaShareLink,
          'optInWaitlist': optInWaitlist,
        },
      );
      final actMap = data['activity'] is Map
          ? Map<String, dynamic>.from(data['activity'] as Map)
          : null;
      final activity = actMap != null
          ? ActivityModel.fromJson(actMap, idOverride: activityId)
          : null;
      final waitlisted = data['waitlisted'] == true;

      return ActivityActionResult(
        success: true,
        code: waitlisted ? 'WAITLISTED' : 'JOINED',
        status: waitlisted ? 'waitlisted' : 'joined',
        message: waitlisted
            ? 'Added to the waitlist!'
            : 'Joined activity successfully!',
        activity: activity,
        chatSystemEventLogged: !waitlisted,
      );
    } on ApiException catch (e) {
      return ActivityActionResult(
        success: false,
        code: e.code,
        message: e.message,
        allowWaitlist: e.code == 'ACTIVITY_FULL',
        conflictingActivityId: e.details?['conflictingActivityId']?.toString(),
        conflictingActivityTitle: e.details?['conflictingActivityTitle']?.toString(),
      );
    } catch (_) {
      return const ActivityActionResult(
        success: false,
        code: 'NETWORK_ERROR',
        message: 'Could not reach server. Please check your connection.',
      );
    }
  }

  Future<ActivityActionResult> requestJoinActivity({
    required String activityId,
    bool viaShareLink = false,
  }) async {
    try {
      final data = await _client.post(
        '/api/activities/${Uri.encodeComponent(activityId)}/request-join',
        requiresAuth: true,
        body: {'viaShareLink': viaShareLink},
      );
      final actMap = data['activity'] is Map
          ? Map<String, dynamic>.from(data['activity'] as Map)
          : null;
      return ActivityActionResult(
        success: true,
        code: 'REQUESTED',
        status: (data['status'] as String?) ?? 'pending',
        message: 'Join request sent to host successfully!',
        activity: actMap != null
            ? ActivityModel.fromJson(actMap, idOverride: activityId)
            : null,
        notificationDispatched: true,
      );
    } on ApiException catch (e) {
      return ActivityActionResult(
        success: false,
        code: e.code,
        message: e.message,
        conflictingActivityId: e.details?['conflictingActivityId']?.toString(),
        conflictingActivityTitle: e.details?['conflictingActivityTitle']?.toString(),
      );
    } catch (_) {
      return const ActivityActionResult(
        success: false,
        code: 'NETWORK_ERROR',
        message: 'Could not reach server. Please check your connection.',
      );
    }
  }

  Future<ActivityActionResult> respondToJoinRequest({
    required String activityId,
    required String targetUid,
    required bool accept,
  }) async {
    try {
      final data = await _client.post(
        '/api/activities/${Uri.encodeComponent(activityId)}/respond-request',
        requiresAuth: true,
        body: {
          'targetUid': targetUid,
          'accept': accept,
        },
      );
      final actMap = data['activity'] is Map
          ? Map<String, dynamic>.from(data['activity'] as Map)
          : null;
      final accepted = data['accepted'] == true;
      return ActivityActionResult(
        success: true,
        code: accepted ? 'ACCEPTED' : 'REJECTED',
        status: accepted ? 'accepted' : 'rejected',
        message: accepted ? 'Join request approved.' : 'Join request declined.',
        activity: actMap != null
            ? ActivityModel.fromJson(actMap, idOverride: activityId)
            : null,
        chatSystemEventLogged: accepted,
        notificationDispatched: true,
      );
    } on ApiException catch (e) {
      return ActivityActionResult(
        success: false,
        code: e.code,
        message: e.message,
      );
    } catch (_) {
      return const ActivityActionResult(
        success: false,
        code: 'NETWORK_ERROR',
        message: 'Could not reach server. Please check your connection.',
      );
    }
  }

  Future<ActivityActionResult> leaveActivity({
    required String activityId,
    String? targetUid,
  }) async {
    try {
      final data = await _client.post(
        '/api/activities/${Uri.encodeComponent(activityId)}/leave',
        requiresAuth: true,
        body: {
          if (targetUid != null && targetUid.isNotEmpty) 'targetUid': targetUid,
        },
      );
      final actMap = data['activity'] is Map
          ? Map<String, dynamic>.from(data['activity'] as Map)
          : null;
      return ActivityActionResult(
        success: true,
        code: 'LEFT',
        status: 'left',
        message: targetUid != null ? 'Player removed.' : 'Left activity.',
        activity: actMap != null
            ? ActivityModel.fromJson(actMap, idOverride: activityId)
            : null,
        chatSystemEventLogged: data['wasParticipant'] == true,
      );
    } on ApiException catch (e) {
      return ActivityActionResult(
        success: false,
        code: e.code,
        message: e.message,
      );
    } catch (_) {
      return const ActivityActionResult(
        success: false,
        code: 'NETWORK_ERROR',
        message: 'Could not reach server. Please check your connection.',
      );
    }
  }

  Future<PublicActivityFetchResult> fetchPublicActivity(String activityId) async {
    try {
      final data = await _client.get(
        '/api/activities/${Uri.encodeComponent(activityId)}/public',
        requiresAuth: false,
      );
      final state = (data['availabilityState'] as String?) ?? 'NOT_FOUND';
      final actMap = data['activity'] is Map
          ? Map<String, dynamic>.from(data['activity'] as Map)
          : null;
      final isRestricted = state == 'PRIVATE_RESTRICTED';

      return PublicActivityFetchResult(
        found: state != 'NOT_FOUND' && actMap != null,
        restricted: isRestricted,
        availabilityState: state,
        message: isRestricted
            ? 'This is a private activity.'
            : (data['message'] as String?),
        activity: actMap != null && !isRestricted
            ? ActivityModel.fromJson(actMap, idOverride: activityId)
            : null,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) {
        return PublicActivityFetchResult(
          found: false,
          availabilityState: 'NOT_FOUND',
          message: e.message,
        );
      }
      return PublicActivityFetchResult(
        found: false,
        availabilityState: 'ERROR',
        message: e.message,
      );
    } catch (_) {
      return const PublicActivityFetchResult(
        found: false,
        availabilityState: 'NETWORK_ERROR',
        message: 'Could not reach server. Please check your internet connection.',
      );
    }
  }

  Future<void> trackShareEvent({
    required String activityId,
    required String eventType,
    String? visitorId,
  }) async {
    final hasSession = await _client.tokenStorage.hasSession();
    try {
      await _client.post(
        '/api/activities/${Uri.encodeComponent(activityId)}/share-events',
        requiresAuth: hasSession,
        body: {
          'eventType': eventType,
          if (visitorId != null && visitorId.isNotEmpty) 'visitorId': visitorId,
        },
      );
    } catch (_) {}
  }
}
