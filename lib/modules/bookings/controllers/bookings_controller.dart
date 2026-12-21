import 'package:flutter/foundation.dart';
import '../models/booking_models.dart';
import '../services/bookings_api_service.dart';

/// MVC Controller managing user bookings list, refresh, and cancellation (Module 3).
class BookingsController extends ChangeNotifier {
  static final BookingsController _instance = BookingsController._internal();
  factory BookingsController() => _instance;
  static BookingsController get instance => _instance;

  BookingsApiService _apiService;
  List<BookingModel> _bookings = const [];
  bool _isLoading = false;
  bool _hasLoadedOnce = false;
  String? _errorMessage;

  BookingsController._internal() : _apiService = BookingsApiService();

  @visibleForTesting
  void configureForTest({BookingsApiService? apiService}) {
    if (apiService != null) _apiService = apiService;
    _bookings = const [];
    _isLoading = false;
    _hasLoadedOnce = false;
    _errorMessage = null;
  }

  List<BookingModel> get bookings => _bookings;
  bool get isLoading => _isLoading;
  bool get hasLoadedOnce => _hasLoadedOnce;
  String? get errorMessage => _errorMessage;

  Future<void> loadMyBookings() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final list = await _apiService.getMyBookings();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _bookings = list;
      _hasLoadedOnce = true;
    } catch (e) {
      debugPrint('[BookingsController] loadMyBookings error: $e');
      _errorMessage = 'Unable to load bookings. Please check your connection.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<BookingModel?> refreshBooking(String bookingId) async {
    try {
      final updated = await _apiService.getBookingById(bookingId);
      if (updated != null) {
        final idx = _bookings.indexWhere((b) => b.bookingId == bookingId);
        if (idx >= 0) {
          final copy = List<BookingModel>.from(_bookings);
          copy[idx] = updated;
          _bookings = copy;
        } else {
          _bookings = [updated, ..._bookings];
        }
        notifyListeners();
      }
      return updated;
    } catch (e) {
      debugPrint('[BookingsController] refreshBooking warning: $e');
      return null;
    }
  }

  Future<CancelBookingResponse> cancelBooking(String bookingId) async {
    final res = await _apiService.cancelBooking(bookingId);
    if (res.success && res.booking != null) {
      final idx = _bookings.indexWhere((b) => b.bookingId == bookingId);
      if (idx >= 0) {
        final copy = List<BookingModel>.from(_bookings);
        copy[idx] = res.booking!;
        _bookings = copy;
        notifyListeners();
      } else {
        await loadMyBookings();
      }
    }
    return res;
  }

  void clear() {
    _bookings = const [];
    _isLoading = false;
    _hasLoadedOnce = false;
    _errorMessage = null;
    notifyListeners();
  }
}
