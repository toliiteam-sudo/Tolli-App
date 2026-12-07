import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../../../models/activity_model.dart';
import '../../../repositories/activity_repository.dart';
import '../../../services/toli_share_service.dart';
import '../../../views/activity_detail_screen.dart';
import '../../../widgets/toli_confirmation_dialog.dart';

/// WhatsApp-style Group Info screen displayed when tapping an activity chat header or DP.
class ActivityGroupDetailScreen extends StatefulWidget {
  final String activityId;
  final String fallbackTitle;
  final String avatarInitials;
  final ActivityModel? initialActivity;
  final List<PlayerModel> initialParticipants;
  final VoidCallback? onLeaveGroup;

  const ActivityGroupDetailScreen({
    super.key,
    required this.activityId,
    required this.fallbackTitle,
    required this.avatarInitials,
    this.initialActivity,
    this.initialParticipants = const [],
    this.onLeaveGroup,
  });

  @override
  State<ActivityGroupDetailScreen> createState() => _ActivityGroupDetailScreenState();
}

class _ActivityGroupDetailScreenState extends State<ActivityGroupDetailScreen> {
  ActivityModel? _activity;
  List<PlayerModel> _participants = [];

  @override
  void initState() {
    super.initState();
    _activity = widget.initialActivity;
    _participants = widget.initialParticipants;
  }

  String _currentUid() {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? '';
    } catch (_) {
      return '';
    }
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return 'Scheduled';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day} ${months[(dt.month - 1) % 12]} · $hour12:$min $period';
  }

  void _shareSingleLink(ActivityModel? act) {
    HapticFeedback.lightImpact();
    if (act != null) {
      ToliShareService.shareActivity(context, act);
      return;
    }
    ToliShareService.invitePlayers(
      context,
      ActivityModel(
        id: widget.activityId,
        title: widget.fallbackTitle.replaceFirst(' Chat', ''),
        subtitle: 'Upcoming',
        iconAsset: '',
        skillLevel: SkillLevel.allLevels,
        joinedPlayers: _participants.length,
        totalPlayers: 8,
        pricePerPerson: 0,
      ),
    );
  }

  Stream<ActivityModel?>? _safeActivityStream(String currentUid) {
    if (widget.activityId.isEmpty) return null;
    try {
      return ActivityRepository().watchActivityDetail(widget.activityId, currentUid: currentUid);
    } catch (_) {
      return null;
    }
  }

  Stream<List<PlayerModel>>? _safePlayersStream() {
    if (widget.activityId.isEmpty) return null;
    try {
      return ActivityRepository().watchActivityParticipants(widget.activityId);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = _currentUid();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Activity Group Info',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17),
        ),
        actions: [
          IconButton(
            tooltip: 'Share activity link',
            icon: const Icon(Icons.share_outlined, color: Colors.white),
            onPressed: () => _shareSingleLink(_activity),
          ),
        ],
      ),
      body: StreamBuilder<ActivityModel?>(
        stream: _safeActivityStream(currentUid),
        initialData: _activity,
        builder: (context, actSnap) {
          final act = actSnap.data ?? _activity;
          final title = act?.title ?? widget.fallbackTitle.replaceFirst(' Chat', '');

          return StreamBuilder<List<PlayerModel>>(
            stream: _safePlayersStream(),
            initialData: _participants,
            builder: (context, playersSnap) {
              final players = (playersSnap.data != null && playersSnap.data!.isNotEmpty)
                  ? playersSnap.data!
                  : _participants;

              final isHost = act != null &&
                  (act.isHost || (currentUid.isNotEmpty && act.hostId == currentUid));

              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. WhatsApp-style Group Hero DP Card
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 78,
                            height: 78,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.primary.withValues(alpha: 0.25),
                                width: 2,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              widget.avatarInitials,
                              style: AppTypography.headline.copyWith(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: AppTypography.headline.copyWith(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Activity Group · ${act?.joinedPlayers ?? players.length}/${act?.totalPlayers ?? players.length} Players',
                            style: AppTypography.caption.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Single regular OS share action + Open Full Activity
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: () => _shareSingleLink(act),
                                  icon: const Icon(Icons.share_rounded, size: 18, color: Colors.white),
                                  label: const Text(
                                    'Share Link',
                                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                              if (act != null) ...[
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ActivityDetailScreen(activity: act),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.open_in_new_rounded, size: 17, color: AppColors.primary),
                                    label: const Text(
                                      'View Activity',
                                      style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2. Activity Details Card
                    if (act != null)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ACTIVITY DETAILS',
                              style: AppTypography.caption.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                            const SizedBox(height: 12),
                            _detailRow(Icons.calendar_today_rounded, 'Date & Time', _formatDate(act.date)),
                            _detailRow(Icons.timer_outlined, 'Duration', '${act.durationMinutes} mins'),
                            _detailRow(
                              Icons.location_on_outlined,
                              'Venue',
                              '${act.venueName ?? 'Local Venue'}, ${act.city}',
                            ),
                            _detailRow(
                              Icons.payments_outlined,
                              'Cost',
                              act.pricePerPerson == 0 ? 'Free' : '₹${act.pricePerPerson} / person',
                            ),
                            _detailRow(
                              Icons.verified_user_outlined,
                              'Link Approval',
                              'Host approval required for shared link joins',
                            ),
                            if (act.note.trim().isNotEmpty) ...[
                              const Divider(height: 20, color: Color(0xFFF1F5F9)),
                              Text(
                                act.note,
                                style: AppTypography.bodySubtitle.copyWith(
                                  fontSize: 13.5,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),

                    // 3. Participants Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MEMBERS (${players.isNotEmpty ? players.length : (act?.joinedPlayers ?? 1)})',
                            style: AppTypography.caption.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (players.isEmpty)
                            Text(
                              act?.hostName ?? 'Host & Joined Players',
                              style: const TextStyle(fontSize: 14, color: Color(0xFF475569)),
                            )
                          else
                            ...players.map((p) {
                              final initial = p.name.isNotEmpty ? p.name[0].toUpperCase() : 'P';
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 20,
                                      backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                                      backgroundImage: p.avatarUrl != null && p.avatarUrl!.isNotEmpty
                                          ? NetworkImage(p.avatarUrl!)
                                          : null,
                                      child: p.avatarUrl == null || p.avatarUrl!.isEmpty
                                          ? Text(
                                              initial,
                                              style: const TextStyle(
                                                color: AppColors.primary,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            p.id == currentUid ? '${p.name} (You)' : p.name,
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                          Text(
                                            p.skill,
                                            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: p.isHost ? const Color(0xFFEEF4FF) : const Color(0xFFF1F5F9),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        p.isHost ? 'HOST' : p.role,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: p.isHost ? AppColors.primary : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    ),

                    if (!isHost && widget.onLeaveGroup != null) ...[
                      const SizedBox(height: 18),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          side: const BorderSide(color: Color(0xFFFECACA)),
                          backgroundColor: const Color(0xFFFEF2F2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () {
                          ToliConfirmationDialog.show(
                            context,
                            icon: Icons.exit_to_app_rounded,
                            title: 'Leave Activity Group?',
                            message: 'You will leave this activity and stop receiving group messages.',
                            confirmText: 'Leave',
                            isDestructive: true,
                            onConfirm: () {
                              widget.onLeaveGroup?.call();
                              Navigator.of(context).pop();
                              Navigator.of(context).pop();
                            },
                          );
                        },
                        icon: const Icon(Icons.exit_to_app_rounded, color: Color(0xFFDC2626)),
                        label: const Text(
                          'Leave Activity Group',
                          style: TextStyle(
                            color: Color(0xFFDC2626),
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
