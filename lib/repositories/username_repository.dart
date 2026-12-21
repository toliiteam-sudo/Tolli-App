import 'package:flutter/foundation.dart';
import '../modules/profile/services/profile_api_service.dart';
import '../utils/username_validator.dart';

enum UsernameCheckResult {
  available,
  taken,
  error,
}

class UsernameTakenException implements Exception {
  final String message;
  UsernameTakenException([this.message = 'Username is already taken']);

  @override
  String toString() => message;
}

/// Module 2 REST-backed UsernameRepository replacing legacy Firestore username lookups.
class UsernameRepository {
  final ProfileApiService _apiService;

  UsernameRepository({ProfileApiService? apiService})
      : _apiService = apiService ?? ProfileApiService();

  static String normalize(String username) => UsernameValidator.normalize(username);
  static bool isReserved(String username) => UsernameValidator.isReserved(username);
  static bool isValidFormat(String username) => UsernameValidator.isValidFormat(username);
  static String generateBaseUsername(String firstName, String lastName) =>
      UsernameValidator.generateBaseUsername(firstName, lastName);

  Future<UsernameCheckResult> checkUsernameAvailabilityRemote(
    String username, {
    String? currentUid,
  }) async {
    final norm = UsernameValidator.normalize(username);
    if (!UsernameValidator.isValidFormat(norm)) return UsernameCheckResult.taken;

    try {
      final available = await _apiService.isUsernameAvailable(norm);
      return available ? UsernameCheckResult.available : UsernameCheckResult.taken;
    } catch (e) {
      debugPrint('[UsernameRepository] checkUsernameAvailabilityRemote error: $e');
      return UsernameCheckResult.error;
    }
  }

  Future<bool> isUsernameAvailableRemote(String username, {String? currentUid}) async {
    final result = await checkUsernameAvailabilityRemote(username, currentUid: currentUid);
    return result == UsernameCheckResult.available;
  }

  Future<bool> claimUsernameAtomic({
    required String uid,
    required String newUsername,
    String? oldUsername,
  }) async {
    final normNew = UsernameValidator.normalize(newUsername);
    if (!UsernameValidator.isValidFormat(normNew)) {
      throw Exception('Invalid username format or reserved name');
    }
    try {
      await _apiService.updateMe({'username': normNew});
      return true;
    } catch (e) {
      if (e.toString().contains('USERNAME_TAKEN')) {
        throw UsernameTakenException('Username is already taken');
      }
      rethrow;
    }
  }

  Future<String> generateAndClaimUniqueUsername({
    required String uid,
    required String firstName,
    required String lastName,
    String? oldUsername,
  }) async {
    if (oldUsername != null && oldUsername.trim().isNotEmpty) {
      final normOld = UsernameValidator.normalize(oldUsername);
      if (UsernameValidator.isValidFormat(normOld)) {
        await claimUsernameAtomic(uid: uid, newUsername: normOld);
        return normOld;
      }
    }

    var base = UsernameValidator.generateBaseUsername(firstName, lastName);
    if (base.isEmpty) base = 'user';

    for (int counter = 1; counter <= 10; counter++) {
      final candidate = counter == 1 ? base : '$base$counter';
      try {
        await _apiService.updateMe({'username': candidate});
        return candidate;
      } catch (e) {
        if (e.toString().contains('USERNAME_TAKEN')) continue;
        rethrow;
      }
    }
    throw UsernameTakenException('Could not allocate an available username');
  }
}
