import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../core/theme/tolii_colors.dart';
import '../core/theme/tolii_typography.dart';
import '../models/booking_model.dart';

/// Polished read-only summary card for a confirmed venue booking linked to an activity.
class BookedVenueSummaryCard extends StatelessWidget {
  final BookingModel booking;
  final VoidCallback? onRemove;
  final bool showLockedNotice;

  const BookedVenueSummaryCard({
    super.key,
    required this.booking,
    this.onRemove,
    this.showLockedNotice = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.verified_rounded,
                      size: 13.5,
                      color: Color(0xFF15803D),
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Confirmed Booking',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.lock_rounded,
                      size: 11.5,
                      color: Color(0xFF15803D),
                    ),
                    SizedBox(width: 3),
                    Text(
                      'Locked',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ],
                ),
              ),
              if (onRemove != null) ...[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: onRemove,
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: Color(0xFF166534),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            booking.venueName,
            style: ToliiTypography.cardTitle.copyWith(
              color: const Color(0xFF14532D),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (booking.courtName.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'Court: ${booking.courtName}',
              style: ToliiTypography.supporting.copyWith(
                fontWeight: FontWeight.w500,
                color: const Color(0xFF166534),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _metaChip(Icons.calendar_today_rounded, booking.bookingDate),
              _metaChip(
                Icons.access_time_rounded,
                '${booking.startTime} – ${booking.endTime}',
              ),
              _metaChip(Icons.timelapse_rounded, '${booking.durationMinutes} min'),
            ],
          ),
          if (booking.venueAddress.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 13.5,
                  color: Color(0xFF15803D),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    booking.venueAddress,
                    style: ToliiTypography.metadata.copyWith(
                      color: const Color(0xFF166534),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          if (showLockedNotice) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Date and time are automatically set from your confirmed venue booking.',
                      style: ToliiTypography.metadata.copyWith(
                        color: ToliiColors.lightTextPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metaChip(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: const Color(0xFF15803D)),
        const SizedBox(width: 4),
        Text(
          label,
          style: ToliiTypography.metadata.copyWith(
            fontWeight: FontWeight.w600,
            color: const Color(0xFF14532D),
          ),
        ),
      ],
    );
  }
}
