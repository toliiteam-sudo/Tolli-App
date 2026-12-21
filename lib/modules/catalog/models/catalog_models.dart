import 'package:flutter/material.dart';
import '../../../constants/app_assets.dart';
import '../../../constants/app_colors.dart';

Color parseHexColor(String? hex, {Color fallback = const Color(0xFFEFF6FF)}) {
  if (hex == null || hex.trim().isEmpty) return fallback;
  var clean = hex.trim().replaceFirst('#', '');
  if (clean.length == 6) clean = 'FF$clean';
  if (clean.length != 8) return fallback;
  final parsed = int.tryParse(clean, radix: 16);
  return parsed != null ? Color(parsed) : fallback;
}

int _parseInt(dynamic value, {int fallback = 0}) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

/// Sport / interest / explore category item from `GET /api/catalog/sports`.
class SportCategoryModel {
  final String id;
  final String slug;
  final String name;
  final String iconKey;
  final String? iconUrl;
  final String bgHex;
  final bool isExploreCategory;
  final bool isVenueSport;
  final bool isInterestOption;
  final int sortOrder;

  const SportCategoryModel({
    required this.id,
    required this.slug,
    required this.name,
    required this.iconKey,
    this.iconUrl,
    this.bgHex = '#EFF6FF',
    this.isExploreCategory = false,
    this.isVenueSport = false,
    this.isInterestOption = true,
    this.sortOrder = 0,
  });

  factory SportCategoryModel.fromJson(Map<String, dynamic> json) {
    return SportCategoryModel(
      id: (json['id'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      iconKey: (json['iconKey'] ?? json['icon_key'] ?? 'sports').toString(),
      iconUrl: (json['iconUrl'] ?? json['icon_url'])?.toString(),
      bgHex: (json['bgHex'] ?? json['bg_hex'] ?? '#EFF6FF').toString(),
      isExploreCategory:
          json['isExploreCategory'] == true || json['is_explore_category'] == 1,
      isVenueSport:
          json['isVenueSport'] == true || json['is_venue_sport'] == 1,
      isInterestOption:
          json['isInterestOption'] ?? json['is_interest_option'] ?? true,
      sortOrder: _parseInt(json['sortOrder'] ?? json['sort_order']),
    );
  }

  Color get bgColor => parseHexColor(bgHex, fallback: AppColors.categoryCricketBg);

  String get localIconAsset {
    switch (iconKey.toLowerCase()) {
      case 'box_cricket':
      case 'cricket':
        return AppAssets.cricketPng;
      case 'pickleball':
        return AppAssets.pickelballPng;
      case 'badminton':
        return AppAssets.badmintonPng;
      case 'cafe':
        return AppAssets.cafePng;
      case 'football':
        return AppAssets.sportsPng;
      default:
        return AppAssets.sportsPng;
    }
  }
}

/// Home promotional banner item from `GET /api/catalog/banners`.
class BannerModel {
  final String id;
  final String badge;
  final String title;
  final String subtitle;
  final String gradientStartHex;
  final String gradientEndHex;
  final String? imageKey;
  final String? imageUrl;
  final String? ctaRoute;
  final int sortOrder;

  const BannerModel({
    required this.id,
    required this.badge,
    required this.title,
    required this.subtitle,
    this.gradientStartHex = '#063E9E',
    this.gradientEndHex = '#0284C7',
    this.imageKey,
    this.imageUrl,
    this.ctaRoute,
    this.sortOrder = 0,
  });

  factory BannerModel.fromJson(Map<String, dynamic> json) {
    return BannerModel(
      id: (json['id'] ?? '').toString(),
      badge: (json['badge'] ?? 'TOLII').toString(),
      title: (json['title'] ?? '').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      gradientStartHex:
          (json['gradientStartHex'] ?? json['gradient_start_hex'] ?? '#063E9E')
              .toString(),
      gradientEndHex:
          (json['gradientEndHex'] ?? json['gradient_end_hex'] ?? '#0284C7')
              .toString(),
      imageKey: (json['imageKey'] ?? json['image_key'])?.toString(),
      imageUrl: (json['imageUrl'] ?? json['image_url'])?.toString(),
      ctaRoute: (json['ctaRoute'] ?? json['cta_route'])?.toString(),
      sortOrder: _parseInt(json['sortOrder'] ?? json['sort_order']),
    );
  }

  List<Color> get gradientColors => [
        parseHexColor(gradientStartHex, fallback: const Color(0xFF063E9E)),
        parseHexColor(gradientEndHex, fallback: const Color(0xFF0284C7)),
      ];

  String get localAsset {
    switch ((imageKey ?? '').toLowerCase()) {
      case 'banner_community':
      case 'players':
        return AppAssets.playersPng;
      case 'banner_host':
      case 'cricket':
        return AppAssets.cricketPng;
      case 'banner_explore':
      case 'sports':
      default:
        return AppAssets.sportsPng;
    }
  }
}

/// Remote app configuration returned by `GET /api/config`.
class AppConfigModel {
  final String minSupportedVersion;
  final String latestVersion;
  final bool forceUpdate;
  final bool maintenanceMode;
  final String supportEmail;
  final String razorpayMode;

  const AppConfigModel({
    this.minSupportedVersion = '1.0.0',
    this.latestVersion = '1.0.0',
    this.forceUpdate = false,
    this.maintenanceMode = false,
    this.supportEmail = 'support@tolii.app',
    this.razorpayMode = 'test',
  });

  factory AppConfigModel.fromJson(Map<String, dynamic> json) {
    final cfg = json['config'] is Map<String, dynamic>
        ? json['config'] as Map<String, dynamic>
        : json;
    return AppConfigModel(
      minSupportedVersion: (cfg['minSupportedVersion'] ?? '1.0.0').toString(),
      latestVersion: (cfg['latestVersion'] ?? '1.0.0').toString(),
      forceUpdate: cfg['forceUpdate'] == true,
      maintenanceMode: cfg['maintenanceMode'] == true,
      supportEmail: (cfg['supportEmail'] ?? 'support@tolii.app').toString(),
      razorpayMode: (cfg['razorpayMode'] ?? 'test').toString(),
    );
  }
}
