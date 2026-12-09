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

  final double initialZoom;
  final ValueChanged<String>? onLocationStatusChanged;
  final ValueChanged<bool?>? onWithinSchoolRadiusChanged;

  @override
  State<SchoolLocationMap> createState() => _SchoolLocationMapState();
}

class _SchoolLocationMapState extends State<SchoolLocationMap> {
  final flutter_map.MapController _mapController = flutter_map.MapController();
  osm.LatLng? _currentLocation;
  String? _lastFocusKey;
  bool _recenterScheduled = false;
  bool _isLoadingLocation = true;
  String? _locationError;

  osm.LatLng get _activeSchoolLocation {
    final cfg = AuthService.instance.schoolConfig;
    return osm.LatLng(cfg.latitude, cfg.longitude);
  }

  double get _activeRadiusMeters =>
      AuthService.instance.schoolConfig.radiusMeters;

  /// Memfokuskan peta ke titik sekolah dari konfigurasi admin
  /// (`GET /api/school/config`). Bila posisi GPS siswa cukup dekat, kedua titik
  /// di-fit sekaligus; jika jauh, peta tetap fokus ke titik sekolah dari admin.
  /// Dipanggil ulang setiap kali koordinat berubah.
  void _scheduleRecenter(osm.LatLng school, {osm.LatLng? student}) {
    if (_recenterScheduled) return;

    var includeStudent = false;
    if (student != null) {
      final distance = Geolocator.distanceBetween(
        school.latitude,
        school.longitude,
        student.latitude,
        student.longitude,
      );
      includeStudent = distance <= 1500;
    }

    final key = includeStudent
        ? '${school.latitude},${school.longitude}|${student!.latitude},${student.longitude}'
        : '${school.latitude},${school.longitude}';
    if (key == _lastFocusKey) return;
    _lastFocusKey = key;
    _recenterScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _recenterScheduled = false;
      if (!mounted) return;
      try {
        if (includeStudent && student != null) {
          _mapController.fitCamera(
            flutter_map.CameraFit.coordinates(
              coordinates: [school, student],
              padding: const EdgeInsets.all(44),
              maxZoom: widget.initialZoom,
              minZoom: 12,
            ),
          );
        } else {
          _mapController.move(school, widget.initialZoom);
        }
      } catch (_) {
        // Controller belum siap; percobaan berikutnya akan memindahkan peta.
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refreshConfigAndLocate();
    });
  }

  /// Ambil konfigurasi sekolah terbaru (lokasi & radius dari dashboard admin)
  /// sebelum mendeteksi GPS, supaya peta selalu mengikuti pengaturan admin.
  Future<void> _refreshConfigAndLocate() async {
    try {
      await AuthService.instance.fetchSchoolConfig();
    } catch (_) {
      // Offline / gagal: pakai konfigurasi terakhir yang sudah dimuat.
    }
    if (!mounted) return;
    await _loadCurrentLocation();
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

      // Fokuskan peta ke titik sekolah dari admin (dan posisi siswa bila ada)
      // sehingga perubahan lokasi di dashboard admin selalu terlihat.
      _scheduleRecenter(
        osm.LatLng(schoolLat, schoolLng),
        student: currentLocation,
      );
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

    // Ikuti perubahan lokasi dari dashboard admin, termasuk saat koordinat
    // diperbarui setelah layar ini terbuka.
    _scheduleRecenter(schoolLocation, student: userLoc);

    return Stack(
      fit: StackFit.expand,
      children: [
        flutter_map.FlutterMap(
          mapController: _mapController,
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
