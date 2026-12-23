import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../../../core/theme/tolii_colors.dart';
import '../../../controllers/activities_controller.dart';
import '../../../services/deep_link_service.dart';
import '../../../utils/app_transitions.dart';
import '../../../views/activity_detail_screen.dart';
import '../controllers/outings_controller.dart';
import '../models/outing_models.dart';

class OutingDetailScreen extends StatefulWidget {
  final OutingPlaceModel outing;

  const OutingDetailScreen({super.key, required this.outing});

  @override
  State<OutingDetailScreen> createState() => _OutingDetailScreenState();
}

class _OutingDetailScreenState extends State<OutingDetailScreen> {
  late OutingPlaceModel _outing;
  int _galleryIndex = 0;

  @override
  void initState() {
    super.initState();
    _outing = widget.outing;
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    try {
      final full =
          await OutingsController.instance.api.fetchOutingDetails(_outing.id);
      if (mounted && full != null) {
        setState(() => _outing = full);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final gallery = _outing.effectiveGallery;
    final matchingActivities = ActivitiesController().activities.where((a) {
      final q = _outing.name.toLowerCase();
      final loc = (a.venueName ?? a.subtitle).toLowerCase();
      final title = a.title.toLowerCase();
      return loc.contains(q) ||
          title.contains(q) ||
          (_outing.area.isNotEmpty &&
              loc.contains(_outing.area.toLowerCase()));
    }).toList();

    return Scaffold(
      backgroundColor: context.toliiBg,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverAppBar(
            expandedHeight: 250,
            pinned: true,
            backgroundColor: AppColors.primary,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  decoration: BoxDecoration(
                    color: context.toliiSurface.withValues(alpha: 0.92),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.arrow_back_rounded,
                    color: context.toliiTextPrimary,
                    size: 20,
                  ),
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: gallery.isEmpty
                  ? Container(
                      color: const Color(0xFFF0FDF4),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.landscape_rounded,
                        size: 64,
                        color: Color(0xFF059669),
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        PageView.builder(
                          itemCount: gallery.length,
                          onPageChanged: (i) =>
                              setState(() => _galleryIndex = i),
                          itemBuilder: (_, i) => Image.network(
                            gallery[i],
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              color: const Color(0xFFF0FDF4),
                              child: const Icon(
                                Icons.landscape_rounded,
                                size: 64,
                                color: Color(0xFF059669),
                              ),
                            ),
                          ),
                        ),
                        if (gallery.length > 1)
                          Positioned(
                            bottom: 12,
                            left: 0,
                            right: 0,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(gallery.length, (i) {
                                final active = i == _galleryIndex;
                                return Container(
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 3),
                                  width: active ? 18 : 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: active
                                        ? Colors.white
                                        : Colors.white.withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                );
                              }),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: context.toliiSurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: context.toliiBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _outing.name,
                        style: AppTypography.headline.copyWith(fontSize: 22),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_outing.category} • ${_outing.displayLocation}',
                        style: AppTypography.caption.copyWith(fontSize: 13),
                      ),
                      if (_outing.bestTimeToVisit.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(
                              Icons.wb_sunny_outlined,
                              size: 16,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Best time: ${_outing.bestTimeToVisit}',
                              style: AppTypography.caption.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            DeepLinkService.openInGoogleMaps(
                              latitude: _outing.latitude,
                              longitude: _outing.longitude,
                              label: _outing.name,
                            );
                          },
                          icon: const Icon(Icons.directions_rounded, size: 18),
                          label: const Text('Get Directions'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: BorderSide(
                              color: AppColors.primary.withValues(alpha: 0.35),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_outing.description.trim().isNotEmpty ||
                    _outing.shortDescription.trim().isNotEmpty)
                  _card(
                    'About this place',
                    Text(
                      _outing.description.trim().isNotEmpty
                          ? _outing.description.trim()
                          : _outing.shortDescription.trim(),
                      style: AppTypography.bodyMedium.copyWith(
                        height: 1.5,
                        color: context.toliiTextPrimary,
                      ),
                    ),
                  ),
                if (_outing.thingsToDo.isNotEmpty)
                  _card(
                    'Things to do',
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _outing.thingsToDo
                          .map((t) => _chip(t, AppColors.primarySoft, AppColors.primary))
                          .toList(),
                    ),
                  ),
                if (_outing.facilities.isNotEmpty)
                  _card(
                    'Facilities',
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _outing.facilities
                          .map((f) => _chip(f, const Color(0xFFF1F5F9), const Color(0xFF334155)))
                          .toList(),
                    ),
                  ),
                // Reuses existing TOLII Activities infrastructure!
                _card(
                  'Upcoming TOLII Activities',
                  matchingActivities.isEmpty
                      ? Text(
                          'No upcoming group meetups listed at this spot yet. Check Explore to join or host one!',
                          style: AppTypography.caption.copyWith(height: 1.4),
                        )
                      : Column(
                          children: matchingActivities
                              .map(
                                (act) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    act.title,
                                    style: AppTypography.titleMedium
                                        .copyWith(fontSize: 14.5),
                                  ),
                                  subtitle: Text(
                                    act.subtitle,
                                    style: AppTypography.caption,
                                  ),
                                  trailing: const Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppColors.primary,
                                  ),
                                  onTap: () {
                                    Navigator.of(context).push(
                                      AppTransitions.slidePageRoute(
                                        ActivityDetailScreen(activity: act),
                                      ),
                                    );
                                  },
                                ),
                              )
                              .toList(),
                        ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(String title, Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.toliiSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.toliiBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.titleMedium.copyWith(fontSize: 15)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _chip(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: AppTypography.caption.copyWith(
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}
