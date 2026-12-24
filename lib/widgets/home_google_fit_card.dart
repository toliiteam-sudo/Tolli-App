import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_assets.dart';
import '../constants/app_typography.dart';
import '../core/theme/tolii_colors.dart';
import '../services/google_fit_service.dart';

/// Visually polished, dark/light-aware Google Fit wellness snapshot card.
class HomeGoogleFitCard extends StatefulWidget {
  const HomeGoogleFitCard({super.key});

  @override
  State<HomeGoogleFitCard> createState() => _HomeGoogleFitCardState();
}

class _HomeGoogleFitCardState extends State<HomeGoogleFitCard>
    with WidgetsBindingObserver {
  final GoogleFitService _googleFitService = GoogleFitService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _googleFitService.addListener(_onServiceUpdate);
    _googleFitService.initAndCheckState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _googleFitService.removeListener(_onServiceUpdate);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _googleFitService.initAndCheckState();
    }
  }

  void _onServiceUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _handleConnect() async {
    HapticFeedback.lightImpact();
    final success = await _googleFitService.connect();
    if (!mounted) return;
    if (!success && _googleFitService.errorMessage != null) {
      debugPrint('Google Fit OAuth result: ${_googleFitService.errorMessage}');
    }
  }

  String _formatNumber(int number) {
    return number.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = _googleFitService.isConnected;
    final isFetching = _googleFitService.isFetchingData;
    final isChecking = _googleFitService.isChecking;

    final steps = _googleFitService.todaySteps;
    final stepsStr = isFetching ? '—' : _formatNumber(steps);
    final calsStr =
        isFetching ? '—' : _formatNumber(_googleFitService.todayCalories);
    final distStr = isFetching
        ? '—'
        : '${_googleFitService.todayDistanceKm.toStringAsFixed(1)} km';
    final progress = (steps / 10000).clamp(0.0, 1.0);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.toliiSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.toliiBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: isConnected
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: context.toliiPrimarySoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.directions_walk_rounded,
                        color: context.toliiPrimary,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Today’s activity',
                            style: AppTypography.titleMedium.copyWith(
                              fontSize: 14,
                              color: context.toliiTextPrimary,
                            ),
                          ),
                          Text(
                            'Synced via Google Fit',
                            style: AppTypography.caption.copyWith(
                              fontSize: 11.5,
                              color: context.toliiTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: context.isDarkMode
                            ? const Color(0xFF14352B)
                            : const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Connected',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: context.toliiSuccess,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _metricTile('Steps', stepsStr),
                    const SizedBox(width: 8),
                    _metricTile('Calories', '$calsStr kcal'),
                    const SizedBox(width: 8),
                    _metricTile('Distance', distStr),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: isFetching ? null : progress,
                    minHeight: 6,
                    backgroundColor: context.toliiBgSecondary,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      context.toliiPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isFetching
                      ? 'Refreshing metrics...'
                      : '${(progress * 100).round()}% of 10,000 daily step goal',
                  style: AppTypography.caption.copyWith(
                    fontSize: 11.5,
                    color: context.toliiTextSecondary,
                  ),
                ),
              ],
            )
          : Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: context.toliiBgSecondary,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: context.toliiBorder),
                  ),
                  padding: const EdgeInsets.all(10),
                  child: Image.asset(
                    AppAssets.firePng,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.local_fire_department_rounded,
                      color: context.toliiPrimary,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Track your movement',
                        style: AppTypography.titleMedium.copyWith(
                          fontSize: 14.5,
                          color: context.toliiTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Connect Google Fit for steps, calories & distance',
                        style: AppTypography.caption.copyWith(
                          fontSize: 12,
                          color: context.toliiTextSecondary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: (isChecking || isFetching) ? null : _handleConnect,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: context.toliiPrimary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: isChecking
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'Connect',
                            style: AppTypography.buttonText.copyWith(
                              fontSize: 13,
                            ),
                          ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _metricTile(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: context.toliiBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.toliiBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.titleMedium.copyWith(
                fontSize: 13.5,
                color: context.toliiTextPrimary,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              style: AppTypography.caption.copyWith(
                fontSize: 11,
                color: context.toliiTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
