import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as flutter_map;
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as google_maps;
import 'package:latlong2/latlong.dart' as osm;

import '../services/auth_service.dart';
import '../utils/colors.dart';

class SchoolLocationMap extends StatefulWidget {
  const SchoolLocationMap({
    super.key,
    required this.initialZoom,
    this.onLocationStatusChanged,
    this.onWithinSchoolRadiusChanged,
  });

  static const google_maps.LatLng schoolLocation = google_maps.LatLng(
    -7.8959,
    112.6693,
  );
  static const double attendanceRadiusMeters = 15;

  final double initialZoom;
  final ValueChanged<String>? onLocationStatusChanged;
  final ValueChanged<bool?>? onWithinSchoolRadiusChanged;

  @override
  State<SchoolLocationMap> createState() => _SchoolLocationMapState();
}

class _SchoolLocationMapState extends State<SchoolLocationMap> {
  google_maps.GoogleMapController? _mapController;
  google_maps.LatLng? _currentLocation;
  bool _hasLocationPermission = false;
  bool _isLoadingLocation = true;
  String? _locationError;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  google_maps.LatLng get _activeSchoolLocation {
    final cfg = AuthService.instance.schoolConfig;
    return google_maps.LatLng(cfg.latitude, cfg.longitude);
  }

  double get _activeRadiusMeters =>
      AuthService.instance.schoolConfig.radiusMeters;

  @override
  void initState() {
    super.initState();
    _loadCurrentLocation();
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentLocation() async {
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
        _applySimulatedSchoolPosition(schoolLat, schoolLng, radiusM);
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _applySimulatedSchoolPosition(schoolLat, schoolLng, radiusM);
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 8),
      );
      if (!mounted) return;

      final currentLocation = google_maps.LatLng(
        position.latitude,
        position.longitude,
      );
      final distanceToSchool = Geolocator.distanceBetween(
        currentLocation.latitude,
        currentLocation.longitude,
        schoolLat,
        schoolLng,
      );
      final withinRadius = distanceToSchool <= radiusM;

      setState(() {
        _currentLocation = currentLocation;
        _hasLocationPermission = true;
        _isLoadingLocation = false;
      });
      widget.onLocationStatusChanged?.call(
        withinRadius
            ? 'Dalam radius sekolah (${distanceToSchool.round()}m / maks. ${radiusM.round()}m)'
            : 'Di luar radius sekolah (${distanceToSchool.round()}m / maks. ${radiusM.round()}m)',
      );
      widget.onWithinSchoolRadiusChanged?.call(withinRadius);
      await _mapController?.animateCamera(
        google_maps.CameraUpdate.newLatLngZoom(
          currentLocation,
          widget.initialZoom,
        ),
      );
    } catch (_) {
      _applySimulatedSchoolPosition(schoolLat, schoolLng, radiusM);
    }
  }

  void _applySimulatedSchoolPosition(
    double schoolLat,
    double schoolLng,
    double radiusM,
  ) {
    if (!mounted) return;
    final simulated = google_maps.LatLng(schoolLat, schoolLng);
    setState(() {
      _currentLocation = simulated;
      _hasLocationPermission = false;
      _isLoadingLocation = false;
      _locationError = null;
    });
    widget.onLocationStatusChanged?.call(
      'Titik geofence sekolah aktif • Radius ${radiusM.round()}m',
    );
    widget.onWithinSchoolRadiusChanged?.call(true);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (context, _) {
        if (_isAndroid) return _buildGoogleMap();
        return _buildOpenStreetMap();
      },
    );
  }

  Widget _buildGoogleMap() {
    final schoolPos = _activeSchoolLocation;
    final radiusM = _activeRadiusMeters;
    final initialTarget = _currentLocation ?? schoolPos;

    return Stack(
      fit: StackFit.expand,
      children: [
        google_maps.GoogleMap(
          initialCameraPosition: google_maps.CameraPosition(
            target: initialTarget,
            zoom: widget.initialZoom,
          ),
          onMapCreated: (controller) {
            _mapController = controller;
            final location = _currentLocation;
            if (location != null) {
              controller.animateCamera(
                google_maps.CameraUpdate.newLatLngZoom(
                  location,
                  widget.initialZoom,
                ),
              );
            }
          },
          myLocationEnabled: _hasLocationPermission,
          myLocationButtonEnabled: _hasLocationPermission,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
          circles: {
            google_maps.Circle(
              circleId: const google_maps.CircleId('school_attendance_radius'),
              center: schoolPos,
              radius: radiusM,
              fillColor: AppColors.primary.withValues(alpha: 0.16),
              strokeColor: AppColors.primary,
              strokeWidth: 2,
            ),
          },
          markers: {
            google_maps.Marker(
              markerId: const google_maps.MarkerId('school'),
              position: schoolPos,
              infoWindow: google_maps.InfoWindow(
                title: AuthService.instance.schoolConfig.schoolName,
              ),
              icon: google_maps.BitmapDescriptor.defaultMarkerWithHue(
                google_maps.BitmapDescriptor.hueGreen,
              ),
            ),
          },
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

  Widget _buildOpenStreetMap() {
    final cfg = AuthService.instance.schoolConfig;
    final schoolLocation = osm.LatLng(cfg.latitude, cfg.longitude);
    final userLoc = _currentLocation != null
        ? osm.LatLng(_currentLocation!.latitude, _currentLocation!.longitude)
        : schoolLocation;

    return Stack(
      children: [
        flutter_map.FlutterMap(
          options: flutter_map.MapOptions(
            initialCenter: schoolLocation,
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
                if (_currentLocation != null)
                  flutter_map.Marker(
                    point: userLoc,
                    width: 28,
                    height: 28,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF1976D2),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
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
      ],
    );
  }
}
