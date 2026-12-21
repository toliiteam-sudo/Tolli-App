import '../models/venue_model.dart';
import '../modules/bookings/models/booking_models.dart';
import '../modules/bookings/services/bookings_api_service.dart';

export '../modules/bookings/models/booking_models.dart'
    show
        PreparePaymentResponse,
        ValidateCouponResponse,
        GetCouponsResponse,
        VerifyPaymentResponse,
        CancelBookingResponse,
        AvailabilitySnapshot,
        CourtAvailabilityResponse;

/// Backward-compatible service delegating all booking, coupon & Razorpay calls
/// to `BookingsApiService` against `https://api.tolii.in`.
class BookingBackendService {
  static final BookingBackendService _instance = BookingBackendService._internal();
  factory BookingBackendService() => _instance;
  BookingBackendService._internal() : _api = BookingsApiService();

  BookingsApiService _api;

  void setApiServiceForTest(BookingsApiService api) {
    _api = api;
  }

  Future<PreparePaymentResponse> preparePayment({
    required String userId,
    required VenueModel venue,
    required CourtModel court,
    required VenueSlotModel slot,
    required String sportId,
    required String sportName,
    String? couponCode,
  }) {
    return _api.preparePayment(
      venueId: venue.id,
      courtId: court.id,
      date: slot.date,
      startTime: slot.startTime,
      durationMinutes: slot.durationMinutes,
      couponCode: couponCode,
      sportId: sportId,
    );
  }

  Future<VerifyPaymentResponse> verifyPayment({
    required String bookingId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) {
    return _api.verifyPayment(
      bookingId: bookingId,
      razorpayOrderId: razorpayOrderId,
      razorpayPaymentId: razorpayPaymentId,
      razorpaySignature: razorpaySignature,
    );
  }

  Future<CancelBookingResponse> cancelBooking({
    required String bookingId,
    required String userId,
  }) {
    return _api.cancelBooking(bookingId);
  }

  Future<bool> releaseHold({required String bookingId}) {
    return _api.releaseHold(bookingId);
  }

  Future<GetCouponsResponse> getCoupons({
    required String userId,
    required String venueId,
    required String sportId,
    required int amountPaise,
  }) {
    return _api.getCoupons(
      venueId: venueId,
      sportId: sportId,
      amountPaise: amountPaise,
    );
  }

  Future<ValidateCouponResponse> validateCoupon({
    required String code,
    required String userId,
    required String venueId,
    required String sportId,
    required int amountPaise,
    String? bookingDate,
  }) {
    return _api.validateCoupon(
      code: code,
      venueId: venueId,
      sportId: sportId,
      amountPaise: amountPaise,
      bookingDate: bookingDate,
    );
  }

  Future<AvailabilitySnapshot?> getAuthoritativeAvailability({
    required String venueId,
    required String courtId,
    required String date,
  }) async {
    try {
      final avail = await _api.getCourtAvailability(
        venueId: venueId,
        courtId: courtId,
        date: date,
      );
      return AvailabilitySnapshot(
        success: avail.success,
        slots: avail.slots,
        venueTimezone: avail.timezone,
        venueUtcOffsetMinutes: avail.utcOffsetMinutes,
        isHoliday: avail.isHoliday,
        holidayReason: avail.holidayReason,
      );
    } catch (e) {
      return AvailabilitySnapshot(
        success: false,
        errorMessage: e.toString(),
      );
    }
  }
}
