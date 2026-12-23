import 'package:flutter/foundation.dart';

class OutingCategories {
  OutingCategories._();

  static const List<String> all = [
    'All',
    'Beaches',
    'Parks',
    'Lakes',
    'Photography',
    'Walking',
    'Running',
    'Cycling',
    'Music & Jam',
    'Sunset',
    'Creative',
    'Adventure',
    'Hangouts',
  ];
}

class OutingFilters {
  OutingFilters._();

  static const List<({String id, String label})> quickFilters = [
    (id: 'all', label: 'All Outings'),
    (id: 'places', label: 'Places'),
    (id: 'activities', label: 'Activities'),
    (id: 'popular', label: 'Popular'),
    (id: 'nearby', label: 'Nearby'),
    (id: 'top_rated', label: 'Top Rated'),
  ];
}

@immutable
class OutingReviewModel {
  final String id;
  final String userName;
  final int rating;
  final String comment;
  final DateTime? createdAt;

  const OutingReviewModel({
    required this.id,
    required this.userName,
    required this.rating,
    required this.comment,
    this.createdAt,
  });

  factory OutingReviewModel.fromJson(Map<String, dynamic> json) {
    return OutingReviewModel(
      id: (json['id'] ?? '').toString(),
      userName: (json['userName'] ?? json['user_name'] ?? 'TOLII Explorer').toString(),
      rating: (json['rating'] as num?)?.toInt().clamp(1, 5) ?? 5,
      comment: (json['comment'] ?? '').toString(),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }
}

@immutable
class OutingPlaceModel {
  final String id;
  final String name;
  final String category;
  final String kind; // 'place' | 'activity'
  final String shortDescription;
  final String description;
  final String city;
  final String area;
  final String address;
  final double latitude;
  final double longitude;
  final String coverImageUrl;
  final List<String> galleryUrls;
  final List<String> thingsToDo;
  final List<String> facilities;
  final String bestTimeToVisit;
  final double rating;
  final int reviewCount;
  final double? distanceKm;
  final int upcomingActivityCount;
  final List<OutingReviewModel> reviews;

  const OutingPlaceModel({
    required this.id,
    required this.name,
    required this.category,
    this.kind = 'place',
    this.shortDescription = '',
    this.description = '',
    required this.city,
    this.area = '',
    required this.address,
    required this.latitude,
    required this.longitude,
    this.coverImageUrl = '',
    this.galleryUrls = const [],
    this.thingsToDo = const [],
    this.facilities = const [],
    this.bestTimeToVisit = '',
    this.rating = 0.0,
    this.reviewCount = 0,
    this.distanceKm,
    this.upcomingActivityCount = 0,
    this.reviews = const [],
  });

  String get displayLocation {
    if (area.trim().isNotEmpty && city.trim().isNotEmpty) {
      return '$area, $city';
    }
    return city.trim().isNotEmpty ? city : address;
  }

  List<String> get effectiveGallery {
    final imgs = <String>[];
    if (coverImageUrl.trim().isNotEmpty) imgs.add(coverImageUrl.trim());
    for (final g in galleryUrls) {
      if (g.trim().isNotEmpty && !imgs.contains(g.trim())) imgs.add(g.trim());
    }
    return imgs;
  }

  factory OutingPlaceModel.fromJson(Map<String, dynamic> json) {
    final rawGallery = json['galleryUrls'] ?? json['gallery_urls'];
    final rawThings = json['thingsToDo'] ?? json['things_to_do'];
    final rawFacilities = json['facilities'];
    final rawReviews = json['reviews'];
    return OutingPlaceModel(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      category: (json['category'] ?? 'Hangouts').toString(),
      kind: (json['kind'] ?? 'place').toString(),
      shortDescription:
          (json['shortDescription'] ?? json['short_description'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      city: (json['city'] ?? '').toString(),
      area: (json['area'] ?? '').toString(),
      address: (json['address'] ?? '').toString(),
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      coverImageUrl:
          (json['coverImageUrl'] ?? json['cover_image_url'] ?? '').toString(),
      galleryUrls: rawGallery is List
          ? rawGallery.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : const [],
      thingsToDo: rawThings is List
          ? rawThings.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : const [],
      facilities: rawFacilities is List
          ? rawFacilities.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : const [],
      bestTimeToVisit:
          (json['bestTimeToVisit'] ?? json['best_time_to_visit'] ?? '').toString(),
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
      reviewCount: (json['reviewCount'] ?? json['review_count'] as num?)?.toInt() ?? 0,
      distanceKm: (json['distanceKm'] ?? json['distance_km'] as num?)?.toDouble(),
      upcomingActivityCount: (json['upcomingActivityCount'] ??
                  json['upcoming_activity_count'] as num?)
              ?.toInt() ??
          0,
      reviews: rawReviews is List
          ? rawReviews
              .whereType<Map>()
              .map((m) => OutingReviewModel.fromJson(Map<String, dynamic>.from(m)))
              .toList()
          : const [],
    );
  }
}
