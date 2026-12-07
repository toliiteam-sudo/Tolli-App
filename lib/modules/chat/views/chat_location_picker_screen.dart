import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../../constants/app_colors.dart';
import '../../../services/deep_link_service.dart';
import '../models/chat_module_models.dart';

/// Interactive map screen to pick an exact GPS/map location to share in chat or open in Google Maps.
class ChatLocationPickerScreen extends StatefulWidget {
  final ChatLocationData? viewOnlyLocation;
  final LatLng? initialCenter;
  final String? defaultLabel;

  const ChatLocationPickerScreen({
    super.key,
    this.viewOnlyLocation,
    this.initialCenter,
    this.defaultLabel,
  });

  static Future<ChatLocationData?> pickLocation(
    BuildContext context, {
    LatLng? initialCenter,
    String? defaultLabel,
  }) {
    return Navigator.of(context).push<ChatLocationData>(
      MaterialPageRoute(
        builder: (_) => ChatLocationPickerScreen(
          initialCenter: initialCenter,
          defaultLabel: defaultLabel,
        ),
      ),
    );
  }

  static Future<void> viewLocation(BuildContext context, ChatLocationData location) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatLocationPickerScreen(viewOnlyLocation: location),
      ),
    );
  }

  @override
  State<ChatLocationPickerScreen> createState() => _ChatLocationPickerScreenState();
}

class _ChatLocationPickerScreenState extends State<ChatLocationPickerScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _labelController = TextEditingController();
  late LatLng _selectedPoint;
  bool _locating = false;
  bool _hasExactGps = false;
  bool _gpsNeedsSettings = false;
  String _gpsStatusText = 'Fetching exact GPS location...';

  bool get _isViewOnly => widget.viewOnlyLocation != null;

  @override
  void initState() {
    super.initState();
    if (_isViewOnly) {
      _selectedPoint = LatLng(
        widget.viewOnlyLocation!.latitude,
        widget.viewOnlyLocation!.longitude,
      );
      _labelController.text = widget.viewOnlyLocation!.name;
      _hasExactGps = true;
    } else {
      _selectedPoint = widget.initialCenter ?? const LatLng(21.7645, 72.1519);
      _labelController.text = widget.defaultLabel ?? 'Current Location';
      _tryFetchGps();
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _tryFetchGps() async {
    setState(() {
      _locating = true;
      _gpsNeedsSettings = false;
      _gpsStatusText = 'Fetching exact GPS location...';
    });
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        if (mounted) {
          setState(() {
            _gpsNeedsSettings = true;
            _gpsStatusText = 'GPS is turned off. Enable location or tap the map.';
          });
        }
        return;
      }

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _gpsNeedsSettings = perm == LocationPermission.deniedForever;
            _gpsStatusText = 'Location permission denied. Allow permission or tap the map.';
          });
        }
        return;
      }

      // Snap immediately using cached GPS if available, then refine to best accuracy
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null && mounted && !_hasExactGps) {
        setState(() {
          _selectedPoint = LatLng(lastKnown.latitude, lastKnown.longitude);
        });
        _mapController.move(_selectedPoint, 16.5);
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted) return;
      final accMeters = pos.accuracy.round();
      setState(() {
        _selectedPoint = LatLng(pos.latitude, pos.longitude);
        _hasExactGps = true;
        _gpsStatusText = 'Exact GPS locked (±${accMeters}m)';
        if (_labelController.text.trim().isEmpty || _labelController.text.trim() == 'Meetup Spot') {
          _labelController.text = 'Current Location';
        }
      });
      _mapController.move(_selectedPoint, 17.0);
    } catch (_) {
      if (mounted) {
        setState(() {
          _gpsStatusText = 'Could not lock exact GPS. Tap map to adjust pin.';
        });
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _openGoogleMaps(LatLng point, String label) async {
    HapticFeedback.lightImpact();
    final opened = await DeepLinkService.openInGoogleMaps(
      latitude: point.latitude,
      longitude: point.longitude,
      label: label,
    );
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps on this device.')),
      );
    }
  }

  void _confirmSelection() {
    HapticFeedback.mediumImpact();
    final name = _labelController.text.trim().isNotEmpty
        ? _labelController.text.trim()
        : 'Current Location';
    Navigator.of(context).pop(
      ChatLocationData(
        latitude: _selectedPoint.latitude,
        longitude: _selectedPoint.longitude,
        name: name,
        address:
            '${_selectedPoint.latitude.toStringAsFixed(6)}, ${_selectedPoint.longitude.toStringAsFixed(6)}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          _isViewOnly ? widget.viewOnlyLocation!.name : 'Share Exact Location',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17),
        ),
        actions: [
          if (!_isViewOnly)
            IconButton(
              tooltip: 'Use Exact GPS',
              onPressed: _locating ? null : _tryFetchGps,
              icon: _locating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.my_location_rounded, color: Colors.white),
            ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _selectedPoint,
              initialZoom: _isViewOnly ? 16.5 : 15.5,
              onTap: _isViewOnly
                  ? null
                  : (_, latLng) {
                      setState(() {
                        _selectedPoint = latLng;
                        _hasExactGps = true;
                        _gpsStatusText = 'Pinned location selected';
                      });
                    },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.tolii.app',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _selectedPoint,
                    width: 44,
                    height: 44,
                    child: const Icon(
                      Icons.location_on_rounded,
                      size: 40,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (!_isViewOnly)
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: GestureDetector(
                onTap: _gpsNeedsSettings ? Geolocator.openLocationSettings : _tryFetchGps,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: _hasExactGps ? const Color(0xFF0F172A) : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _hasExactGps ? Icons.gps_fixed_rounded : Icons.gps_not_fixed_rounded,
                        size: 18,
                        color: _hasExactGps ? const Color(0xFF38BDF8) : AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _gpsStatusText,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _hasExactGps ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: MediaQuery.of(context).padding.bottom + 16,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: _isViewOnly
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          widget.viewOnlyLocation!.name,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_selectedPoint.latitude.toStringAsFixed(6)}, ${_selectedPoint.longitude.toStringAsFixed(6)}',
                          style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () => _openGoogleMaps(
                                  _selectedPoint,
                                  widget.viewOnlyLocation!.name,
                                ),
                                icon: const Icon(Icons.directions_rounded, size: 18, color: Colors.white),
                                label: const Text(
                                  'Open in Google Maps',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () {
                                final coords =
                                    '${_selectedPoint.latitude.toStringAsFixed(6)}, ${_selectedPoint.longitude.toStringAsFixed(6)}';
                                Clipboard.setData(ClipboardData(text: coords));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Coordinates copied: $coords')),
                                );
                              },
                              child: const Icon(Icons.copy_rounded, size: 18, color: Color(0xFF334155)),
                            ),
                          ],
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _labelController,
                          maxLength: 60,
                          decoration: InputDecoration(
                            labelText: 'Location Name',
                            hintText: 'e.g. Current Location or Turf Gate',
                            counterText: '',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${_selectedPoint.latitude.toStringAsFixed(6)}, ${_selectedPoint.longitude.toStringAsFixed(6)} · Tap map to adjust pin',
                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 10),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _confirmSelection,
                          icon: const Icon(Icons.send_rounded, size: 18, color: Colors.white),
                          label: const Text(
                            'Send Exact Location in Chat',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
