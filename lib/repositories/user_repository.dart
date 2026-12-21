import 'package:flutter/foundation.dart';
import '../models/user_profile_model.dart';
import '../modules/catalog/controllers/catalog_controller.dart';
import '../modules/profile/services/profile_api_service.dart';

/// Module 2 REST-backed UserRepository replacing legacy Firestore & Firebase Storage calls.
class UserRepository {
  final ProfileApiService _apiService;

  UserRepository({ProfileApiService? apiService})
      : _apiService = apiService ?? ProfileApiService();

  Future<UserProfileModel?> getUserProfile(String uid) async {
    try {
      final user = await _apiService.getMe();
      return UserProfileModel(
        uid: user.id.isNotEmpty ? user.id : uid,
        firstName: user.firstName,
        lastName: user.lastName,
        username: user.username,
        normalizedUsername: user.username.trim().toLowerCase(),
        email: user.email,
        phoneNumber: user.phoneNumber,
        photoUrl: user.photoUrl,
        selectedCity: user.selectedCity,
        selectedState: user.selectedState,
        areaLocality: user.areaLocality,
        streetAddress: user.streetAddress,
        pincode: user.pincode,
        landmark: user.landmark,
        locationSummary: user.locationSummary,
        latitude: user.latitude,
        longitude: user.longitude,
        gender: user.gender,
        interests: user.interests,
        authProvider: user.authProvider,
        isProfileComplete: user.isProfileComplete,
        createdAt: user.createdAt,
      );
    } catch (e) {
      debugPrint('[UserRepository] getUserProfile error: $e');
      return null;
    }
  }

  Future<bool> saveUserProfile(UserProfileModel profile) async {
    try {
      await _apiService.updateMe({
        if (profile.firstName.isNotEmpty) 'firstName': profile.firstName,
        'lastName': profile.lastName,
        if (profile.username.isNotEmpty) 'username': profile.username,
        if (profile.photoUrl != null && profile.photoUrl!.isNotEmpty)
          'photoUrl': profile.photoUrl,
        if (profile.phoneNumber.isNotEmpty) 'phoneNumber': profile.phoneNumber,
        if (profile.gender != null) 'gender': profile.gender,
        if (profile.selectedCity.isNotEmpty) 'selectedCity': profile.selectedCity,
        if (profile.selectedState.isNotEmpty) 'selectedState': profile.selectedState,
        if (profile.areaLocality.isNotEmpty) 'areaLocality': profile.areaLocality,
        if (profile.streetAddress.isNotEmpty)
          'streetAddress': profile.streetAddress,
        if (profile.pincode.isNotEmpty) 'pincode': profile.pincode,
        if (profile.landmark.isNotEmpty) 'landmark': profile.landmark,
        if (profile.locationSummary.isNotEmpty)
          'locationSummary': profile.locationSummary,
        if (profile.latitude != null) 'latitude': profile.latitude,
        if (profile.longitude != null) 'longitude': profile.longitude,
        'interests': CatalogController.instance.resolveInterestSlugs(profile.interests),
        'isProfileComplete': profile.isProfileComplete,
      });
      return true;
    } catch (e) {
      debugPrint('[UserRepository] saveUserProfile error: $e');
      return false;
    }
  }

  /// Upload user's local profile photo via `POST /api/media/upload` (`purpose: 'profile_photo'`).
  Future<String?> uploadProfilePhoto({
    required String uid,
    required String filePath,
  }) async {
    try {
      return await _apiService.uploadProfilePhoto(filePath);
    } catch (e) {
      debugPrint('[UserRepository] uploadProfilePhoto error: $e');
      return null;
    }
  }

  Future<bool> deleteUserAccountData({
    required String uid,
    String? username,
  }) async {
    try {
      await _apiService.deleteMe();
      return true;
    } catch (e) {
      debugPrint('[UserRepository] deleteUserAccountData error: $e');
      return false;
    }
  }

  Future<bool> updateProfileData(String uid, Map<String, dynamic> data) async {
    try {
      await _apiService.updateMe(data);
      return true;
    } catch (e) {
      debugPrint('[UserRepository] updateProfileData error: $e');
      return false;
    }
  }

  Stream<UserProfileModel?> streamUserProfile(String uid) async* {
    yield await getUserProfile(uid);
  }
}
