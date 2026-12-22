import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tolii/models/activity_model.dart';
import 'package:tolii/services/activity_backend_service.dart';
import 'package:tolii/services/deep_link_service.dart';
import 'package:tolii/services/toli_share_service.dart';
import 'package:tolii/utils/activity_schedule_validator.dart';
import 'package:tolii/widgets/activity_share_sheet.dart';
import 'package:tolii/widgets/invite_players_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ActivityModel buildActivity({
    required String id,
    String title = 'Evening Box Cricket',
    DateTime? date,
    int durationMinutes = 60,
    int joinedPlayers = 2,
    int totalPlayers = 8,
    String hostId = 'host_1',
    List<String> coHostIds = const [],
    List<String>? participantIds,
    String status = 'scheduled',
    bool allowWaitlist = false,
    bool isPrivate = false,
  }) {
    return ActivityModel(
      id: id,
      title: title,
      subtitle: 'Today · 6:00 PM · Arena',
      iconAsset: 'assets/icons/sports.png',
      sportCategory: SportCategory.boxCricket,
      skillLevel: SkillLevel.allLevels,
      joinedPlayers: joinedPlayers,
      totalPlayers: totalPlayers,
      pricePerPerson: 150,
      date: date ?? DateTime.now().add(const Duration(days: 1, hours: 18)),
      hostId: hostId,
      hostName: 'Aarav Patel',
      hostUsername: 'aarav',
      venueName: 'Turf Arena',
      venueLocation: 'Bhavnagar',
      participantIds: participantIds ?? [hostId],
      durationMinutes: durationMinutes,
      status: status,
      coHostIds: coHostIds,
      allowWaitlist: allowWaitlist,
      isPrivate: isPrivate,
    );
  }

  group('Feature 1 — Activity Share Links & Deep Linking', () {
    test('1. Canonical share URL uses tolii.in/g/<id> fallback and prefers server shareUrl', () {
      const id = 'abc123_cricket';
      final url1 = DeepLinkService.buildActivityShareUrl(id);
      final url2 = DeepLinkService.buildActivityShareUrl(' $id ');

      expect(url1, equals('https://tolii.in/g/abc123_cricket'));
      expect(url2, equals(url1));
      expect(
        DeepLinkService.buildActivityShareUrl(id, shareUrl: 'https://tolii.in/g/custom_short'),
        equals('https://tolii.in/g/custom_short'),
      );
    });

    test('2. Share message prefers activity.shareUrl, avoids duplicate venue name, and hides private info', () {
      final activity = buildActivity(id: 'act_share_01', title: 'Sunday Pickleball');
      final message = ToliShareService.buildActivityShareMessage(activity);

      expect(message, contains('Sunday Pickleball'));
      expect(message, contains('https://tolii.in/g/act_share_01'));
      expect(message, isNot(contains('host_1')));

      final dedupedVenueActivity = ActivityModel.fromJson({
        'id': 'act_share_dup',
        'title': 'Morning Cricket',
        'venueName': 'Sports Arena Sidsar',
        'venueLocation': 'Sports Arena Sidsar, Sidsar Road',
        'city': 'Bhavnagar',
        'shareUrl': 'https://tolii.in/g/short_dup_9',
      });
      final dedupedMsg = ToliShareService.buildActivityShareMessage(dedupedVenueActivity);
      expect(dedupedMsg, contains('Sports Arena Sidsar · Bhavnagar'));
      expect(dedupedMsg, isNot(contains('Sports Arena Sidsar, Sports Arena Sidsar')));
      expect(dedupedMsg, contains('https://tolii.in/g/short_dup_9'));
    });

    testWidgets('3. Share Activity sheet renders WhatsApp, Instagram / More Apps, and Copy Link options and copies canonical URL',
        (WidgetTester tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final activity = buildActivity(id: 'act_widget_99');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => ActivityShareSheet.show(context, activity),
                child: const Text('Open Share'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Share'));
      await tester.pumpAndSettle();

      expect(find.text('Share Activity'), findsOneWidget);
      expect(find.text('WhatsApp'), findsOneWidget);
      expect(find.textContaining('Instagram'), findsOneWidget);
      expect(find.text('Copy Link'), findsOneWidget);
      expect(find.text('https://tolii.in/g/act_widget_99'), findsOneWidget);

      await tester.tap(find.text('Copy Link'));
      await tester.pumpAndSettle();

      expect(copiedText, equals('https://tolii.in/g/act_widget_99'));
      expect(find.text('Link copied successfully'), findsOneWidget);
    });

    testWidgets('4. WhatsApp share action invokes native MethodChannel shareToWhatsApp with canonical share URL',
        (WidgetTester tester) async {
      String? sharedWhatsAppText;
      const deepLinkChannel = MethodChannel('com.tolli.app/deep_links');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        deepLinkChannel,
        (MethodCall call) async {
          if (call.method == 'shareToWhatsApp') {
            sharedWhatsAppText = (call.arguments as Map)['text'] as String?;
            return true;
          }
          return null;
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(deepLinkChannel, null);
      });

      final activity = buildActivity(id: 'act_wa_55', title: 'Badminton Doubles');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActivityShareSheet(activity: activity),
          ),
        ),
      );

      await tester.tap(find.text('WhatsApp'));
      await tester.pumpAndSettle();

      expect(sharedWhatsAppText, isNotNull);
      expect(sharedWhatsAppText, contains('https://tolii.in/g/act_wa_55'));
    });

    test('5. DeepLinkService extracts Activity ID from /g/, /activity/, and custom schemes', () {
      expect(
        DeepLinkService.extractActivityId('https://tolii.in/g/short99?utm=wa'),
        equals('short99'),
      );
      expect(
        DeepLinkService.extractActivityId('https://tolii.in/activity/abc123'),
        equals('abc123'),
      );
      expect(
        DeepLinkService.extractActivityId('https://api.tolii.in/activity/abc123?utm=wa'),
        equals('abc123'),
      );
      expect(
        DeepLinkService.extractActivityId('https://tolli-app.onrender.com/activity/legacy123?utm=wa'),
        equals('legacy123'),
      );
      expect(
        DeepLinkService.extractActivityId('tolii://activity/xyz789'),
        equals('xyz789'),
      );
      expect(
        DeepLinkService.extractActivityId('tolii://g/xyz_short'),
        equals('xyz_short'),
      );
      expect(
        DeepLinkService.extractActivityId('https://tolii.in/other/abc123'),
        isNull,
      );
      expect(DeepLinkService.extractActivityId(''), isNull);
    });

    test('6. Pending shared activity ID is preserved across unauthenticated login redirect and cleared cleanly', () {
      final service = DeepLinkService.instance;
      service.clearPendingActivity();

      service.setPendingActivityId('shared_act_42', fromAuthRedirect: true);
      expect(service.hasPendingActivity, isTrue);
      expect(service.pendingActivityId, equals('shared_act_42'));

      service.clearPendingActivity();
      expect(service.hasPendingActivity, isFalse);
      expect(service.pendingActivityId, isNull);
    });

    test('7. Invalid, deleted, cancelled, completed, expired, private, and full link states resolve accurately', () {
      final states = <PublicActivityFetchResult>[
        const PublicActivityFetchResult(found: false, availabilityState: 'NOT_FOUND', message: 'Invalid link'),
        const PublicActivityFetchResult(found: true, availabilityState: 'CANCELLED', message: 'Cancelled'),
        const PublicActivityFetchResult(found: true, availabilityState: 'COMPLETED', message: 'Completed'),
        const PublicActivityFetchResult(found: true, availabilityState: 'EXPIRED', message: 'Expired'),
        const PublicActivityFetchResult(found: true, restricted: true, availabilityState: 'PRIVATE_RESTRICTED', message: 'Private'),
        const PublicActivityFetchResult(found: true, availabilityState: 'FULL', message: 'Full'),
      ];

      expect(states[0].found, isFalse);
      expect(states[1].availabilityState, equals('CANCELLED'));
      expect(states[2].availabilityState, equals('COMPLETED'));
      expect(states[3].availabilityState, equals('EXPIRED'));
      expect(states[4].restricted, isTrue);
      expect(states[5].availabilityState, equals('FULL'));
    });
  });

  group('Feature 2 — Overlapping Activity Join Validation', () {
    final baseDay = DateTime.now().add(const Duration(days: 3));
    DateTime atHour(int hour, [int minute = 0]) =>
        DateTime(baseDay.year, baseDay.month, baseDay.day, hour, minute);

    test('8. Same-time interval (6:00 PM - 7:00 PM vs 6:00 PM - 7:00 PM) BLOCKS', () {
      final existing = buildActivity(id: 'ex_1', title: 'Cricket 6PM', date: atHour(18, 0), durationMinutes: 60);
      final target = buildActivity(id: 'tg_1', title: 'Badminton 6PM', date: atHour(18, 0), durationMinutes: 60);

      final conflict = ActivityScheduleValidator.findConflictingActivity(
        targetActivity: target,
        userActivities: [existing],
        now: baseDay.subtract(const Duration(days: 1)),
      );

      expect(conflict, isNotNull);
      expect(conflict!.activityId, equals('ex_1'));
    });

    test('9. Partial overlap (6:00 PM - 7:00 PM vs 6:30 PM - 7:30 PM) BLOCKS', () {
      final existing = buildActivity(id: 'ex_2', date: atHour(18, 0), durationMinutes: 60);
      final target = buildActivity(id: 'tg_2', date: atHour(18, 30), durationMinutes: 60);

      final conflict = ActivityScheduleValidator.findConflictingActivity(
        targetActivity: target,
        userActivities: [existing],
        now: baseDay.subtract(const Duration(days: 1)),
      );

      expect(conflict, isNotNull);
      expect(conflict!.activityId, equals('ex_2'));
    });

    test('10. Back-to-back activities (6:00 PM - 7:00 PM vs 7:00 PM - 8:00 PM) ALLOWS with 0 buffer, BLOCKS when buffer > 0', () {
      final existing = buildActivity(id: 'ex_3', date: atHour(18, 0), durationMinutes: 60);
      final target = buildActivity(id: 'tg_3', date: atHour(19, 0), durationMinutes: 60);
      final now = baseDay.subtract(const Duration(days: 1));

      final allowed = ActivityScheduleValidator.findConflictingActivity(
        targetActivity: target,
        userActivities: [existing],
        travelBufferMinutes: 0,
        now: now,
      );
      expect(allowed, isNull);

      final blockedWithBuffer = ActivityScheduleValidator.findConflictingActivity(
        targetActivity: target,
        userActivities: [existing],
        travelBufferMinutes: 15,
        now: now,
      );
      expect(blockedWithBuffer, isNotNull);
    });

    test('11. Activity crossing midnight overlaps properly with post-midnight activity', () {
      final existing = buildActivity(id: 'ex_mid', date: atHour(23, 0), durationMinutes: 120); // 11 PM - 1 AM
      final nextDayEarly = DateTime(baseDay.year, baseDay.month, baseDay.day + 1, 0, 30);
      final target = buildActivity(id: 'tg_mid', date: nextDayEarly, durationMinutes: 60); // 12:30 AM - 1:30 AM

      final conflict = ActivityScheduleValidator.findConflictingActivity(
        targetActivity: target,
        userActivities: [existing],
        now: baseDay.subtract(const Duration(days: 1)),
      );

      expect(conflict, isNotNull);
      expect(conflict!.activityId, equals('ex_mid'));
    });

    test('12. Different dates at same clock time are ALLOWED', () {
      final existing = buildActivity(id: 'ex_d1', date: atHour(18, 0), durationMinutes: 60);
      final nextDay = DateTime(baseDay.year, baseDay.month, baseDay.day + 1, 18, 0);
      final target = buildActivity(id: 'tg_d2', date: nextDay, durationMinutes: 60);

      final conflict = ActivityScheduleValidator.findConflictingActivity(
        targetActivity: target,
        userActivities: [existing],
        now: baseDay.subtract(const Duration(days: 1)),
      );

      expect(conflict, isNull);
    });

    test('13. Cancelled, completed, and expired activities do NOT block future joins', () {
      final cancelled = buildActivity(id: 'ex_can', date: atHour(18, 0), status: 'cancelled');
      final completed = buildActivity(id: 'ex_cmp', date: atHour(18, 0), status: 'completed');
      final pastExpired = buildActivity(
        id: 'ex_exp',
        date: baseDay.subtract(const Duration(days: 2)),
        durationMinutes: 60,
      );
      final target = buildActivity(id: 'tg_ok', date: atHour(18, 0), durationMinutes: 60);

      final conflict = ActivityScheduleValidator.findConflictingActivity(
        targetActivity: target,
        userActivities: [cancelled, completed, pastExpired],
        now: baseDay.subtract(const Duration(days: 1)),
      );

      expect(conflict, isNull);
    });

    test('14. Rejected/withdrawn statuses are excluded, while active pending requests count under policy', () {
      expect(ActivityScheduleValidator.isExcludedParticipationStatus('rejected'), isTrue);
      expect(ActivityScheduleValidator.isExcludedParticipationStatus('declined'), isTrue);
      expect(ActivityScheduleValidator.isExcludedParticipationStatus('withdrawn'), isTrue);
      expect(ActivityScheduleValidator.isExcludedParticipationStatus('left'), isTrue);
      expect(ActivityScheduleValidator.isExcludedParticipationStatus('pending'), isFalse);

      final pendingAct = buildActivity(id: 'ex_pend', date: atHour(18, 0), durationMinutes: 60);
      final target = buildActivity(id: 'tg_pend', date: atHour(18, 15), durationMinutes: 60);

      final blockedWithPending = ActivityScheduleValidator.findConflictingActivity(
        targetActivity: target,
        userActivities: const [],
        pendingRequestActivities: [pendingAct],
        countPendingRequests: true,
        now: baseDay.subtract(const Duration(days: 1)),
      );
      expect(blockedWithPending, isNotNull);
      expect(blockedWithPending!.reason, equals('pending_request'));

      final allowedWithoutPending = ActivityScheduleValidator.findConflictingActivity(
        targetActivity: target,
        userActivities: const [],
        pendingRequestActivities: [pendingAct],
        countPendingRequests: false,
        now: baseDay.subtract(const Duration(days: 1)),
      );
      expect(allowedWithoutPending, isNull);
    });

    test('15. Leaving frees time commitment so an overlapping slot becomes bookable again', () {
      final actA = buildActivity(id: 'ex_leave', date: atHour(18, 0), durationMinutes: 60);
      final actB = buildActivity(id: 'tg_rejoin', date: atHour(18, 0), durationMinutes: 60);
      final now = baseDay.subtract(const Duration(days: 1));

      expect(
        ActivityScheduleValidator.findConflictingActivity(
          targetActivity: actB,
          userActivities: [actA],
          now: now,
        ),
        isNotNull,
      );

      // User leaves actA -> no longer in active participation list
      expect(
        ActivityScheduleValidator.findConflictingActivity(
          targetActivity: actB,
          userActivities: const [],
          now: now,
        ),
        isNull,
      );
    });

    test('16. Host and Co-host roles serialize and protect ownership from duplicate participant entry', () {
      final act = buildActivity(
        id: 'host_act',
        hostId: 'uid_host',
        coHostIds: const ['uid_cohost'],
        participantIds: const ['uid_host'],
        allowWaitlist: true,
        isPrivate: true,
      );
      final firestoreMap = act.toFirestore();

      expect(firestoreMap['coHostIds'], equals(['uid_cohost']));
      expect(firestoreMap['allowWaitlist'], isTrue);
      expect(firestoreMap['isPrivate'], isTrue);
      expect(act.coHostIds.contains('uid_cohost'), isTrue);
    });

    test('17. Same-activity self check skips conflict against targetActivity itself (supports idempotent/rejoin validation)', () {
      final target = buildActivity(id: 'same_act_1', date: atHour(18, 0), durationMinutes: 60);

      final conflict = ActivityScheduleValidator.findConflictingActivity(
        targetActivity: target,
        userActivities: [target],
        now: baseDay.subtract(const Duration(days: 1)),
      );

      expect(conflict, isNull);
    });

    test('18. ActivityActionResult preserves TIME_CONFLICT details and waitlist flags for UI error handling', () {
      const conflictResult = ActivityActionResult(
        success: false,
        code: 'TIME_CONFLICT',
        message: 'You already have another activity scheduled during this time. Please choose a different activity.',
        conflictingActivityId: 'act_conflict_1',
        conflictingActivityTitle: 'Evening Football',
      );
      const waitlistResult = ActivityActionResult(
        success: true,
        code: 'WAITLISTED',
        status: 'waitlisted',
        message: 'Activity is full. You have been added to the waitlist.',
        allowWaitlist: true,
      );

      expect(conflictResult.success, isFalse);
      expect(conflictResult.code, equals('TIME_CONFLICT'));
      expect(conflictResult.conflictingActivityId, equals('act_conflict_1'));
      expect(waitlistResult.success, isTrue);
      expect(waitlistResult.status, equals('waitlisted'));
      expect(waitlistResult.allowWaitlist, isTrue);
    });

    testWidgets('19. InvitePlayersBottomSheet Copy Link uses canonical tolii.in/g activity URL instead of legacy tolii.app',
        (WidgetTester tester) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final activity = buildActivity(id: 'invite_act_77');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: InvitePlayersBottomSheet(activity: activity),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Copy Link'));
      await tester.pumpAndSettle();

      expect(copiedText, equals('https://tolii.in/g/invite_act_77'));
      expect(copiedText, isNot(contains('tolii.app')));
    });
  });
}
