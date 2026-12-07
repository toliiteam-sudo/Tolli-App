import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../../constants/app_colors.dart';
import '../models/chat_module_models.dart';

/// Interactive map screen to pick a location to share in chat or inspect a received location pin.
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
    } else {
      _selectedPoint = widget.initialCenter ?? const LatLng(21.7645, 72.1519); // Bhavnagar default
      _labelController.text = widget.defaultLabel ?? 'Meetup Spot';
      _tryFetchGps();
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _tryFetchGps() async {
    setState(() => _locating = true);
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 6),
          ),
        );
        if (!mounted) return;
        setState(() {
          _selectedPoint = LatLng(pos.latitude, pos.longitude);
        });
        _mapController.move(_selectedPoint, 16.0);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _confirmSelection() {
    HapticFeedback.mediumImpact();
    final name = _labelController.text.trim().isNotEmpty
        ? _labelController.text.trim()
        : 'Shared Location';
    Navigator.of(context).pop(
      ChatLocationData(
        latitude: _selectedPoint.latitude,
        longitude: _selectedPoint.longitude,
        name: name,
        address:
            'Lat ${_selectedPoint.latitude.toStringAsFixed(5)}, Lng ${_selectedPoint.longitude.toStringAsFixed(5)}',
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
          _isViewOnly ? (widget.viewOnlyLocation!.name) : 'Share Location',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17),
        ),
        actions: [
          if (!_isViewOnly)
            IconButton(
              tooltip: 'Use Current GPS',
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
              initialZoom: 15.5,
              onTap: _isViewOnly
                  ? null
                  : (_, latLng) {
                      setState(() => _selectedPoint = latLng);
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
                          '${_selectedPoint.latitude.toStringAsFixed(5)}, ${_selectedPoint.longitude.toStringAsFixed(5)}',
                          style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            final coords =
                                '${_selectedPoint.latitude.toStringAsFixed(6)}, ${_selectedPoint.longitude.toStringAsFixed(6)}';
                            Clipboard.setData(ClipboardData(text: coords));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Coordinates copied: $coords')),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 17, color: Colors.white),
                          label: const Text(
                            'Copy Coordinates',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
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
                            hintText: 'e.g. Gate 2 Parking or Turf Entrance',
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
                          'Tap anywhere on map to adjust pin · ${_selectedPoint.latitude.toStringAsFixed(4)}, ${_selectedPoint.longitude.toStringAsFixed(4)}',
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
                            'Send Location in Chat',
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
