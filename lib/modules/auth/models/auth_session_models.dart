/// Backend user payload returned by `/api/auth/*` and `/api/users/me`.
class AuthUserModel {
  final String id;
  final String email;
  final String phoneNumber;
  final String authProvider;
  final String role;
  final String firstName;
  final String lastName;
  final String username;
  final String? photoUrl;
  final String? gender;
  final String selectedState;
  final String selectedCity;
  final String areaLocality;
  final String streetAddress;
  final String pincode;
  final String landmark;
  final String locationSummary;
  final double? latitude;
  final double? longitude;
  final List<String> interests;
  final bool isProfileComplete;
  final DateTime? createdAt;

  const AuthUserModel({
    required this.id,
    this.email = '',
    this.phoneNumber = '',
    this.authProvider = 'whatsapp_otp',
    this.role = 'user',
    this.firstName = '',
    this.lastName = '',
    this.username = '',
    this.photoUrl,
    this.gender,
    this.selectedState = '',
    this.selectedCity = '',
    this.areaLocality = '',
    this.streetAddress = '',
    this.pincode = '',
    this.landmark = '',
    this.locationSummary = '',
    this.latitude,
    this.longitude,
    this.interests = const [],
    this.isProfileComplete = false,
    this.createdAt,
  });

  factory AuthUserModel.fromJson(Map<String, dynamic> json) {
    final rawInterests = json['interests'] ?? json['selectedInterests'];
    final List<String> parsedInterests = rawInterests is List
        ? rawInterests
            .map((e) {
              if (e is Map) {
                return (e['name'] ?? e['slug'] ?? e['id'] ?? '').toString();
              }
              return e.toString();
            })
            .where((s) => s.isNotEmpty)
            .toList()
        : const [];

    DateTime? parsedCreatedAt;
    final rawCreated = json['createdAt'] ?? json['created_at'];
    if (rawCreated is String) {
      parsedCreatedAt = DateTime.tryParse(rawCreated);
    } else if (rawCreated is int) {
      parsedCreatedAt = DateTime.fromMillisecondsSinceEpoch(rawCreated);
    }

    double? parseDouble(dynamic val) {
      if (val is num) return val.toDouble();
      if (val is String) return double.tryParse(val);
      return null;
    }

    return AuthUserModel(
      id: (json['id'] ?? json['uid'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phoneNumber: (json['phoneNumber'] ?? json['phone_number'] ?? json['phone'] ?? '').toString(),
      authProvider: (json['authProvider'] ?? json['auth_provider'] ?? 'whatsapp_otp').toString(),
      role: (json['role'] ?? 'user').toString(),
      firstName: (json['firstName'] ?? json['first_name'] ?? '').toString(),
      lastName: (json['lastName'] ?? json['last_name'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      photoUrl: (json['photoUrl'] ?? json['photo_url'])?.toString(),
      gender: json['gender']?.toString(),
      selectedState: (json['selectedState'] ?? json['selected_state'] ?? '').toString(),
      selectedCity: (json['selectedCity'] ?? json['selected_city'] ?? '').toString(),
      areaLocality: (json['areaLocality'] ?? json['area_locality'] ?? '').toString(),
      streetAddress: (json['streetAddress'] ?? json['street_address'] ?? '').toString(),
      pincode: (json['pincode'] ?? '').toString(),
      landmark: (json['landmark'] ?? '').toString(),
      locationSummary: (json['locationSummary'] ?? json['location_summary'] ?? '').toString(),
      latitude: parseDouble(json['latitude']),
      longitude: parseDouble(json['longitude']),
      interests: parsedInterests,
      isProfileComplete: json['isProfileComplete'] == true || json['is_profile_complete'] == 1,
      createdAt: parsedCreatedAt,
    );
  }
}

/// Session result returned by WhatsApp OTP, Email OTP, and Google auth verification endpoints.
class AuthSessionResponse {
  final String accessToken;
  final String refreshToken;
  final bool isNewUser;
  final AuthUserModel user;

  const AuthSessionResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.isNewUser,
    required this.user,
  });

  factory AuthSessionResponse.fromJson(Map<String, dynamic> json) {
    final userMap = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : <String, dynamic>{};
    return AuthSessionResponse(
      accessToken: (json['accessToken'] ?? '').toString(),
      refreshToken: (json['refreshToken'] ?? '').toString(),
      isNewUser: json['isNewUser'] == true,
      user: AuthUserModel.fromJson(userMap),
    );
  }
}
