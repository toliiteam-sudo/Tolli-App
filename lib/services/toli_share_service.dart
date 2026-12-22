import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../models/activity_model.dart';
import 'deep_link_service.dart';

/// Centralized Reusable Sharing Service for TOLII App
class ToliShareService {
  ToliShareService._();

  /// Gets appropriate emoji for sport/activity title
  static String _getSportEmoji(String title) {
    final lower = title.toLowerCase();
    if (lower.contains('pickleball')) return '🏸';
    if (lower.contains('cricket')) return '🏏';
    if (lower.contains('badminton')) return '🏸';
    if (lower.contains('football') || lower.contains('soccer')) return '⚽';
    if (lower.contains('cycling') || lower.contains('bike')) return '🚴';
    if (lower.contains('basketball')) return '🏀';
    if (lower.contains('running') || lower.contains('marathon')) return '🏃';
    if (lower.contains('café') || lower.contains('cafe')) return '☕';
    return '⚽';
  }

  /// Formats venue + city/location cleanly without repeating identical venue prefixes.
  static String formatVenueDisplay({
    String? venueName,
    String? venueLocation,
    required String city,
  }) {
    final v = (venueName ?? '').trim();
    final loc = (venueLocation ?? '').trim();
    final c = city.trim();

    if (v.isEmpty && loc.isEmpty) {
      return c.isNotEmpty ? c : 'Local Arena';
    }
    if (v.isEmpty) {
      return (c.isNotEmpty && !loc.toLowerCase().contains(c.toLowerCase()))
          ? '$loc · $c'
          : loc;
    }

    final vLower = v.toLowerCase();
    final locLower = loc.toLowerCase();
    final cLower = c.toLowerCase();

    if (loc.isEmpty ||
        locLower == vLower ||
        locLower.startsWith(vLower) ||
        vLower.startsWith(locLower)) {
      return (c.isNotEmpty && !vLower.contains(cLower)) ? '$v · $c' : v;
    }

    return '$v · $loc';
  }

  /// Builds formatted invite message preferring `activity.shareUrl` (fallback `https://tolii.in/g/<id>`).
  static String buildActivityShareMessage(ActivityModel activity) {
    final parts = activity.subtitle.split(' · ');
    final dateStr = parts.isNotEmpty && parts[0].isNotEmpty ? parts[0] : 'Upcoming';
    final timeStr = parts.length > 1 ? parts[1] : '';
    final venueLine = formatVenueDisplay(
      venueName: activity.venueName,
      venueLocation: activity.venueLocation,
      city: activity.city,
    );
    final emoji = _getSportEmoji(activity.title);
    final url = DeepLinkService.buildActivityShareUrl(
      activity.id,
      shareUrl: activity.shareUrl,
    );
    final whenLine = timeStr.isNotEmpty ? '$dateStr · $timeStr' : dateStr;

    return '''Join me for ${activity.title} on TOLII $emoji

${activity.title}
$whenLine
$venueLine

Join the activity on TOLII:
$url''';
  }

  /// 1. Share Activity via native share sheet (Instagram, Messages, etc.)
  static Future<void> shareActivity(BuildContext context, ActivityModel activity) async {
    HapticFeedback.lightImpact();
    final shareText = buildActivityShareMessage(activity);

    await shareTextRaw(
      context,
      text: shareText,
      subject: 'Join me for ${activity.title} on TOLII',
    );
  }

  /// 1B. Share Activity directly via WhatsApp (falls back to native share sheet if unavailable)
  static Future<void> shareActivityToWhatsApp(BuildContext context, ActivityModel activity) async {
    HapticFeedback.lightImpact();
    final shareText = buildActivityShareMessage(activity);
    final openedWhatsApp = await DeepLinkService.tryShareViaWhatsApp(shareText);
    if (!openedWhatsApp && context.mounted) {
      await shareTextRaw(
        context,
        text: shareText,
        subject: 'Join me for ${activity.title} on TOLII',
      );
    } else if (openedWhatsApp && context.mounted) {
      showSnackBar(context, message: 'Activity shared');
    }
  }

  /// 2. Invite Players to Activity
  static Future<void> invitePlayers(BuildContext context, ActivityModel? activity) async {
    HapticFeedback.lightImpact();
    final title = activity?.title ?? 'Sports Match';
    final parts = (activity?.subtitle ?? 'Today · 6:30 PM').split(' · ');
    final dateStr = parts.isNotEmpty ? parts[0] : 'Today';
    final timeStr = parts.length > 1 ? parts[1] : '6:30 PM';
    final venueLine = formatVenueDisplay(
      venueName: activity?.venueName,
      venueLocation: activity?.venueLocation,
      city: activity?.city ?? 'Bhavnagar',
    );
    final actId = activity?.id ?? '123';
    final emoji = _getSportEmoji(title);
    final url = DeepLinkService.buildActivityShareUrl(
      actId,
      shareUrl: activity?.shareUrl,
    );

    final inviteText = '''You're invited to join my $title on TOLII! $emoji

$dateStr · $timeStr
$venueLine

Join here:
$url''';

    await shareTextRaw(
      context,
      text: inviteText,
      subject: 'You\'re invited to $title on TOLII',
    );
  }

  /// 3. Share Profile
  static Future<void> shareProfile(
    BuildContext context, {
    required String name,
    required String username,
    String? location,
  }) async {
    HapticFeedback.lightImpact();
    final userLoc = location ?? 'Bhavnagar, India';

    final shareText = '''Check out $name on TOLII! 👤

@$username
$userLoc

Connect on TOLII:
${DeepLinkService.canonicalBaseUrl}/user/$username''';

    await shareTextRaw(
      context,
      text: shareText,
      subject: 'Connect with $name on TOLII',
    );
  }

  /// 4. Share Community / Squad
  static Future<void> shareCommunity(
    BuildContext context, {
    required String name,
    required String description,
    String? handle,
  }) async {
    HapticFeedback.lightImpact();
    final communityHandle = (handle ?? name.toLowerCase().replaceAll(' ', '-')).replaceAll(RegExp(r'[^a-zA-Z0-9\-]'), '');

    final shareText = '''Join $name on TOLII! 👥

$description

Join the squad:
${DeepLinkService.canonicalBaseUrl}/community/$communityHandle''';

    await shareTextRaw(
      context,
      text: shareText,
      subject: 'Join $name on TOLII',
    );
  }

  /// 5. Share Venue / Location
  static Future<void> shareVenue(
    BuildContext context, {
    required String name,
    required String address,
    double? rating,
    String? venueId,
  }) async {
    HapticFeedback.lightImpact();
    final id = venueId ?? name.toLowerCase().replaceAll(' ', '-');
    final ratingStr = rating != null ? 'Rating: ⭐ $rating\n' : '';

    final shareText = '''Check out $name on TOLII! 🏟️

Location: $address
$ratingStr
View venue on TOLII:
${DeepLinkService.canonicalBaseUrl}/venue/$id''';

    await shareTextRaw(
      context,
      text: shareText,
      subject: 'Check out $name on TOLII',
    );
  }

  /// 6. Copy Link to Clipboard with subtle SnackBar feedback
  static Future<void> copyLink(
    BuildContext context, {
    required String url,
    String message = 'Link copied',
  }) async {
    HapticFeedback.lightImpact();
    try {
      await Clipboard.setData(ClipboardData(text: url));
      if (context.mounted) {
        showSnackBar(context, message: message);
      }
    } catch (e) {
      if (context.mounted) {
        showSnackBar(context, message: 'Could not copy link');
      }
    }
  }

  /// 7. Generic Raw Text Share Helper via Native System Share Sheet
  static Future<void> shareTextRaw(
    BuildContext context, {
    required String text,
    String? subject,
  }) async {
    try {
      // ignore: deprecated_member_use
      final result = await Share.share(
        text,
        subject: subject,
      );

      if (result.status == ShareResultStatus.unavailable && context.mounted) {
        showSnackBar(context, message: "Couldn't open sharing");
      }
    } catch (e) {
      if (context.mounted) {
        showSnackBar(context, message: "Couldn't open sharing");
      }
    }
  }

  /// Helper for displaying premium TOLII SnackBars
  static void showSnackBar(BuildContext context, {required String message}) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 13.5,
          ),
        ),
        backgroundColor: const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
        elevation: 4,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}
