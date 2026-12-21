import 'venue_model.dart';

enum BookingStatus {
  pending,
  held,
  confirmed,
  completed,
  cancelled,
  refundPending,
  refunded,
  conflictRefundPending,
  paymentFailed,
}

extension BookingStatusExtension on BookingStatus {
  String get value {
    switch (this) {
      case BookingStatus.pending:
        return 'PENDING';
      case BookingStatus.held:
        return 'HELD';
      case BookingStatus.confirmed:
        return 'CONFIRMED';
      case BookingStatus.completed:
        return 'COMPLETED';
      case BookingStatus.cancelled:
        return 'CANCELLED';
      case BookingStatus.refundPending:
        return 'REFUND_PENDING';
      case BookingStatus.refunded:
        return 'REFUNDED';
      case BookingStatus.conflictRefundPending:
        return 'CONFLICT_REFUND_PENDING';
      case BookingStatus.paymentFailed:
        return 'PAYMENT_FAILED';
    }
  }

  static BookingStatus fromString(String val) {
    switch (val.toUpperCase()) {
      case 'HELD':
        return BookingStatus.held;
      case 'CONFIRMED':
        return BookingStatus.confirmed;
      case 'COMPLETED':
        return BookingStatus.completed;
      case 'CANCELLED':
        return BookingStatus.cancelled;
      case 'REFUND_PENDING':
        return BookingStatus.refundPending;
      case 'REFUNDED':
        return BookingStatus.refunded;
      case 'CONFLICT_REFUND_PENDING':
        return BookingStatus.conflictRefundPending;
      case 'PAYMENT_FAILED':
        return BookingStatus.paymentFailed;
      case 'PENDING':
      default:
        return BookingStatus.pending;
    }
  }
}

class BookingModel {
  final String bookingId;
  final String userId;
  final String venueId;
  final String venueName;
  final String venueAddress;
  final String venueImageAsset;
  final String courtId;
  final String courtName;
  final String slotId;
  final String sportId;
  final String sportName;
  final String bookingDate; // YYYY-MM-DD
  final String startTime;
  final String endTime;
  final int startTimestamp;
  final int endTimestamp;
  final int durationMinutes;
  final int amountPaise;
  final int discountPaise;
  final int feePaise;
  final int finalAmountPaise;
  final String currency;
  final BookingStatus bookingStatus;
  final String paymentStatus;
  final String? paymentId;
  final String? razorpayOrderId;
  final String? razorpayPaymentId;
  final String? appliedCouponCode;
  final int? holdExpiresAt;
  final String cancellationPolicySnapshot;
  final int? refundAmountPaise;
  final String? refundStatus;
  final String? createdGameId;
  final double? venueLatitude;
  final double? venueLongitude;
  final DateTime createdAt;
  final DateTime updatedAt;

  const BookingModel({
    required this.bookingId,
    required this.userId,
    required this.venueId,
    required this.venueName,
    required this.venueAddress,
    required this.venueImageAsset,
    required this.courtId,
    required this.courtName,
    required this.slotId,
    required this.sportId,
    required this.sportName,
    required this.bookingDate,
    required this.startTime,
    required this.endTime,
    required this.startTimestamp,
    required this.endTimestamp,
    required this.durationMinutes,
    required this.amountPaise,
    required this.discountPaise,
    required this.feePaise,
    required this.finalAmountPaise,
    this.currency = 'INR',
    required this.bookingStatus,
    this.paymentStatus = 'CREATED',
    this.paymentId,
    this.razorpayOrderId,
    this.razorpayPaymentId,
    this.appliedCouponCode,
    this.holdExpiresAt,
    required this.cancellationPolicySnapshot,
    this.refundAmountPaise,
    this.refundStatus,
    this.createdGameId,
    this.venueLatitude,
    this.venueLongitude,
    required this.createdAt,
    required this.updatedAt,
  });

  double get finalAmountRupees => finalAmountPaise / 100.0;
  double get baseAmountRupees => amountPaise / 100.0;
  double get feeRupees => feePaise / 100.0;
  double get discountRupees => discountPaise / 100.0;

  Map<String, dynamic> toMap() {
    return {
      'id': bookingId,
      'bookingId': bookingId,
      'userId': userId,
      'venueId': venueId,
      'venueName': venueName,
      'venueAddress': venueAddress,
      'venueImageAsset': venueImageAsset,
      'venueImageUrl': venueImageAsset,
      'courtId': courtId,
      'courtName': courtName,
      'slotId': slotId,
      'sportId': sportId,
      'sportName': sportName,
      'bookingDate': bookingDate,
      'startTime': startTime,
      'endTime': endTime,
      'startTimestamp': startTimestamp,
      'startTimestampMs': startTimestamp,
      'endTimestamp': endTimestamp,
      'endTimestampMs': endTimestamp,
      'durationMinutes': durationMinutes,
      'amountPaise': amountPaise,
      'discountPaise': discountPaise,
      'feePaise': feePaise,
      'finalAmountPaise': finalAmountPaise,
      'currency': currency,
      'bookingStatus': bookingStatus.value,
      'paymentStatus': paymentStatus,
      'paymentId': paymentId,
      'razorpayOrderId': razorpayOrderId,
      'razorpayPaymentId': razorpayPaymentId,
      'appliedCouponCode': appliedCouponCode,
      'holdExpiresAt': holdExpiresAt,
      'holdExpiresAtMs': holdExpiresAt,
      'cancellationPolicySnapshot': cancellationPolicySnapshot,
      if (refundAmountPaise != null) 'refundAmountPaise': refundAmountPaise,
      if (refundStatus != null) 'refundStatus': refundStatus,
      'createdGameId': createdGameId,
      'venueLatitude': venueLatitude,
      'venueLongitude': venueLongitude,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory BookingModel.fromMap(Map<String, dynamic> map, [String? docId]) {
    DateTime parseDate(dynamic val) {
      if (val is DateTime) return val;
      if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    final rawImage = (map['venueImageUrl'] ?? map['venueImageAsset'] ?? '').toString();
    final created = parseDate(map['createdAt'] ?? map['created_at']);
    final updated = parseDate(map['updatedAt'] ?? map['updated_at'] ?? map['createdAt']);

    return BookingModel(
      bookingId: (docId ?? map['bookingId'] ?? map['id'] ?? '').toString(),
      userId: (map['userId'] ?? map['user_id'] ?? '').toString(),
      venueId: (map['venueId'] ?? map['venue_id'] ?? '').toString(),
      venueName: (map['venueName'] ?? map['venue_name'] ?? '').toString(),
      venueAddress: (map['venueAddress'] ?? map['venue_address'] ?? '').toString(),
      venueImageAsset: resolveVenueImageSource(rawImage),
      courtId: (map['courtId'] ?? map['court_id'] ?? '').toString(),
      courtName: (map['courtName'] ?? map['court_name'] ?? '').toString(),
      slotId: (map['slotId'] ?? map['slot_id'] ?? '').toString(),
      sportId: (map['sportId'] ?? map['sport_id'] ?? '').toString(),
      sportName: (map['sportName'] ?? map['sport_name'] ?? '').toString(),
      bookingDate: (map['bookingDate'] ?? map['booking_date'] ?? '').toString(),
      startTime: (map['startTime'] ?? map['start_time'] ?? '').toString(),
      endTime: (map['endTime'] ?? map['end_time'] ?? '').toString(),
      startTimestamp:
          (map['startTimestampMs'] ?? map['startTimestamp'] ?? map['start_timestamp_ms'] as num?)
                  ?.toInt() ??
              0,
      endTimestamp:
          (map['endTimestampMs'] ?? map['endTimestamp'] ?? map['end_timestamp_ms'] as num?)
                  ?.toInt() ??
              0,
      durationMinutes:
          (map['durationMinutes'] ?? map['duration_minutes'] as num?)?.toInt() ?? 60,
      amountPaise: (map['amountPaise'] ?? map['amount_paise'] as num?)?.toInt() ?? 0,
      discountPaise: (map['discountPaise'] ?? map['discount_paise'] as num?)?.toInt() ?? 0,
      feePaise: (map['feePaise'] ?? map['fee_paise'] as num?)?.toInt() ?? 0,
      finalAmountPaise:
          (map['finalAmountPaise'] ?? map['final_amount_paise'] as num?)?.toInt() ?? 0,
      currency: (map['currency'] ?? 'INR').toString(),
      bookingStatus: BookingStatusExtension.fromString(
        (map['bookingStatus'] ?? map['booking_status'] ?? 'PENDING').toString(),
      ),
      paymentStatus: (map['paymentStatus'] ?? map['payment_status'] ?? 'CREATED').toString(),
      paymentId: map['paymentId']?.toString(),
      razorpayOrderId: (map['razorpayOrderId'] ?? map['razorpay_order_id'])?.toString(),
      razorpayPaymentId: (map['razorpayPaymentId'] ?? map['razorpay_payment_id'])?.toString(),
      appliedCouponCode: (map['appliedCouponCode'] ?? map['applied_coupon_code'])?.toString(),
      holdExpiresAt:
          (map['holdExpiresAtMs'] ?? map['holdExpiresAt'] ?? map['hold_expires_at_ms'] as num?)
              ?.toInt(),
      cancellationPolicySnapshot: (map['cancellationPolicySnapshot'] ??
              map['cancellation_policy_snapshot'] ??
              '100% refund >=24h, 50% 12-24h, 0% <12h.')
          .toString(),
      refundAmountPaise:
          (map['refundAmountPaise'] ?? map['refund_amount_paise'] as num?)?.toInt(),
      refundStatus: (map['refundStatus'] ?? map['refund_status'])?.toString(),
      createdGameId: (map['createdGameId'] ?? map['created_game_id'])?.toString(),
      venueLatitude: (map['venueLatitude'] ?? map['venue_latitude'] as num?)?.toDouble(),
      venueLongitude: (map['venueLongitude'] ?? map['venue_longitude'] as num?)?.toDouble(),
      createdAt: created,
      updatedAt: updated,
    );
  }
}
