import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import '../models/user_profile_model.dart';
import '../services/firestore_service.dart';

class UserRepository {
  final FirestoreService _firestoreService = FirestoreService.instance;

  Future<UserProfileModel?> getUserProfile(String uid) async {
    try {
      final doc = await _firestoreService.usersCollection.doc(uid).get();
      if (doc.exists && doc.data() != null) {
        return UserProfileModel.fromSnapshot(doc);
      }
    } catch (e) {
      debugPrint('Error fetching user profile from Firestore for uid $uid: $e');
    }
    return null;
  }

  Future<bool> saveUserProfile(UserProfileModel profile) async {
    try {
      final data = profile.toMap();
      if (profile.createdAt == null) {
        final existing = await _firestoreService.usersCollection.doc(profile.uid).get();
        if (existing.exists && existing.data()?['createdAt'] != null) {
          data.remove('createdAt');
        }
      }
      await _firestoreService.usersCollection
          .doc(profile.uid)
          .set(data, SetOptions(merge: true));
      return true;
    } catch (e) {
      debugPrint('Error saving user profile to Firestore for uid ${profile.uid}: $e');
      return false;
    }
  }

  /// Upload user's local profile photo to Firebase Storage and return its download URL
  Future<String?> uploadProfilePhoto({
    required String uid,
    required String filePath,
  }) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final ref = FirebaseStorage.instance
          .ref()
          .child('profile_photos')
          .child('$uid.jpg');
      final task = await ref.putData(
        bytes,
        SettableMetadata(contentType: 'image/jpeg'),
      );
      return await task.ref.getDownloadURL();
    } catch (e) {
      debugPrint('Error uploading profile photo for uid $uid: $e');
      return null;
    }
  }

  /// Delete user profile doc and owned username handle from Firestore
  Future<bool> deleteUserAccountData({
    required String uid,
    String? username,
  }) async {
    try {
      final batch = _firestoreService.db.batch();
      batch.delete(_firestoreService.usersCollection.doc(uid));
      if (username != null && username.trim().isNotEmpty) {
        final norm = username.trim().toLowerCase();
        final unameDoc = await _firestoreService.usernamesCollection.doc(norm).get();
        if (unameDoc.exists && unameDoc.data()?['uid'] == uid) {
          batch.delete(_firestoreService.usernamesCollection.doc(norm));
        }
      }
      await batch.commit();
      return true;
    } catch (e) {
      debugPrint('Error deleting Firestore account data for uid $uid: $e');
      return false;
    }
  }

  Future<bool> updateProfileData(String uid, Map<String, dynamic> data) async {
    try {
      final updateData = Map<String, dynamic>.from(data);
      updateData['updatedAt'] = FieldValue.serverTimestamp();
      await _firestoreService.usersCollection.doc(uid).update(updateData);
      return true;
    } catch (e) {
      debugPrint('Error updating user profile data for uid $uid: $e');
      return false;
    }
  }

  Stream<UserProfileModel?> streamUserProfile(String uid) {
    return _firestoreService.usersCollection.doc(uid).snapshots().map((doc) {
      if (doc.exists && doc.data() != null) {
        return UserProfileModel.fromSnapshot(doc);
      }
      return null;
    });
  }
}
