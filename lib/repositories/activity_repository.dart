import 'dart:async';
import 'package:flutter/foundation.dart';
import '../controllers/auth_controller.dart';
import '../core/utils/runtime_env_stub.dart'
    if (dart.library.io) '../core/utils/runtime_env_io.dart';
import '../modules/activities/models/activity_models.dart';
import '../modules/activities/services/activities_api_service.dart';
import '../utils/activity_schedule_validator.dart';

/// Module 4 REST-backed ActivityRepository replacing legacy Firestore streams & writes.
class ActivityRepository {
  static final ActivityRepository _instance = ActivityRepository._internal();
  factory ActivityRepository() => _instance;
  ActivityRepository._internal() : _api = ActivitiesApiService();

  ActivitiesApiService _api;
  final StreamController<void> _mutationController = StreamController<void>.broadcast();

  @visibleForTesting
  void configureForTest({ActivitiesApiService? apiService}) {
    if (apiService != null) _api = apiService;
  }

  void _notifyMutation() {
    if (!_mutationController.isClosed) {
      _mutationController.add(null);
    }
  }

  String _resolveUid([String? explicitUid]) {
    if (explicitUid != null && explicitUid.isNotEmpty) return explicitUid;
    return AuthController.instance.currentUserId ?? '';
  }

  /// Periodic + mutation-driven stream of explore activities from `GET /api/activities`.
  Stream<List<ActivityModel>> watchActivities({
    String? currentUid,
    String? city,
    String? sport,
    String? date,
    double? lat,
    double? lng,
    double? radiusKm,
    String? search,
    bool includeMine = true,
  }) {
    final effectiveUid = _resolveUid(currentUid);
    return _pollingStream(() async {
      final list = await _api.listExploreActivities(
        city: city,
        sport: sport,
        date: date,
        lat: lat,
        lng: lng,
        radiusKm: radiusKm,
        search: search,
        includeMine: includeMine,
        currentUid: effectiveUid,
      );
      return list.where((a) => !a.isExpired).toList();
    }, fallback: const <ActivityModel>[]);
  }

  /// Stream of upcoming hosted & joined activities from `GET /api/activities/mine`.
  Stream<List<ActivityModel>> watchUserUpcomingActivities(String uid) {
    if (uid.isEmpty) return Stream.value(const []);
    return _pollingStream(() async {
      final mine = await _api.listMyActivities(currentUid: uid);
      final combined = <String, ActivityModel>{};
      for (final a in [...mine.hosted, ...mine.upcomingJoined]) {
        if (!a.isExpired &&
            a.status != 'cancelled' &&
            a.status != 'completed' &&
            a.status != 'expired') {
          combined[a.id] = a;
        }
      }
      final list = combined.values.toList();
      list.sort((a, b) {
        final dtA = a.date ?? DateTime.fromMillisecondsSinceEpoch(0);
        final dtB = b.date ?? DateTime.fromMillisecondsSinceEpoch(0);
        return dtA.compareTo(dtB);
      });
      return list;
    }, fallback: const <ActivityModel>[]);
  }

  Stream<List<ActivityModel>> watchUserHostedActivities(String uid) {
    if (uid.isEmpty) return Stream.value(const []);
    return _pollingStream(() async {
      final mine = await _api.listMyActivities(currentUid: uid);
      return mine.hosted;
    }, fallback: const <ActivityModel>[]);
  }

  Stream<ActivityModel?> watchActivityDetail(String activityId, {String? currentUid}) {
    if (activityId.isEmpty) return Stream.value(null);
    final effectiveUid = _resolveUid(currentUid);
    return _pollingStream(
      () => _api.getActivityDetail(activityId, currentUid: effectiveUid),
      fallback: null,
      interval: const Duration(seconds: 20),
    );
  }

  Stream<List<PlayerModel>> watchActivityParticipants(String activityId) {
    if (activityId.isEmpty) return Stream.value(const []);
    return watchActivityDetail(activityId).map((a) => a?.players ?? const <PlayerModel>[]);
  }

  Stream<List<ActivityRequestModel>> watchActivityRequests(String activityId) {
    if (activityId.isEmpty) return Stream.value(const []);
    return watchActivityDetail(activityId)
        .map((a) => a?.pendingRequests ?? const <ActivityRequestModel>[]);
  }

  Stream<ActivityMembershipStatus> watchActivityMembershipStatus(
    String activityId,
    String uid,
  ) {
    if (activityId.isEmpty || uid.isEmpty) {
      return Stream.value(ActivityMembershipStatus.notJoined);
    }
    return watchActivityDetail(activityId, currentUid: uid).map((act) {
      if (act == null) return ActivityMembershipStatus.notJoined;
      if (act.membershipStatus != null) return act.membershipStatus!;
      if (act.hostId == uid || act.isHost) return ActivityMembershipStatus.host;
      if (act.participantIds?.contains(uid) == true) return ActivityMembershipStatus.joined;
      return ActivityMembershipStatus.notJoined;
    });
  }

  Future<ActivityModel?> getActivityById(String activityId, {String? currentUid}) async {
    try {
      return await _api.getActivityDetail(
        activityId,
        currentUid: _resolveUid(currentUid),
      );
    } catch (e) {
      debugPrint('[ActivityRepository] getActivityById error: $e');
      return null;
    }
  }

  Future<({List<ActivityModel> joinedAndHosted, List<ActivityModel> pendingRequests})>
      getMyJoinedAndPendingActivities(String uid) async {
    if (uid.isEmpty) {
      return (joinedAndHosted: <ActivityModel>[], pendingRequests: <ActivityModel>[]);
    }
    try {
      final mine = await _api.listMyActivities(currentUid: uid);
      return (
        joinedAndHosted: [...mine.hosted, ...mine.upcomingJoined],
        pendingRequests: mine.pendingRequests,
      );
    } catch (e) {
      debugPrint('[ActivityRepository] getMyJoinedAndPendingActivities error: $e');
      return (joinedAndHosted: <ActivityModel>[], pendingRequests: <ActivityModel>[]);
    }
  }

  Future<ActivityActionResult> joinActivityValidated({
    required ActivityModel activity,
    required String uid,
    required String userName,
    required String userUsername,
    String? userPhotoUrl,
    bool joinWaitlist = false,
    bool viaShareLink = false,
  }) async {
    if (uid.isEmpty || activity.id.isEmpty) {
      return const ActivityActionResult(
        success: false,
        code: 'INVALID_ARGS',
        message: 'Invalid user or activity ID.',
      );
    }
    final res = await _api.joinActivity(
      activityId: activity.id,
      viaShareLink: viaShareLink,
      optInWaitlist: joinWaitlist,
    );
    if (res.success) _notifyMutation();
    return res;
  }

  Future<ActivityActionResult> requestToJoinValidated({
    required ActivityModel activity,
    required String uid,
    required String userName,
    required String userUsername,
    String? userPhotoUrl,
    bool viaShareLink = false,
  }) async {
    if (uid.isEmpty || activity.id.isEmpty) {
      return const ActivityActionResult(
        success: false,
        code: 'INVALID_ARGS',
        message: 'Invalid user or activity ID.',
      );
    }
    final res = await _api.requestJoinActivity(
      activityId: activity.id,
      viaShareLink: viaShareLink,
    );
    if (res.success) _notifyMutation();
    return res;
  }

  Future<ActivityActionResult> leaveActivityValidated({
    required String activityId,
    required String uid,
    String? targetUid,
  }) async {
    final res = await _api.leaveActivity(
      activityId: activityId,
      targetUid: targetUid,
    );
    if (res.success) _notifyMutation();
    return res;
  }

  Future<bool> leaveActivity(String activityId, String uid) async {
    final res = await _api.leaveActivity(activityId: activityId);
    if (res.success) _notifyMutation();
    return res.success;
  }

  Future<String?> createActivity({
    required ActivityModel activity,
    required String hostUid,
    required String hostName,
    required String hostUsername,
    String? hostPhotoUrl,
    String? linkedBookingId,
  }) async {
    final created = await _api.createActivity(
      activity: activity.copyWith(hostId: hostUid),
      linkedBookingId: linkedBookingId ?? activity.linkedBookingId,
    );
    _notifyMutation();
    return created.id;
  }

  Future<bool> respondToJoinRequest({
    required String activityId,
    required ActivityRequestModel request,
    required bool accept,
  }) async {
    final res = await _api.respondToJoinRequest(
      activityId: activityId,
      targetUid: request.uid,
      accept: accept,
    );
    if (res.success) _notifyMutation();
    return res.success;
  }

  Future<bool> removeParticipant(String activityId, String playerId) async {
    final res = await _api.leaveActivity(
      activityId: activityId,
      targetUid: playerId,
    );
    if (res.success) _notifyMutation();
    return res.success;
  }

  Future<bool> deleteActivity(String activityId) async {
    try {
      final ok = await _api.cancelActivity(activityId);
      if (ok) _notifyMutation();
      return ok;
    } catch (e) {
      debugPrint('[ActivityRepository] deleteActivity error: $e');
      return false;
    }
  }

  Future<bool> updateActivity(
    ActivityModel activity, {
    ActivityModel? previousActivity,
  }) async {
    try {
      await _api.updateActivity(activity);
      _notifyMutation();
      return true;
    } catch (e) {
      debugPrint('[ActivityRepository] updateActivity error: $e');
      return false;
    }
  }

  Stream<T> _pollingStream<T>(
    Future<T> Function() loader, {
    required T fallback,
    Duration interval = const Duration(seconds: 30),
  }) {
    late StreamController<T> controller;
    StreamSubscription<void>? mutSub;
    Timer? timer;
    bool disposed = false;

    Future<void> emit() async {
      try {
        final data = await loader();
        if (!disposed && !controller.isClosed) {
          controller.add(data);
        }
      } catch (e) {
        debugPrint('[ActivityRepository] stream warning: $e');
        if (!disposed && !controller.isClosed) {
          controller.add(fallback);
        }
      }
    }

    controller = StreamController<T>(
      onListen: () {
        emit();
        mutSub = _mutationController.stream.listen((_) {
          if (!disposed) emit();
        });
        if (!isFlutterTestEnvironment) {
          timer = Timer.periodic(interval, (_) {
            if (!disposed) emit();
          });
        }
      },
      onCancel: () {
        disposed = true;
        mutSub?.cancel();
        timer?.cancel();
        if (!controller.isClosed) controller.close();
      },
    );

    return controller.stream;
  }

  /// Utility preserved for schedule conflict checks.
  static ActivityConflictInfo? findConflict({
    required ActivityModel targetActivity,
    required List<ActivityModel> userActivities,
  }) =>
      ActivityScheduleValidator.findConflictingActivity(
        targetActivity: targetActivity,
        userActivities: userActivities,
      );
}
