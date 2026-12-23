import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_colors.dart';
import '../models/activity_model.dart';
import '../models/venue_model.dart';
import '../repositories/venue_repository.dart';
import '../utils/app_transitions.dart';
import '../utils/booking_time_utils.dart';
import '../widgets/date_picker_bottom_sheet.dart';
import '../widgets/date_selector_strip.dart';
import '../widgets/toli_empty_state.dart';
import 'booking_review_screen.dart';
import '../core/theme/tolii_colors.dart';

/// TOLII — Minimal, Premium, and Logically Perfect Venue Booking Screen.
/// Follows the 4-section hierarchy:
/// A. Compact Date Selector
/// B. Court Selection
/// C. Available Start Times (Clean 3-column Grid, range-highlighted)
/// D. Sticky Booking Summary ("Continue")
class SelectCourtDateSlotScreen extends StatefulWidget {
  final VenueModel venue;

  const SelectCourtDateSlotScreen({
    super.key,
    required this.venue,
  });

  @override
  State<SelectCourtDateSlotScreen> createState() => _SelectCourtDateSlotScreenState();
}

class _SelectCourtDateSlotScreenState extends State<SelectCourtDateSlotScreen> {
  final VenueRepository _venueRepo = VenueRepository();

  late CourtModel _selectedCourt;
  late DateTime _selectedDate;
  int _selectedDurationMinutes = 60;
  String? _selectedStartTime;
  String? _selectedEndTime; // derived end time for range highlight
  VenueSlotModel? _selectedSlot;
  List<VenueSlotModel>? _latestSlots;

  late List<DateTime> _availableDates;
  late Stream<List<VenueSlotModel>> _slotsStream;

  @override
  void initState() {
    super.initState();
    _selectedCourt = widget.venue.courts.isNotEmpty
        ? widget.venue.courts.first
        : const CourtModel(
            id: 'default_court',
            name: 'Court 1',
            sportId: 'Sports',
            capacity: 10,
            surfaceType: 'Turf',
            hourlyRatePaise: 60000,
          );

    final minMin = _selectedCourt.minBookingMinutes > 0 ? _selectedCourt.minBookingMinutes : 30;
    _selectedDurationMinutes = minMin > 30 ? minMin : 60;

    final venueNow = BookingTimeUtils.getVenueLocalNow(
      utcOffsetMinutes: widget.venue.utcOffsetMinutes,
      serverClockSkewMs: _venueRepo.serverClockSkewMs,
    );
    _selectedDate = DateTime(venueNow.year, venueNow.month, venueNow.day);
    _availableDates = List.generate(14, (i) => _selectedDate.add(Duration(days: i)));
    _updateSlotsStream();
  }

  void _updateSlotsStream() {
    _slotsStream = _venueRepo.streamSlots(
      venueId: widget.venue.id,
      court: _selectedCourt,
      dateStr: _formatDateString(_selectedDate),
      operatingHours: widget.venue.operatingHours,
      utcOffsetMinutes: widget.venue.utcOffsetMinutes,
      closedDates: widget.venue.closedDates,
      blockedIntervals: widget.venue.blockedIntervals,
    ).map((slots) {
      _latestSlots = slots;
      _revalidateSelectedStartTime();
      return slots;
    });
  }

  Future<void> _manualRefresh() async {
    HapticFeedback.selectionClick();
    try {
      await _venueRepo.getSlots(
        venueId: widget.venue.id,
        court: _selectedCourt,
        dateStr: _formatDateString(_selectedDate),
        operatingHours: widget.venue.operatingHours,
        utcOffsetMinutes: widget.venue.utcOffsetMinutes,
        closedDates: widget.venue.closedDates,
        blockedIntervals: widget.venue.blockedIntervals,
      );
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _updateSlotsStream();
    });
  }

  void _onDurationSelected(int durationMinutes) {
    if (_selectedDurationMinutes == durationMinutes) return;
    HapticFeedback.lightImpact();
    setState(() {
      _selectedDurationMinutes = durationMinutes;
      _revalidateSelectedStartTime();
    });
  }

  String _formatDateString(DateTime dt) {
    final y = dt.year;
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  List<DateItemModel> _buildDateItems() {
    const dayAbbrs = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    return _availableDates.map((d) {
      final dayName = dayAbbrs[(d.weekday - 1) % 7];
      final isSelected = d.year == _selectedDate.year &&
          d.month == _selectedDate.month &&
          d.day == _selectedDate.day;
      return DateItemModel(
        dayName: dayName,
        dayNumber: '${d.day}',
        date: d,
        isSelected: isSelected,
      );
    }).toList();
  }

  int get _selectedDateIndex {
    final idx = _availableDates.indexWhere((d) =>
        d.year == _selectedDate.year &&
        d.month == _selectedDate.month &&
        d.day == _selectedDate.day);
    return idx >= 0 ? idx : 0;
  }

  List<int> _getSupportedDurations() {
    final minMin = _selectedCourt.minBookingMinutes > 0 ? _selectedCourt.minBookingMinutes : 30;
    final opHours = BookingTimeUtils.parseOperatingHours(widget.venue.operatingHours);
    final totalWindow = opHours.closeMinutes - opHours.openMinutes;

    final List<int> candidates = [30, 60, 90, 120, 180];
    return candidates.where((d) => d >= minMin && d <= totalWindow).toList();
  }

  String _formatDurationLabel(int minutes) {
    if (minutes == 30) return '30 min';
    if (minutes == 60) return '1 hour';
    if (minutes == 90) return '1.5 hours';
    if (minutes == 120) return '2 hours';
    if (minutes == 150) return '2.5 hours';
    if (minutes == 180) return '3 hours';
    return BookingTimeUtils.formatDuration(minutes);
  }

  Future<void> _openDatePicker() async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DatePickerBottomSheet(initialDate: _selectedDate),
    );

    if (result != null && result['date'] != null && result['date'] is DateTime) {
      final DateTime chosen = result['date'];
      setState(() {
        _selectedDate = DateTime(chosen.year, chosen.month, chosen.day);
        if (!_availableDates.any((d) =>
            d.year == _selectedDate.year &&
            d.month == _selectedDate.month &&
            d.day == _selectedDate.day)) {
          _availableDates.insert(0, _selectedDate);
        }
        _selectedStartTime = null;
        _selectedSlot = null;
        _updateSlotsStream();
      });
    }
  }

  void _onDateSelected(DateTime date) {
    HapticFeedback.lightImpact();
    setState(() {
      _selectedDate = date;
      _selectedStartTime = null;
      _selectedEndTime = null;
      _selectedSlot = null;
      _updateSlotsStream();
    });
  }

  void _onCourtSelected(CourtModel court) {
    if (_selectedCourt.id == court.id) return;
    HapticFeedback.lightImpact();
    setState(() {
      _selectedCourt = court;
      _selectedStartTime = null;
      _selectedEndTime = null;
      _selectedSlot = null;
      final supported = _getSupportedDurations();
      if (!supported.contains(_selectedDurationMinutes)) {
        _selectedDurationMinutes = supported.isNotEmpty ? supported.first : 60;
      }
      _updateSlotsStream();
    });
  }

  void _revalidateSelectedStartTime() {
    if (_selectedStartTime == null || _latestSlots == null) {
      _selectedSlot = null;
      _selectedEndTime = null;
      return;
    }

    final venueNow = BookingTimeUtils.getVenueLocalNow(
      utcOffsetMinutes: widget.venue.utcOffsetMinutes,
      serverClockSkewMs: _venueRepo.serverClockSkewMs,
    );
    final venueTodayStr = BookingTimeUtils.formatDateYmd(venueNow);
    final selectedDateStr = _formatDateString(_selectedDate);
    final venueCurrentMinutes = venueNow.hour * 60 + venueNow.minute;
    final startMin = BookingTimeUtils.parseTimeToMinutes(_selectedStartTime!);
    if (BookingTimeUtils.isSlotStartInPastOrInProgress(
      dateStr: selectedDateStr,
      slotStartMinutes: startMin,
      venueTodayStr: venueTodayStr,
      venueCurrentMinutes: venueCurrentMinutes,
    )) {
      _selectedStartTime = null;
      _selectedEndTime = null;
      _selectedSlot = null;
      return;
    }

    final opHours = BookingTimeUtils.parseOperatingHours(widget.venue.operatingHours);
    final status = VenueRepository.evaluateIntervalStatus(
      granularSlots: _latestSlots!,
      startTime: _selectedStartTime!,
      durationMinutes: _selectedDurationMinutes,
      closeMinutes: opHours.closeMinutes,
    );
    if (status == 'AVAILABLE') {
      _selectedEndTime = BookingTimeUtils.calculateEndTime(_selectedStartTime!, _selectedDurationMinutes);
      _selectedSlot = VenueRepository.createCompositeSlot(
        court: _selectedCourt,
        venueId: widget.venue.id,
        dateStr: selectedDateStr,
        startTime: _selectedStartTime!,
        durationMinutes: _selectedDurationMinutes,
        serverSlots: _latestSlots,
        utcOffsetMinutes: widget.venue.utcOffsetMinutes,
      );
    } else {
      // Clear previously selected start time if it is no longer valid for the updated duration
      _selectedStartTime = null;
      _selectedEndTime = null;
      _selectedSlot = null;
    }
  }

  void _clearSelection() {
    HapticFeedback.lightImpact();
    setState(() {
      _selectedStartTime = null;
      _selectedEndTime = null;
      _selectedSlot = null;
    });
  }

  void _onStartTimeSelected(String time, bool isAvailable, String status) {
    if (!isAvailable) {
      HapticFeedback.lightImpact();
      String message = 'This time slot is unavailable.';
      if (status == 'BOOKED') {
        message = 'This time is already booked.';
      } else if (status == 'PAST' || status == 'EXPIRED') {
        message = 'This time slot has already passed. Please select an upcoming slot.';
      } else if (status == 'BLOCKED' || status == 'HOLIDAY') {
        message = 'This time slot is blocked by the venue.';
      } else if (status == 'HELD' || status == 'TEMPORARILY_LOCKED') {
        message = 'This time is currently on hold. Please choose another slot.';
      } else if (status == 'EXCEEDS_CLOSING') {
        final op = BookingTimeUtils.parseOperatingHours(widget.venue.operatingHours);
        message = 'Exceeds venue closing time (${BookingTimeUtils.formatMinutesToTime(op.closeMinutes)}).';
      }
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white),
          ),
          backgroundColor: const Color(0xFF1E293B),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    HapticFeedback.lightImpact();
    final tappedMins = _parseTimeToMinutes(time);
    final startMins = _selectedStartTime != null ? _parseTimeToMinutes(_selectedStartTime!) : -1;
    final minMin = _selectedCourt.minBookingMinutes > 0 ? _selectedCourt.minBookingMinutes : 30;
    final defaultMin = minMin > 30 ? minMin : 60;

    // If user already tapped a start time, and now taps a slot LATER than start time:
    if (_selectedStartTime != null && startMins > 0 && tappedMins > startMins) {
      final diffMins = tappedMins - startMins;
      final opHours = BookingTimeUtils.parseOperatingHours(widget.venue.operatingHours);
      final rangeStatus = _latestSlots != null
          ? VenueRepository.evaluateIntervalStatus(
              granularSlots: _latestSlots!,
              startTime: _selectedStartTime!,
              durationMinutes: diffMins,
              closeMinutes: opHours.closeMinutes,
            )
          : 'AVAILABLE';

      if (rangeStatus == 'AVAILABLE') {
        setState(() {
          _selectedDurationMinutes = diffMins;
          _selectedEndTime = time;
          _selectedSlot = VenueRepository.createCompositeSlot(
            court: _selectedCourt,
            venueId: widget.venue.id,
            dateStr: _formatDateString(_selectedDate),
            startTime: _selectedStartTime!,
            durationMinutes: diffMins,
            serverSlots: _latestSlots,
            utcOffsetMinutes: widget.venue.utcOffsetMinutes,
          );
        });
        return;
      }
    }

    // Default: tap sets a new start time, with selected/default duration
    final int targetDuration = _selectedDurationMinutes > 0 ? _selectedDurationMinutes : defaultMin;
    final opHours = BookingTimeUtils.parseOperatingHours(widget.venue.operatingHours);
    final int effectiveDuration =
        (tappedMins + targetDuration <= opHours.closeMinutes) ? targetDuration : minMin;

    setState(() {
      _selectedDurationMinutes = effectiveDuration;
      _selectedStartTime = time;
      _selectedEndTime = BookingTimeUtils.calculateEndTime(time, effectiveDuration);
      _selectedSlot = VenueRepository.createCompositeSlot(
        court: _selectedCourt,
        venueId: widget.venue.id,
        dateStr: _formatDateString(_selectedDate),
        startTime: time,
        durationMinutes: effectiveDuration,
        serverSlots: _latestSlots,
        utcOffsetMinutes: widget.venue.utcOffsetMinutes,
      );
    });
  }

  void _proceedToReview() async {
    if (_selectedSlot == null) return;
    HapticFeedback.lightImpact();
    await Navigator.of(context).push(
      AppTransitions.slidePageRoute(
        BookingReviewScreen(
          venue: widget.venue,
          court: _selectedCourt,
          slot: _selectedSlot!,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _updateSlotsStream();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: context.toliiBg,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(54),
        child: AppBar(
          backgroundColor: context.toliiBgSecondary,
          elevation: 0,
          scrolledUnderElevation: 0,
          shape: const Border(
            bottom: BorderSide(color: Color(0xFFF1F5F9), width: 1.0),
          ),
          leading: Center(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).pop();
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: context.toliiBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.toliiBorder, width: 1.0),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 15,
                  color: context.toliiTextPrimary,
                ),
              ),
            ),
          ),
          title: Text(
            'Select Date & Time',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: context.toliiTextPrimary,
            ),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(
                Icons.refresh_rounded,
                size: 20,
                color: Color(0xFF475569),
              ),
              tooltip: 'Refresh slot availability',
              onPressed: _manualRefresh,
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          // Main Scrollable Booking Content
          Positioned.fill(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _manualRefresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(16, 16, 16, 110 + bottomInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Section A: Compact Date Selector
                    _buildDateSelectorSection(),
                    Divider(height: 28, thickness: 1, color: context.toliiDivider),

                    // Section B: Court Selection
                    _buildCourtSelectionSection(),
                    Divider(height: 28, thickness: 1, color: context.toliiDivider),

                    // Section B2: Duration Selector
                    _buildDurationSelectionSection(),
                    Divider(height: 28, thickness: 1, color: context.toliiDivider),

                    // Section C: Available Start Times (3-Column Grid, range-highlighted)
                    StreamBuilder<List<VenueSlotModel>>(
                      stream: _slotsStream,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return ToliEmptyState(
                            title: 'Unable to Load Slots',
                            subtitle: 'Could not fetch slot availability. Please try again.',
                            mainIcon: Icons.wifi_off_rounded,
                            primaryCtaText: 'Retry',
                            onPrimaryCtaPressed: () {
                              setState(() {
                                _updateSlotsStream();
                              });
                            },
                          );
                        }

                        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(32),
                              child: CircularProgressIndicator(
                                color: AppColors.primary,
                                strokeWidth: 2.5,
                              ),
                            ),
                          );
                        }

                        final slots = snapshot.data ?? [];
                        _latestSlots = slots;
                        return _buildStartTimeGridSection(slots);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Section E: Sticky Booking Summary ("Continue")
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildStickyFooter(bottomInset),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    Widget? trailing,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: context.toliiTextSecondary,
          ),
        ),
        ?trailing,
      ],
    );
  }

  // ==========================================
  // SECTION A: COMPACT DATE SELECTOR
  // ==========================================
  Widget _buildDateSelectorSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          title: 'SELECT DATE',
          trailing: GestureDetector(
            onTap: _openDatePicker,
            behavior: HitTestBehavior.opaque,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 13,
                  color: AppColors.primary,
                ),
                SizedBox(width: 4),
                Text(
                  'Calendar',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        DateSelectorStrip(
          dates: _buildDateItems(),
          selectedIndex: _selectedDateIndex,
          onDateSelected: (index) => _onDateSelected(_availableDates[index]),
          onMonthTap: _openDatePicker,
        ),
      ],
    );
  }

  // ==========================================
  // SECTION B: COURT SELECTION
  // ==========================================
  Widget _buildCourtSelectionSection() {
    final courts = widget.venue.courts;
    if (courts.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          title: 'COURT SELECTION',
          trailing: Text(
            courts.length == 1 ? '1 court' : '${courts.length} courts',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xFF94A3B8),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (courts.length == 1)
          _buildSingleCourtCard(courts.first)
        else
          _buildMultiCourtHorizontalList(courts),
      ],
    );
  }

  Widget _buildSingleCourtCard(CourtModel court) {
    final hourlyRupees = (court.hourlyRatePaise / 100).toInt();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.toliiSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x4D063E9E), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFEFF6FF),
              border: Border.all(color: const Color(0xFFBFDBFE), width: 1.0),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.stadium_outlined,
              size: 20,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  court.name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.toliiTextPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${court.sportId} · ${court.surfaceType}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: context.toliiTextSecondary,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹$hourlyRupees/hr',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Standard rate',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMultiCourtHorizontalList(List<CourtModel> courts) {
    return SizedBox(
      height: 116,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: courts.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final court = courts[index];
          final isSelected = court.id == _selectedCourt.id;
          final hourlyRupees = (court.hourlyRatePaise / 100).toInt();

          return GestureDetector(
            onTap: () => _onCourtSelected(court),
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 154,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.toliiSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected ? AppColors.primary : const Color(0xFFE2E8F0),
                  width: isSelected ? 1.6 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isSelected ? const Color(0x14063E9E) : const Color(0x06000000),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
                          border: Border.all(
                            color: isSelected ? const Color(0xFFBFDBFE) : const Color(0xFFE2E8F0),
                            width: 1.0,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.stadium_outlined,
                          size: 16,
                          color: isSelected ? AppColors.primary : const Color(0xFF64748B),
                        ),
                      ),
                      if (isSelected)
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: AppColors.primary,
                        ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        court.name,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: context.toliiTextPrimary,
                          letterSpacing: -0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${court.sportId} · ${court.surfaceType}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: context.toliiTextSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                  Text(
                    '₹$hourlyRupees/hr',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? AppColors.primary : const Color(0xFF334155),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ==========================================
  // SECTION B2: DURATION SELECTOR
  // ==========================================
  Widget _buildDurationSelectionSection() {
    final durations = _getSupportedDurations();
    if (durations.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          title: 'DURATION',
          trailing: Text(
            widget.venue.operatingHours,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: Color(0xFF94A3B8),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: durations.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final d = durations[index];
              final isSelected = d == _selectedDurationMinutes;
              return GestureDetector(
                onTap: () => _onDurationSelected(d),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isSelected ? AppColors.primary : const Color(0xFFE2E8F0),
                      width: 1.0,
                    ),
                  ),
                  child: Text(
                    _formatDurationLabel(d),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                      color: isSelected ? Colors.white : const Color(0xFF334155),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ==========================================
  // SECTION C: AVAILABLE START TIMES (3-COLUMN GRID)
  // ==========================================
  Widget _buildStartTimeGridSection(List<VenueSlotModel> slots) {
    if (slots.isEmpty) {
      return ToliEmptyState(
        title: 'No Slots Available',
        subtitle: 'No slots found for this date. Please choose another date or court.',
        mainIcon: Icons.event_busy_rounded,
        primaryCtaText: 'Select Another Date',
        onPrimaryCtaPressed: _openDatePicker,
      );
    }

    final opHours = BookingTimeUtils.parseOperatingHours(widget.venue.operatingHours);

    // Evaluate interval availability using the venue's local date & clock
    final List<({VenueSlotModel slot, bool isAvailable, String status})> evaluatedSlots = [];
    int availableCount = 0;

    final venueNow = BookingTimeUtils.getVenueLocalNow(
      utcOffsetMinutes: widget.venue.utcOffsetMinutes,
      serverClockSkewMs: _venueRepo.serverClockSkewMs,
    );
    final String venueTodayStr = BookingTimeUtils.formatDateYmd(venueNow);
    final String selectedDateStr = _formatDateString(_selectedDate);
    final bool isSelectedDateToday = selectedDateStr == venueTodayStr;
    final bool isSelectedDatePast = selectedDateStr.compareTo(venueTodayStr) < 0;
    final int venueCurrentMinutes = venueNow.hour * 60 + venueNow.minute;

    for (final s in slots) {
      final slotStartMin = BookingTimeUtils.parseTimeToMinutes(s.startTime);
      // Exclude past dates & past / already-started / in-progress slots for today
      if (isSelectedDatePast ||
          (isSelectedDateToday && slotStartMin <= venueCurrentMinutes)) {
        continue;
      }

      final status = VenueRepository.evaluateIntervalStatus(
        granularSlots: slots,
        startTime: s.startTime,
        durationMinutes: _selectedDurationMinutes,
        closeMinutes: opHours.closeMinutes,
      );
      final isAvailable = status == 'AVAILABLE';
      if (isAvailable) availableCount++;
      evaluatedSlots.add((slot: s, isAvailable: isAvailable, status: status));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          title: 'AVAILABLE START TIMES',
          trailing: Text(
            availableCount > 0 ? '$availableCount available' : 'None available',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: availableCount > 0 ? const Color(0xFF64748B) : const Color(0xFFEF4444),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                _selectedStartTime == null
                    ? 'Select a start time for your ${_formatDurationLabel(_selectedDurationMinutes)} session'
                    : 'Selected: $_selectedStartTime – ${BookingTimeUtils.calculateEndTime(_selectedStartTime!, _selectedDurationMinutes)} (${BookingTimeUtils.formatDurationCompact(_selectedDurationMinutes)})',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: _selectedStartTime != null ? FontWeight.w600 : FontWeight.w500,
                  color: _selectedStartTime != null ? AppColors.primary : const Color(0xFF64748B),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_selectedStartTime != null)
              GestureDetector(
                onTap: _clearSelection,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  margin: const EdgeInsets.only(left: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFFECACA), width: 0.8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.close_rounded, size: 12, color: Color(0xFFEF4444)),
                      SizedBox(width: 3),
                      Text(
                        'Clear',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        if (evaluatedSlots.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
            decoration: BoxDecoration(
              color: context.toliiSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.toliiBorder, width: 1.0),
            ),
            child: Column(
              children: [
                const Icon(Icons.schedule_outlined, size: 28, color: Color(0xFF94A3B8)),
                const SizedBox(height: 8),
                Text(
                  isSelectedDateToday
                      ? 'No remaining slots for today'
                      : 'No available slots for ${_formatDurationLabel(_selectedDurationMinutes)}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isSelectedDateToday
                      ? 'All time slots for today have concluded. Please select tomorrow or another upcoming date.'
                      : 'Try choosing a different court or another date.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: context.toliiTextSecondary,
                  ),
                ),
              ],
            ),
          )
        else ...[
          if (availableCount == 0)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFFDC2626)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'All remaining slots for this duration are booked, on hold, or blocked. Try another duration or date.',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF991B1B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: evaluatedSlots.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              mainAxisExtent: 48,
            ),
            itemBuilder: (context, index) {
              final item = evaluatedSlots[index];
              final time = item.slot.startTime;
              final isSelected = time == _selectedStartTime || time == _selectedEndTime;
              final isAvailable = item.isAvailable;

              // Determine if this slot falls within the selected range (between start and end)
              final bool isInRange = _isSlotInRange(
                slotTime: time,
                allSlots: evaluatedSlots.map((e) => e.slot.startTime).toList(),
              );

              return _buildStartTimeButton(
                time: time,
                isSelected: isSelected,
                isAvailable: isAvailable,
                status: item.status,
                isInRange: isInRange,
              );
            },
          ),
        ],
      ],
    );
  }

  /// Returns true if [slotTime] is strictly between selected start and end time (not including start itself)
  /// Used to paint the "range" highlight in the time grid (ss2 calendar range style).
  bool _isSlotInRange({
    required String slotTime,
    required List<String> allSlots,
  }) {
    if (_selectedStartTime == null || _selectedEndTime == null) return false;
    if (slotTime == _selectedStartTime || slotTime == _selectedEndTime) return false;

    final startIdx = allSlots.indexOf(_selectedStartTime!);
    final endIdx = allSlots.indexOf(_selectedEndTime!);
    final slotIdx = allSlots.indexOf(slotTime);

    if (startIdx < 0 || slotIdx < 0) return false;

    // If endTime is in slots list (granular matches), use index comparison
    if (endIdx >= 0) {
      return slotIdx > startIdx && slotIdx < endIdx;
    }

    // Fallback: compare by time string parsing (HH:MM AM/PM)
    final startMins = _parseTimeToMinutes(_selectedStartTime!);
    final endMins = _parseTimeToMinutes(_selectedEndTime!);
    final slotMins = _parseTimeToMinutes(slotTime);
    if (startMins < 0 || endMins < 0 || slotMins < 0) return false;
    return slotMins > startMins && slotMins < endMins;
  }

  /// Parse "HH:MM AM/PM" to total minutes since midnight
  int _parseTimeToMinutes(String time) {
    try {
      final cleaned = time.trim().toUpperCase();
      final isPM = cleaned.endsWith('PM');
      final isAM = cleaned.endsWith('AM');
      final timePart = cleaned.replaceAll('AM', '').replaceAll('PM', '').trim();
      final parts = timePart.split(':');
      if (parts.length != 2) return -1;
      int h = int.parse(parts[0]);
      final m = int.parse(parts[1]);
      if (isAM && h == 12) h = 0;
      if (isPM && h != 12) h += 12;
      return h * 60 + m;
    } catch (_) {
      return -1;
    }
  }

  Widget _buildStartTimeButton({
    required String time,
    required bool isSelected,
    required bool isAvailable,
    required String status,
    bool isInRange = false,
  }) {
    Color backgroundColor;
    Color borderColor;
    Color textColor;
    FontWeight fontWeight;
    List<BoxShadow> shadows = [];

    final bool isBooked = status == 'BOOKED';
    final bool isHeld = status == 'HELD' || status == 'TEMPORARILY_LOCKED';
    final bool isBlocked = status == 'BLOCKED' || status == 'HOLIDAY';

    if (isSelected) {
      backgroundColor = AppColors.primary;
      borderColor = AppColors.primary;
      textColor = Colors.white;
      fontWeight = FontWeight.w700;
      shadows = const [
        BoxShadow(
          color: Color(0x28063E9E),
          blurRadius: 6,
          offset: Offset(0, 2),
        ),
      ];
    } else if (isInRange) {
      // Range highlight (between start and end time - calendar range selection style)
      backgroundColor = const Color(0xFFDCEBFE); // soft blue fill
      borderColor = const Color(0xFF93C5FD);     // sky blue border
      textColor = const Color(0xFF063E9E);       // primary navy blue
      fontWeight = FontWeight.w700;
    } else if (isBooked) {
      // Booked / Slot Filled - styled clearly in Red
      backgroundColor = const Color(0xFFFEF2F2); // soft red fill
      borderColor = const Color(0xFFFCA5A5);     // red border
      textColor = const Color(0xFFDC2626);       // crimson red text
      fontWeight = FontWeight.w700;
    } else if (isHeld) {
      backgroundColor = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFFDE68A);
      textColor = const Color(0xFFD97706);
      fontWeight = FontWeight.w600;
    } else if (isBlocked) {
      backgroundColor = const Color(0xFFE2E8F0);
      borderColor = const Color(0xFFCBD5E1);
      textColor = const Color(0xFF64748B);
      fontWeight = FontWeight.w600;
    } else if (isAvailable) {
      backgroundColor = Colors.white;
      borderColor = const Color(0xFFE2E8F0);
      textColor = const Color(0xFF0F172A);
      fontWeight = FontWeight.w600;
    } else {
      backgroundColor = const Color(0xFFF1F5F9);
      borderColor = const Color(0xFFE2E8F0);
      textColor = const Color(0xFF94A3B8);
      fontWeight = FontWeight.w500;
    }

    return GestureDetector(
      onTap: () => _onStartTimeSelected(time, isAvailable, status),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: (isSelected || isInRange) ? 1.5 : 1.0),
          boxShadow: shadows,
        ),
        child: isBooked
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    time,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                      letterSpacing: -0.2,
                      decoration: TextDecoration.lineThrough,
                      decorationColor: const Color(0xFFEF4444),
                    ),
                  ),
                  const SizedBox(height: 1),
                  const Text(
                    'Slot Filled',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFEF4444),
                      letterSpacing: 0.1,
                    ),
                  ),
                ],
              )
            : isHeld
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        time,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 1),
                      const Text(
                        'On Hold',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFD97706),
                          letterSpacing: 0.1,
                        ),
                      ),
                    ],
                  )
                : isBlocked
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: textColor,
                              letterSpacing: -0.2,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Blocked',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: context.toliiTextSecondary,
                              letterSpacing: 0.1,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        time,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: fontWeight,
                          color: textColor,
                          letterSpacing: -0.2,
                          decoration: (!isAvailable && !isSelected && !isInRange) ? TextDecoration.lineThrough : null,
                          decorationColor: const Color(0xFFCBD5E1),
                        ),
                      ),
      ),
    );
  }

  // ==========================================
  // SECTION E: STICKY BOOKING SUMMARY ("Continue")
  // ==========================================
  Widget _buildStickyFooter(double bottomInset) {
    final hasSelection = _selectedSlot != null;
    final displayStart = _selectedSlot?.startTime;
    final displayEnd = _selectedSlot?.endTime;
    final totalPaise = BookingTimeUtils.calculateCourtPricePaise(
      hourlyRatePaise: _selectedCourt.hourlyRatePaise,
      durationMinutes: _selectedDurationMinutes,
    );
    final totalRupees = (totalPaise / 100).toInt();

    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottomInset),
      decoration: BoxDecoration(
        color: context.toliiSurface,
        border: Border(
          top: BorderSide(color: Color(0xFFF1F5F9), width: 1.0),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 10,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: Row(
        children: [
          // Left: Booking details summary & price
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!hasSelection) ...[
                  Text(
                    'Select a start time',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.toliiTextPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_formatDurationLabel(_selectedDurationMinutes)} · ₹$totalRupees · ${_selectedCourt.name}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: context.toliiTextSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ] else ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          '$displayStart – $displayEnd',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: context.toliiTextPrimary,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '(${BookingTimeUtils.formatDurationCompact(_selectedDurationMinutes)})',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: context.toliiTextSecondary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: _clearSelection,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'Clear',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '₹$totalRupees',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '· ${_selectedCourt.name}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: context.toliiTextSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 14),

          // Right: Primary "Continue" Action
          GestureDetector(
            onTap: hasSelection ? _proceedToReview : null,
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 26),
              decoration: BoxDecoration(
                color: hasSelection ? AppColors.primary : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Text(
                'Continue',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: hasSelection ? Colors.white : const Color(0xFF94A3B8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
