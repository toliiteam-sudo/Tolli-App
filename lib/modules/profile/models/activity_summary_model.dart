/// Single feed item inside `GET /api/users/me/activity-summary`.
class RecentActivityFeedItem {
  final String id;
  final String title;
  final String timeAgoLabel;
  final String category; // 'activity' | 'booking' | 'community'
  final String iconKey;
  final int createdAtMs;

  const RecentActivityFeedItem({
    required this.id,
    required this.title,
    required this.timeAgoLabel,
    required this.category,
    required this.iconKey,
    this.createdAtMs = 0,
  });

  factory RecentActivityFeedItem.fromJson(Map<String, dynamic> json) {
    return RecentActivityFeedItem(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      timeAgoLabel: (json['timeAgoLabel'] ?? '').toString(),
      category: (json['category'] ?? 'activity').toString(),
      iconKey: (json['iconKey'] ?? 'sports').toString(),
      createdAtMs: (json['createdAtMs'] is num)
          ? (json['createdAtMs'] as num).toInt()
          : 0,
    );
  }
}

/// Dynamic profile activity summary & fitness-combined Active Level returned by `/api/users/me/activity-summary`.
class ActivitySummaryModel {
  final String activeLevel; // 'Starter' | 'Rising' | 'Active' | 'Pro Athlete'
  final double progressFactor; // 0.0 .. 1.0
  final int gamesPlayedCount;
  final int gamesHostedCount;
  final int bookingsCount;
  final List<RecentActivityFeedItem> recentFeed;

  const ActivitySummaryModel({
    this.activeLevel = 'Starter',
    this.progressFactor = 0.0,
    this.gamesPlayedCount = 0,
    this.gamesHostedCount = 0,
    this.bookingsCount = 0,
    this.recentFeed = const [],
  });

  factory ActivitySummaryModel.fromJson(Map<String, dynamic> json) {
    final rawFeed = json['recentFeed'];
    final feed = rawFeed is List
        ? rawFeed
            .whereType<Map>()
            .map((m) => RecentActivityFeedItem.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : const <RecentActivityFeedItem>[];

    final rawProgress = json['progressFactor'];
    final double progress = rawProgress is num
        ? rawProgress.toDouble().clamp(0.0, 1.0)
        : 0.0;

    return ActivitySummaryModel(
      activeLevel: (json['activeLevel'] ?? 'Starter').toString(),
      progressFactor: progress,
      gamesPlayedCount: (json['gamesPlayedCount'] is num)
          ? (json['gamesPlayedCount'] as num).toInt()
          : 0,
      gamesHostedCount: (json['gamesHostedCount'] is num)
          ? (json['gamesHostedCount'] as num).toInt()
          : 0,
      bookingsCount: (json['bookingsCount'] is num)
          ? (json['bookingsCount'] as num).toInt()
          : 0,
      recentFeed: feed,
    );
  }
}
