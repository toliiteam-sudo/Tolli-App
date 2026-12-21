import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/booking_model.dart';
import '../modules/bookings/services/bookings_api_service.dart';

/// Module 3 REST-backed BookingRepository replacing legacy Firestore bookings calls.
class BookingRepository {
  static final BookingRepository _instance = BookingRepository._internal();
  factory BookingRepository() => _instance;
  BookingRepository._internal() : _apiService = BookingsApiService();

  BookingsApiService _apiService;

  @visibleForTesting
  void configureForTest({BookingsApiService? apiService}) {
    if (apiService != null) _apiService = apiService;
  }

  Future<List<BookingModel>> getMyBookings() async {
    final list = await _apiService.getMyBookings();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Stream<List<BookingModel>> streamUserBookings(String userId) {
    if (userId.isEmpty) {
      return Stream.value(const []);
    }
    return Stream.fromFuture(getMyBookings());
  }

  Future<BookingModel?> getBookingById(String bookingId) async {
    try {
      return await _apiService.getBookingById(bookingId);
    } catch (e) {
      debugPrint('[BookingRepository] Error getting booking $bookingId: $e');
      return null;
    }
  }

  Future<void> linkGameToBooking(String bookingId, String gameId) async {
    try {
      await _apiService.linkGameToBooking(
        bookingId: bookingId,
        gameId: gameId,
      );
    } catch (e) {
      debugPrint('[BookingRepository] Error linking game $gameId to booking $bookingId: $e');
    }
  }
}
