import '../models/activity_model.dart';

class ActivityConflictInfo {
  final String activityId;
  final String title;
  final DateTime? startTime;
  final DateTime? endTime;
  final String? venueName;
  final String reason; // 'joined', 'host', 'pending_request'

  const ActivityConflictInfo({
    required this.activityId,
    required this.title,
    this.startTime,
    this.endTime,
    this.venueName,
    this.reason = 'joined',
  });
}

class ActivityScheduleValidator {
  ActivityScheduleValidator._();

  static const int defaultTravelBufferMinutes = 0;

  static bool isTerminalStatus(String status) {
    final normalized = status.trim().toLowerCase();
    return normalized == 'cancelled' ||
        normalized == 'canceled' ||
        normalized == 'completed' ||
        normalized == 'expired' ||
        normalized == 'deleted';
  }

  static bool isExcludedParticipationStatus(String? status) {
    if (status == null) return false;
    final normalized = status.trim().toLowerCase();
    return normalized == 'rejected' ||
        normalized == 'declined' ||
        normalized == 'withdrawn' ||
        normalized == 'cancelled' ||
        normalized == 'canceled' ||
        normalized == 'left' ||
        normalized == 'removed';
  }

  /// Resolves the start and end DateTimes in UTC epoch comparison, handling durations & midnight rollover.
  static ({DateTime? start, DateTime? end}) resolveInterval(ActivityModel activity) {
    final start = activity.date;
    if (start == null) return (start: null, end: null);
    final durationMins = activity.durationMinutes > 0 ? activity.durationMinutes : 60;
    final end = start.add(Duration(minutes: durationMins));
    return (start: start, end: end);
  }

  /// Canonical interval overlap check:
  /// When [travelBufferMinutes] == 0: `newStart < existingEnd && existingStart < newEnd`
  /// (Back-to-back activities where `newStart == existingEnd` do NOT overlap and are allowed.)
  static bool doIntervalsOverlap({
    required DateTime startA,
    required DateTime endA,
    required DateTime startB,
    required DateTime endB,
    int travelBufferMinutes = defaultTravelBufferMinutes,
  }) {
    final aStartMs = startA.millisecondsSinceEpoch;
    final aEndMs = endA.millisecondsSinceEpoch;
    final bStartMs = startB.millisecondsSinceEpoch;
    final bEndMs = endB.millisecondsSinceEpoch;
    final bufMs = travelBufferMinutes > 0 ? travelBufferMinutes * 60 * 1000 : 0;

    if (bufMs <= 0) {
      return aStartMs < bEndMs && bStartMs < aEndMs;
    }
    return (aStartMs - bufMs) < bEndMs && (bStartMs - bufMs) < aEndMs;
  }

  /// Finds any conflicting active activity from the user's confirmed, hosted, or pending activities.
  static ActivityConflictInfo? findConflictingActivity({
    required ActivityModel targetActivity,
    required List<ActivityModel> userActivities,
    List<ActivityModel> pendingRequestActivities = const [],
    bool countPendingRequests = true,
    int travelBufferMinutes = defaultTravelBufferMinutes,
    DateTime? now,
  }) {
    final targetInterval = resolveInterval(targetActivity);
    if (targetInterval.start == null || targetInterval.end == null) {
      return null;
    }

    final checkTime = now ?? DateTime.now();

    ActivityConflictInfo? scanList(List<ActivityModel> items, String reason) {
      for (final existing in items) {
        if (existing.id == targetActivity.id) continue;
        if (isTerminalStatus(existing.status)) continue;

        final existingInterval = resolveInterval(existing);
        if (existingInterval.start == null || existingInterval.end == null) continue;
        if (!existingInterval.end!.isAfter(checkTime)) continue;

        if (doIntervalsOverlap(
          startA: targetInterval.start!,
          endA: targetInterval.end!,
          startB: existingInterval.start!,
          endB: existingInterval.end!,
          travelBufferMinutes: travelBufferMinutes,
        )) {
          return ActivityConflictInfo(
            activityId: existing.id,
            title: existing.title,
            startTime: existingInterval.start,
            endTime: existingInterval.end,
            venueName: existing.venueName,
            reason: reason,
          );
        }
      }
      return null;
    }

    final confirmedConflict = scanList(userActivities, 'joined');
    if (confirmedConflict != null) return confirmedConflict;

    if (countPendingRequests && pendingRequestActivities.isNotEmpty) {
      return scanList(pendingRequestActivities, 'pending_request');
    }

    return null;
  }
}
