import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as flutter_map;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' as osm;

import '../services/auth_service.dart';
import '../utils/colors.dart';
import 'permission_request_dialog.dart';

class SchoolLocationMap extends StatefulWidget {
  const SchoolLocationMap({
    super.key,
    required this.initialZoom,
    this.onLocationStatusChanged,
    this.onWithinSchoolRadiusChanged,
  });

  static const osm.LatLng schoolLocation = osm.LatLng(-7.8959, 112.6693);
  static const double attendanceRadiusMeters = 100;

  final double initialZoom;
  final ValueChanged<String>? onLocationStatusChanged;
  final ValueChanged<bool?>? onWithinSchoolRadiusChanged;

  @override
  State<SchoolLocationMap> createState() => _SchoolLocationMapState();
}

class _SchoolLocationMapState extends State<SchoolLocationMap> {
  final flutter_map.MapController _mapController = flutter_map.MapController();
  osm.LatLng? _currentLocation;
  bool _isLoadingLocation = true;
  String? _locationError;

  osm.LatLng get _activeSchoolLocation {
    final cfg = AuthService.instance.schoolConfig;
    return osm.LatLng(cfg.latitude, cfg.longitude);
  }

  double get _activeRadiusMeters =>
      AuthService.instance.schoolConfig.radiusMeters;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadCurrentLocation();
    });
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentLocation() async {
    final allowed = await AppPermissionDialog.request(
      context,
      type: AppPermissionType.location,
    );
    if (!mounted) return;
    if (!allowed) {
      _setLocationError(
        'Izin akses lokasi ditolak. Izinkan GPS untuk mendeteksi posisi Anda.',
      );
      return;
    }

    setState(() {
      _isLoadingLocation = true;
      _locationError = null;
    });

    final schoolPos = _activeSchoolLocation;
    final schoolLat = schoolPos.latitude;
    final schoolLng = schoolPos.longitude;
    final radiusM = _activeRadiusMeters;

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _setLocationError(
          'GPS belum menyala. Aktifkan GPS untuk mendeteksi lokasi.',
        );
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _setLocationError(
          'Izin akses lokasi ditolak. Izinkan GPS untuk melanjutkan.',
        );
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 8),
      );
      if (!mounted) return;

      final currentLocation = osm.LatLng(position.latitude, position.longitude);
      final distanceToSchool = Geolocator.distanceBetween(
        currentLocation.latitude,
        currentLocation.longitude,
        schoolLat,
        schoolLng,
      );
      final withinRadius = distanceToSchool <= radiusM;

      setState(() {
        _currentLocation = currentLocation;
        _isLoadingLocation = false;
      });
      widget.onLocationStatusChanged?.call(
        withinRadius
            ? 'Dalam radius sekolah (${distanceToSchool.round()}m / maks. ${radiusM.round()}m)'
            : 'Di luar radius sekolah (${distanceToSchool.round()}m / maks. ${radiusM.round()}m)',
      );
      widget.onWithinSchoolRadiusChanged?.call(withinRadius);

      try {
        _mapController.move(currentLocation, widget.initialZoom);
      } catch (_) {}
    } catch (_) {
      _setLocationError(
        'Gagal mendapatkan lokasi GPS. Pastikan GPS perangkat menyala.',
      );
    }
  }

  void _setLocationError(String message) {
    if (!mounted) return;
    setState(() {
      _currentLocation = null;
      _isLoadingLocation = false;
      _locationError = message;
    });
    widget.onLocationStatusChanged?.call(message);
    widget.onWithinSchoolRadiusChanged?.call(false);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (context, _) => _buildOpenStreetMap(),
    );
  }

  Widget _buildOpenStreetMap() {
    final cfg = AuthService.instance.schoolConfig;
    final schoolLocation = osm.LatLng(cfg.latitude, cfg.longitude);
    final userLoc = _currentLocation;

    return Stack(
      fit: StackFit.expand,
      children: [
        flutter_map.FlutterMap(
          mapController: _mapController,
          options: flutter_map.MapOptions(
            initialCenter: userLoc ?? schoolLocation,
            initialZoom: widget.initialZoom,
          ),
          children: [
            flutter_map.TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.m_class',
            ),
            flutter_map.CircleLayer(
              circles: [
                flutter_map.CircleMarker(
                  point: schoolLocation,
                  radius: cfg.radiusMeters,
                  useRadiusInMeter: true,
                  color: AppColors.primary.withValues(alpha: 0.16),
                  borderColor: AppColors.primary,
                  borderStrokeWidth: 2,
                ),
              ],
            ),
            flutter_map.MarkerLayer(
              markers: [
                flutter_map.Marker(
                  point: schoolLocation,
                  width: 40,
                  height: 48,
                  child: Tooltip(
                    message: cfg.schoolName,
                    child: const Icon(
                      Icons.location_on,
                      color: AppColors.primary,
                      size: 40,
                    ),
                  ),
                ),
                if (userLoc != null)
                  flutter_map.Marker(
                    point: userLoc,
                    width: 28,
                    height: 28,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF1976D2),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            flutter_map.SimpleAttributionWidget(
              alignment: Alignment.topRight,
              backgroundColor: Colors.white.withValues(alpha: 0.85),
              source: const Text(
                'OpenStreetMap contributors',
                style: TextStyle(fontSize: 10),
              ),
            ),
          ],
        ),
        if (_isLoadingLocation)
          const ColoredBox(
            color: Color(0x55FFFFFF),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (_locationError != null)
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              elevation: 3,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.location_off_outlined,
                      color: AppColors.error,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _locationError!,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _loadCurrentLocation,
                      tooltip: 'Coba deteksi lokasi lagi',
                      icon: const Icon(Icons.refresh, color: AppColors.primary),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
