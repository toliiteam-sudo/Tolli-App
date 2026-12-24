import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_colors.dart';
import '../controllers/auth_controller.dart';
import '../models/activity_model.dart';
import '../modules/activities/services/activities_api_service.dart';
import '../repositories/activity_repository.dart';
import '../views/activity_detail_screen.dart';

class DeepLinkService {
  static final DeepLinkService _instance = DeepLinkService._internal();
  factory DeepLinkService() => _instance;
  static DeepLinkService get instance => _instance;
  DeepLinkService._internal();

  static const String canonicalHost = 'tolii.in';
  static const String canonicalBaseUrl = 'https://$canonicalHost';
  static const String apiHost = 'api.tolii.in';
  static const String apiBaseUrl = 'https://$apiHost';
  static const String renderBaseUrl = canonicalBaseUrl;
  static const String legacyRenderHost = 'tolli-app.onrender.com';

  static const MethodChannel _methodChannel = MethodChannel('com.tolli.app/deep_links');
  static const EventChannel _eventChannel = EventChannel('com.tolli.app/deep_links/events');

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  String? _pendingActivityId;
  bool _pendingOpenedFromAuthRedirect = false;
  bool _isInitialized = false;
  StreamSubscription<dynamic>? _linkSub;

  String? get pendingActivityId => _pendingActivityId;
  bool get hasPendingActivity =>
      _pendingActivityId != null && _pendingActivityId!.isNotEmpty;

  /// Canonical share URL for every TOLII activity (prefers server-provided [shareUrl]).
  static String buildActivityShareUrl(
    String activityId, {
    String? shareUrl,
  }) {
    final trimmedShare = shareUrl?.trim();
    if (trimmedShare != null && trimmedShare.isNotEmpty) {
      return trimmedShare;
    }
    final cleanId = activityId.trim();
    return '$canonicalBaseUrl/g/${Uri.encodeComponent(cleanId)}';
  }

  /// Extracts an Activity ID from supported App Links, Universal Links, or custom schemes.
  static String? extractActivityId(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return null;
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return null;

    // 1. Custom scheme: tolii://activity/<id>, tolii://g/<id>, or tolli://activity/<id>
    final scheme = uri.scheme.toLowerCase();
    final customHost = uri.host.toLowerCase();
    if ((scheme == 'tolii' || scheme == 'tolli') &&
        (customHost == 'activity' || customHost == 'g')) {
      final segs = uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();
      if (segs.isEmpty) return null;
      return Uri.decodeComponent(segs.first).trim();
    }

    // 2. HTTPS App Link / Universal Link (`tolii.in`, `api.tolii.in`, + legacy hosts)
    if (scheme == 'https' || scheme == 'http') {
      final host = uri.host.toLowerCase();
      if (host == canonicalHost ||
          host == 'www.tolii.in' ||
          host == apiHost ||
          host == 'tolii.app' ||
          host == 'www.tolii.app' ||
          host == legacyRenderHost) {
        final segs = uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();
        if (segs.length >= 2) {
          final prefix = segs.first.toLowerCase();
          if (prefix == 'g' || prefix == 'activity') {
            final candidate = Uri.decodeComponent(segs[1]).trim();
            return candidate.isNotEmpty ? candidate : null;
          }
        }
      }
    }

    return null;
  }

  void setPendingActivityId(String? activityId, {bool fromAuthRedirect = false}) {
    final clean = activityId?.trim();
    _pendingActivityId = (clean != null && clean.isNotEmpty) ? clean : null;
    _pendingOpenedFromAuthRedirect =
        fromAuthRedirect && _pendingActivityId != null;
  }

  void clearPendingActivity() {
    _pendingActivityId = null;
    _pendingOpenedFromAuthRedirect = false;
  }

  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;

    try {
      final initialLink = await _methodChannel.invokeMethod<String>('getInitialLink');
      _handleIncomingUri(initialLink, openImmediatelyIfReady: false);
    } catch (e) {
      debugPrint('[DeepLinkService] Initial link check skipped: $e');
    }

    try {
      _linkSub?.cancel();
      _linkSub = _eventChannel.receiveBroadcastStream().listen(
        (dynamic event) {
          if (event is String) {
            _handleIncomingUri(event, openImmediatelyIfReady: true);
          }
        },
        onError: (err) {
          debugPrint('[DeepLinkService] EventChannel error: $err');
        },
      );
    } catch (e) {
      debugPrint('[DeepLinkService] EventChannel listener skipped: $e');
    }
  }

  void _handleIncomingUri(String? rawUrl, {required bool openImmediatelyIfReady}) {
    final activityId = extractActivityId(rawUrl);
    if (activityId == null || activityId.isEmpty) return;

    _pendingActivityId = activityId;
    unawaited(ActivitiesApiService().trackShareEvent(
      activityId: activityId,
      eventType: 'link_opened',
    ));

    if (!openImmediatelyIfReady) return;

    final auth = AuthController.instance;
    if (auth.isAuthenticated && auth.state.isProfileComplete) {
      final ctx = navigatorKey.currentContext;
      if (ctx != null) {
        unawaited(consumeAndOpenPendingActivity(ctx));
      }
    }
  }

  /// Opens any pending shared activity once authenticated; clears pending ID cleanly.
  Future<void> consumeAndOpenPendingActivity(
    BuildContext context, {
    bool fromLogin = false,
  }) async {
    final activityId = _pendingActivityId;
    if (activityId == null || activityId.isEmpty) return;

    final wasFromRedirect = fromLogin || _pendingOpenedFromAuthRedirect;
    clearPendingActivity();

    if (wasFromRedirect) {
      unawaited(ActivitiesApiService().trackShareEvent(
        activityId: activityId,
        eventType: 'login_completed',
      ));
    }

    await openActivityById(context, activityId, openedFromShareLink: true);
  }

  Future<void> openActivityById(
    BuildContext context,
    String activityId, {
    bool openedFromShareLink = true,
  }) async {
    final currentUid = AuthController.instance.currentUserId ?? '';

    ActivityModel? activity;
    if (currentUid.isNotEmpty) {
      activity = await ActivityRepository().getActivityById(
        activityId,
        currentUid: currentUid,
      );
    }

    if (activity == null) {
      final publicResult = await ActivitiesApiService().fetchPublicActivity(activityId);
      if (!context.mounted) return;

      if (!publicResult.found ||
          publicResult.restricted ||
          publicResult.activity == null) {
        _showUnavailableNotice(
          context,
          publicResult.message ??
              'This shared activity is unavailable or may have been deleted.',
        );
        return;
      }

      activity = publicResult.activity;
    }

    if (activity == null || !context.mounted) return;

    final nav = navigatorKey.currentState ?? Navigator.of(context);
    await nav.push(
      MaterialPageRoute(
        builder: (_) => ActivityDetailScreen(
          activity: activity!,
          openedFromShareLink: openedFromShareLink,
        ),
      ),
    );
  }

  void _showUnavailableNotice(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.primary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  /// Launches WhatsApp directly on Android if installed; returns false so callers can fall back to share_plus.
  static Future<bool> tryShareViaWhatsApp(String text) async {
    try {
      final result =
          await _methodChannel.invokeMethod<bool>('shareToWhatsApp', {'text': text});
      return result == true;
    } catch (_) {
      return false;
    }
  }

  /// Opens coordinates in Google Maps app (or browser Maps fallback) on Android/iOS.
  static Future<bool> openInGoogleMaps({
    required double latitude,
    required double longitude,
    String? label,
  }) async {
    try {
      final result = await _methodChannel.invokeMethod<bool>('openGoogleMaps', {
        'lat': latitude,
        'lng': longitude,
        'label': label ?? 'Shared Location',
      });
      return result == true;
    } catch (_) {
      return false;
    }
  }

  /// Opens the native phone dialer for a direct call without copying.
  static Future<bool> openPhoneDialer(String phone) async {
    final cleaned = phone.trim().replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return false;
    try {
      final result = await _methodChannel.invokeMethod<bool>('openPhoneDialer', {
        'phone': cleaned,
      });
      return result == true;
    } catch (_) {
      return false;
    }
  }
}
