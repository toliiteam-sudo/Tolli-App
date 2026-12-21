import '../../../models/booking_model.dart';
import '../../../models/coupon_model.dart';
import '../../../models/venue_model.dart';

export '../../../models/booking_model.dart';
export '../../../models/coupon_model.dart';

class PreparePaymentResponse {
  final bool success;
  final String message;
  final String? bookingId;
  final String? razorpayOrderId;
  final int? amountPaise;
  final int? courtPricePaise;
  final int? discountPaise;
  final String? appliedCouponCode;
  final String? currency;
  final String? keyId;
  final int? holdExpiresAt;
  final BookingModel? booking;

  PreparePaymentResponse({
    required this.success,
    required this.message,
    this.bookingId,
    this.razorpayOrderId,
    this.amountPaise,
    this.courtPricePaise,
    this.discountPaise,
    this.appliedCouponCode,
    this.currency,
    this.keyId,
    this.holdExpiresAt,
    this.booking,
  });
}

class ValidateCouponResponse {
  final bool success;
  final String message;
  final bool isEligible;
  final String? code;
  final String? title;
  final String? description;
  final int? discountPaise;
  final int? discountRupees;
  final int? courtPricePaise;
  final int? finalPayablePaise;

  ValidateCouponResponse({
    required this.success,
    required this.message,
    required this.isEligible,
    this.code,
    this.title,
    this.description,
    this.discountPaise,
    this.discountRupees,
    this.courtPricePaise,
    this.finalPayablePaise,
  });
}

class GetCouponsResponse {
  final bool success;
  final String message;
  final List<CouponModel> coupons;

  GetCouponsResponse({
    required this.success,
    required this.message,
    required this.coupons,
  });
}

class VerifyPaymentResponse {
  final bool success;
  final String message;
  final BookingModel? booking;
  final bool isConflictRefundPending;

  VerifyPaymentResponse({
    required this.success,
    required this.message,
    this.booking,
    this.isConflictRefundPending = false,
  });
}

class CancelBookingResponse {
  final bool success;
  final String message;
  final BookingModel? booking;
  final String? refundTier;
  final int? refundPercentage;
  final int? refundAmountPaise;
  final String? refundStatus;

  CancelBookingResponse({
    required this.success,
    required this.message,
    this.booking,
    this.refundTier,
    this.refundPercentage,
    this.refundAmountPaise,
    this.refundStatus,
  });
}

class CourtAvailabilityResponse {
  final bool success;
  final String venueId;
  final String courtId;
  final String date;
  final String timezone;
  final int utcOffsetMinutes;
  final bool isHoliday;
  final String? holidayReason;
  final int hourlyRatePaise;
  final int minBookingMinutes;
  final int openMinute;
  final int closeMinute;
  final List<VenueSlotModel> slots;

  const CourtAvailabilityResponse({
    required this.success,
    required this.venueId,
    required this.courtId,
    required this.date,
    this.timezone = 'Asia/Kolkata',
    this.utcOffsetMinutes = 330,
    this.isHoliday = false,
    this.holidayReason,
    this.hourlyRatePaise = 0,
    this.minBookingMinutes = 30,
    this.openMinute = 360,
    this.closeMinute = 1380,
    this.slots = const [],
  });

  factory CourtAvailabilityResponse.fromJson(Map<String, dynamic> json) {
    final venueId = (json['venueId'] ?? '').toString();
    final courtId = (json['courtId'] ?? '').toString();
    final date = (json['date'] ?? '').toString();
    final rawSlots = json['slots'];
    final parsedSlots = rawSlots is List
        ? rawSlots
            .whereType<Map>()
            .map(
              (m) => VenueSlotModel.fromMap(
                Map<String, dynamic>.from(m),
                fallbackCourtId: courtId,
                fallbackVenueId: venueId,
                fallbackDate: date,
              ),
            )
            .toList()
        : const <VenueSlotModel>[];

    return CourtAvailabilityResponse(
      success: json['success'] == true,
      venueId: venueId,
      courtId: courtId,
      date: date,
      timezone: (json['timezone'] ?? 'Asia/Kolkata').toString(),
      utcOffsetMinutes: (json['utcOffsetMinutes'] as num?)?.toInt() ?? 330,
      isHoliday: json['isHoliday'] == true,
      holidayReason: json['holidayReason']?.toString(),
      hourlyRatePaise: (json['hourlyRatePaise'] as num?)?.toInt() ?? 0,
      minBookingMinutes: (json['minBookingMinutes'] as num?)?.toInt() ?? 30,
      openMinute: (json['openMinute'] as num?)?.toInt() ?? 360,
      closeMinute: (json['closeMinute'] as num?)?.toInt() ?? 1380,
      slots: parsedSlots,
    );
  }
}

class AvailabilitySnapshot {
  final bool success;
  final List<Map<String, dynamic>> bookings;
  final List<VenueSlotModel> slots;
  final int? serverNowMs;
  final String? venueTimezone;
  final int? venueUtcOffsetMinutes;
  final String? venueLocalDate;
  final int? venueCurrentMinutes;
  final bool isHoliday;
  final String? holidayReason;
  final String? errorMessage;

  AvailabilitySnapshot({
    required this.success,
    this.bookings = const [],
    this.slots = const [],
    this.serverNowMs,
    this.venueTimezone,
    this.venueUtcOffsetMinutes,
    this.venueLocalDate,
    this.venueCurrentMinutes,
    this.isHoliday = false,
    this.holidayReason,
    this.errorMessage,
  });
}
