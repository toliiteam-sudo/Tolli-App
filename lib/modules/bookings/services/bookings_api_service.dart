import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../models/booking_models.dart';

/// REST client for `/api/bookings/*`, `/api/coupons/*`, and `/api/payments/*` (Module 3).
class BookingsApiService {
  final ApiClient _client;

  BookingsApiService({ApiClient? client}) : _client = client ?? ApiClient.instance;

  Future<CourtAvailabilityResponse> getCourtAvailability({
    required String venueId,
    required String courtId,
    required String date,
  }) async {
    final data = await _client.get(
      '/api/bookings/availability',
      query: {
        'venueId': venueId,
        'courtId': courtId,
        'date': date,
      },
      requiresAuth: false,
    );
    return CourtAvailabilityResponse.fromJson(data);
  }

  Future<GetCouponsResponse> getCoupons({
    String? venueId,
    String? sportId,
    String? sportName,
    required int amountPaise,
  }) async {
    final hasSession = await _client.tokenStorage.hasSession();
    final query = <String, dynamic>{
      'amountPaise': amountPaise,
      if (venueId != null && venueId.isNotEmpty) 'venueId': venueId,
      if (sportId != null && sportId.isNotEmpty) 'sportId': sportId,
      if (sportName != null && sportName.isNotEmpty) 'sportName': sportName,
    };

    try {
      final data = await _client.get(
        '/api/coupons',
        query: query,
        requiresAuth: hasSession,
      );
      final raw = data['coupons'];
      final list = raw is List
          ? raw
              .whereType<Map>()
              .map((m) => CouponModel.fromJson(Map<String, dynamic>.from(m)))
              .toList()
          : const <CouponModel>[];
      return GetCouponsResponse(
        success: true,
        message: 'Coupons retrieved successfully.',
        coupons: list,
      );
    } on ApiException catch (e) {
      return GetCouponsResponse(
        success: false,
        message: e.message,
        coupons: const [],
      );
    } catch (_) {
      return GetCouponsResponse(
        success: false,
        message: 'Failed to load coupons. Please try again.',
        coupons: const [],
      );
    }
  }

  Future<ValidateCouponResponse> validateCoupon({
    required String code,
    String? venueId,
    String? sportId,
    String? sportName,
    required int amountPaise,
    String? bookingDate,
  }) async {
    final hasSession = await _client.tokenStorage.hasSession();
    try {
      final data = await _client.post(
        '/api/coupons/validate',
        requiresAuth: hasSession,
        body: {
          'code': code.trim().toUpperCase(),
          if (venueId != null && venueId.isNotEmpty) 'venueId': venueId,
          if (sportId != null && sportId.isNotEmpty) 'sportId': sportId,
          if (sportName != null && sportName.isNotEmpty) 'sportName': sportName,
          'amountPaise': amountPaise,
          if (bookingDate != null && bookingDate.isNotEmpty) 'bookingDate': bookingDate,
        },
      );
      final isEligible = data['isEligible'] == true;
      final reason = data['ineligibilityReason']?.toString();
      return ValidateCouponResponse(
        success: isEligible,
        message: isEligible
            ? 'Coupon applied successfully!'
            : (reason ?? data['message']?.toString() ?? 'Coupon is not eligible.'),
        isEligible: isEligible,
        code: data['code']?.toString(),
        title: data['title']?.toString(),
        description: data['description']?.toString(),
        discountPaise: (data['discountPaise'] as num?)?.toInt(),
        discountRupees: (data['discountRupees'] as num?)?.round(),
        courtPricePaise: (data['courtPricePaise'] as num?)?.toInt() ?? amountPaise,
        finalPayablePaise: (data['finalPayablePaise'] as num?)?.toInt(),
      );
    } on ApiException catch (e) {
      return ValidateCouponResponse(
        success: false,
        message: e.message,
        isEligible: false,
      );
    } catch (_) {
      return ValidateCouponResponse(
        success: false,
        message: 'Unable to validate coupon with server.',
        isEligible: false,
      );
    }
  }

  Future<PreparePaymentResponse> preparePayment({
    required String venueId,
    required String courtId,
    required String date,
    required String startTime,
    required int durationMinutes,
    String? couponCode,
    String? sportId,
  }) async {
    try {
      final data = await _client.post(
        '/api/bookings/prepare-payment',
        requiresAuth: true,
        body: {
          'venueId': venueId,
          'courtId': courtId,
          'date': date,
          'startTime': startTime,
          'durationMinutes': durationMinutes,
          if (couponCode != null && couponCode.trim().isNotEmpty)
            'couponCode': couponCode.trim().toUpperCase(),
          if (sportId != null && sportId.trim().isNotEmpty) 'sportId': sportId.trim(),
        },
      );

      final bookingMap = data['booking'] is Map
          ? Map<String, dynamic>.from(data['booking'] as Map)
          : null;
      final booking = bookingMap != null ? BookingModel.fromMap(bookingMap) : null;

      return PreparePaymentResponse(
        success: true,
        message: (data['message'] as String?) ?? 'Slot hold placed successfully.',
        bookingId: (data['bookingId'] ?? booking?.bookingId)?.toString(),
        razorpayOrderId: (data['razorpayOrderId'] ?? booking?.razorpayOrderId)?.toString(),
        amountPaise: (data['amountPaise'] as num?)?.toInt(),
        courtPricePaise:
            ((data['originalAmountPaise'] ?? data['courtPricePaise']) as num?)?.toInt(),
        discountPaise: (data['discountPaise'] as num?)?.toInt() ?? 0,
        appliedCouponCode:
            (data['appliedCouponCode'] ?? booking?.appliedCouponCode)?.toString(),
        currency: (data['currency'] as String?) ?? 'INR',
        keyId: data['keyId']?.toString(),
        holdExpiresAt:
            ((data['holdExpiresAtMs'] ?? data['holdExpiresAt']) as num?)?.toInt(),
        booking: booking,
      );
    } on ApiException catch (e) {
      return PreparePaymentResponse(
        success: false,
        message: e.message,
      );
    } catch (_) {
      return PreparePaymentResponse(
        success: false,
        message: 'Unable to reach booking server. Please check your connection.',
      );
    }
  }

  Future<VerifyPaymentResponse> verifyPayment({
    required String bookingId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {
    try {
      final data = await _client.post(
        '/api/payments/verify',
        requiresAuth: true,
        body: {
          'bookingId': bookingId,
          'razorpayOrderId': razorpayOrderId,
          'razorpayPaymentId': razorpayPaymentId,
          'razorpaySignature': razorpaySignature,
        },
      );
      final bookingMap = data['booking'] is Map
          ? Map<String, dynamic>.from(data['booking'] as Map)
          : null;
      return VerifyPaymentResponse(
        success: true,
        message: (data['message'] as String?) ?? 'Payment verified & booking confirmed!',
        booking: bookingMap != null ? BookingModel.fromMap(bookingMap) : null,
      );
    } on ApiException catch (e) {
      return VerifyPaymentResponse(
        success: false,
        message: e.message,
        isConflictRefundPending: e.code == 'BOOKING_CONFLICT_REFUND_PENDING' || e.statusCode == 409,
      );
    } catch (_) {
      return VerifyPaymentResponse(
        success: false,
        message: 'Could not verify payment. We are checking your transaction.',
      );
    }
  }

  Future<bool> releaseHold(String bookingId) async {
    if (bookingId.trim().isEmpty) return false;
    try {
      await _client.post(
        '/api/bookings/$bookingId/release-hold',
        requiresAuth: true,
        body: const {},
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<List<BookingModel>> getMyBookings() async {
    final data = await _client.get('/api/bookings/me', requiresAuth: true);
    final raw = data['bookings'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => BookingModel.fromMap(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<BookingModel?> getBookingById(String bookingId) async {
    final data = await _client.get('/api/bookings/$bookingId', requiresAuth: true);
    final raw = data['booking'];
    if (raw is! Map) return null;
    return BookingModel.fromMap(Map<String, dynamic>.from(raw));
  }

  Future<CancelBookingResponse> cancelBooking(String bookingId) async {
    try {
      final data = await _client.post(
        '/api/bookings/$bookingId/cancel',
        requiresAuth: true,
        body: const {},
      );
      final rawBooking = data['booking'];
      final booking = rawBooking is Map
          ? BookingModel.fromMap(Map<String, dynamic>.from(rawBooking))
          : null;
      final refundPaise = (data['refundAmountPaise'] as num?)?.toInt() ?? 0;
      final refundPct = (data['refundPercentage'] as num?)?.toInt();
      final msg = data['message']?.toString() ??
          (refundPaise > 0
              ? 'Booking cancelled. ₹${(refundPaise / 100).round()} refund (${refundPct ?? 100}%) initiated.'
              : 'Booking cancelled under policy.');
      return CancelBookingResponse(
        success: true,
        message: msg,
        booking: booking,
        refundTier: data['refundTier']?.toString(),
        refundPercentage: refundPct,
        refundAmountPaise: refundPaise,
        refundStatus: booking?.refundStatus ?? data['refundTier']?.toString(),
      );
    } on ApiException catch (e) {
      return CancelBookingResponse(
        success: false,
        message: e.message,
      );
    } catch (_) {
      return CancelBookingResponse(
        success: false,
        message: 'Network error processing cancellation.',
      );
    }
  }

  Future<bool> linkGameToBooking({
    required String bookingId,
    required String gameId,
  }) async {
    final data = await _client.patch(
      '/api/bookings/$bookingId/link-game',
      requiresAuth: true,
      body: {'gameId': gameId},
    );
    return data['success'] == true;
  }
}
