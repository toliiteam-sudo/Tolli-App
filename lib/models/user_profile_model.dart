import 'package:cloud_firestore/cloud_firestore.dart';

class UserProfileModel {
  final String uid;
  final String firstName;
  final String lastName;
  final String username;
  final String normalizedUsername;
  final String email;
  final String phoneNumber;
  final String? photoUrl;
  final String selectedCity;
  final String selectedState;
  final String areaLocality;
  final String streetAddress;
  final String pincode;
  final String landmark;
  final String locationSummary;
  final double? latitude;
  final double? longitude;
  final String? gender;
  final List<String> interests;
  final String authProvider;
  final bool isProfileComplete;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const UserProfileModel({
    required this.uid,
    this.firstName = '',
    this.lastName = '',
    this.username = '',
    this.normalizedUsername = '',
    this.email = '',
    this.phoneNumber = '',
    this.photoUrl,
    this.selectedCity = '',
    this.selectedState = '',
    this.areaLocality = '',
    this.streetAddress = '',
    this.pincode = '',
    this.landmark = '',
    this.locationSummary = '',
    this.latitude,
    this.longitude,
    this.gender,
    this.interests = const [],
    this.authProvider = 'email_otp',
    this.isProfileComplete = false,
    this.createdAt,
    this.updatedAt,
  });

  String get displayName {
    final full = '$firstName $lastName'.trim();
    if (full.isNotEmpty) return full;
    if (username.isNotEmpty) return username;
    if (email.contains('@')) return email.split('@').first;
    return 'User';
  }

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'uid': uid,
      'firstName': firstName,
      'lastName': lastName,
      'username': username,
      'normalizedUsername': normalizedUsername.isNotEmpty
          ? normalizedUsername
          : username.trim().toLowerCase(),
      'email': email,
      'phoneNumber': phoneNumber,
      'photoUrl': photoUrl,
      'selectedCity': selectedCity,
      'selectedState': selectedState,
      'areaLocality': areaLocality,
      'streetAddress': streetAddress,
      'pincode': pincode,
      'landmark': landmark,
      'locationSummary': locationSummary,
      'latitude': latitude,
      'longitude': longitude,
      'gender': gender,
      'interests': interests,
      'authProvider': authProvider,
      'isProfileComplete': isProfileComplete,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (createdAt != null) {
      map['createdAt'] = Timestamp.fromDate(createdAt!);
    } else {
      map['createdAt'] = FieldValue.serverTimestamp();
    }
    return map;
  }

  factory UserProfileModel.fromMap(Map<String, dynamic> map, String docId) {
    DateTime? parseTimestamp(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is DateTime) return val;
      return null;
    }

    return UserProfileModel(
      uid: docId,
      firstName: map['firstName'] as String? ?? '',
      lastName: map['lastName'] as String? ?? '',
      username: map['username'] as String? ?? '',
      normalizedUsername: map['normalizedUsername'] as String? ??
          (map['username'] as String? ?? '').trim().toLowerCase(),
      email: map['email'] as String? ?? '',
      phoneNumber: map['phoneNumber'] as String? ?? '',
      photoUrl: map['photoUrl'] as String?,
      selectedCity: map['selectedCity'] as String? ?? '',
      selectedState: map['selectedState'] as String? ?? '',
      areaLocality: map['areaLocality'] as String? ?? '',
      streetAddress: map['streetAddress'] as String? ?? '',
      pincode: map['pincode'] as String? ?? '',
      landmark: map['landmark'] as String? ?? '',
      locationSummary: map['locationSummary'] as String? ?? '',
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      gender: map['gender'] as String?,
      interests: map['interests'] != null
          ? List<String>.from(map['interests'] as List)
          : const [],
      authProvider: map['authProvider'] as String? ?? 'email_otp',
      isProfileComplete: map['isProfileComplete'] as bool? ?? false,
      createdAt: parseTimestamp(map['createdAt']),
      updatedAt: parseTimestamp(map['updatedAt']),
    );
  }

  factory UserProfileModel.fromSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return UserProfileModel.fromMap(data, doc.id);
  }

  UserProfileModel copyWith({
    String? uid,
    String? firstName,
    String? lastName,
    String? username,
    String? normalizedUsername,
    String? email,
    String? phoneNumber,
    String? photoUrl,
    String? selectedCity,
    String? selectedState,
    String? areaLocality,
    String? streetAddress,
    String? pincode,
    String? landmark,
    String? locationSummary,
    double? latitude,
    double? longitude,
    String? gender,
    List<String>? interests,
    String? authProvider,
    bool? isProfileComplete,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserProfileModel(
      uid: uid ?? this.uid,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      username: username ?? this.username,
      normalizedUsername: normalizedUsername ?? this.normalizedUsername,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      photoUrl: photoUrl ?? this.photoUrl,
      selectedCity: selectedCity ?? this.selectedCity,
      selectedState: selectedState ?? this.selectedState,
      areaLocality: areaLocality ?? this.areaLocality,
      streetAddress: streetAddress ?? this.streetAddress,
      pincode: pincode ?? this.pincode,
      landmark: landmark ?? this.landmark,
      locationSummary: locationSummary ?? this.locationSummary,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      gender: gender ?? this.gender,
      interests: interests ?? this.interests,
      authProvider: authProvider ?? this.authProvider,
      isProfileComplete: isProfileComplete ?? this.isProfileComplete,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
