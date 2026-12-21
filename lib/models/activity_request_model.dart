class ActivityRequestModel {
  final String uid;
  final String activityId;
  final String status; // 'pending', 'accepted', 'rejected', 'cancelled'
  final String userName;
  final String userUsername;
  final String? userPhotoUrl;
  final bool viaShareLink;
  final DateTime? requestedAt;

  const ActivityRequestModel({
    required this.uid,
    required this.activityId,
    this.status = 'pending',
    required this.userName,
    required this.userUsername,
    this.userPhotoUrl,
    this.viaShareLink = false,
    this.requestedAt,
  });

  factory ActivityRequestModel.fromJson(
    Map<String, dynamic> data, {
    String? fallbackUid,
    String? fallbackActivityId,
  }) {
    DateTime? dt;
    final ts = data['requestedAt'] ?? data['requested_at'];
    if (ts is DateTime) {
      dt = ts;
    } else if (ts is int) {
      dt = DateTime.fromMillisecondsSinceEpoch(ts);
    } else if (ts is String) {
      dt = DateTime.tryParse(ts);
    }

    return ActivityRequestModel(
      uid: (data['userId'] ?? data['user_id'] ?? data['uid'] ?? fallbackUid ?? '').toString(),
      activityId: (data['activityId'] ?? data['activity_id'] ?? fallbackActivityId ?? '').toString(),
      status: (data['status'] ?? 'pending').toString(),
      userName: (data['name'] ?? data['userName'] ?? 'Player').toString(),
      userUsername: (data['username'] ?? data['userUsername'] ?? '').toString(),
      userPhotoUrl: (data['photoUrl'] ?? data['userPhotoUrl'])?.toString(),
      viaShareLink: data['viaShareLink'] == true || data['via_share_link'] == 1,
      requestedAt: dt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userId': uid,
      'activityId': activityId,
      'status': status,
      'name': userName,
      'username': userUsername,
      'photoUrl': userPhotoUrl,
      'viaShareLink': viaShareLink,
      if (requestedAt != null) 'requestedAt': requestedAt!.toIso8601String(),
    };
  }

  Map<String, dynamic> toFirestore() => toJson();
}
