import 'booking_model.dart';

class LocationVenueItem {
  final String id;
  final String name;
  final String address;
  final double rating;
  final int reviewsCount;
  final String distance;
  final String imageAsset;
  final String? venueId;
  final String? categoryLabel;
  final List<String> tags;
  final BookingModel? selectedBooking;

  const LocationVenueItem({
    required this.id,
    required this.name,
    required this.address,
    required this.rating,
    required this.reviewsCount,
    required this.distance,
    required this.imageAsset,
    this.venueId,
    this.categoryLabel,
    this.tags = const [],
    this.selectedBooking,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocationVenueItem &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          selectedBooking?.bookingId == other.selectedBooking?.bookingId;

  @override
  int get hashCode => Object.hash(id, selectedBooking?.bookingId);
}
