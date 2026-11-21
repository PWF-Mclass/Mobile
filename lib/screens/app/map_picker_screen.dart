import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../services/auth_service.dart';
import '../../utils/colors.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/school_location_map.dart';

class MapPickerScreen extends StatefulWidget {
  const MapPickerScreen({super.key});

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  bool? _withinSchoolRadius;
  bool _isConfirming = false;

  Future<void> _confirmLocation() async {
    if (_isConfirming) return;
    setState(() => _isConfirming = true);
    try {
      final gps = await AuthService.instance.resolveCurrentGpsPosition();
      final cfg = AuthService.instance.schoolConfig;
      final dist = Geolocator.distanceBetween(
        gps.latitude,
        gps.longitude,
        cfg.latitude,
        cfg.longitude,
      );
      if (!mounted) return;
      setState(() => _isConfirming = false);

      if (dist > cfg.radiusMeters) {
        setState(() => _withinSchoolRadius = false);
        AppSnackBar.show(
          context,
          'Lokasi Anda berada di luar radius sekolah (${dist.round()}m / maks. ${cfg.radiusMeters.round()}m).',
          isError: true,
        );
        return;
      }

      Navigator.pop(
        context,
        'Dalam radius sekolah (${dist.round()}m / maks. ${cfg.radiusMeters.round()}m)',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isConfirming = false);
      AppSnackBar.show(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isConfirming = false);
      AppSnackBar.show(
        context,
        'Gagal memverifikasi titik GPS perangkat.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lokasi Presensi'),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.primary,
        elevation: 0,
      ),
      body: Stack(
        children: [
          SchoolLocationMap(
            initialZoom: 17,
            onWithinSchoolRadiusChanged: (withinRadius) {
              if (mounted && _withinSchoolRadius != withinRadius) {
                setState(() => _withinSchoolRadius = withinRadius);
              }
            },
          ),

          // ==== TOMBOL KONFIRMASI ====
          Positioned(
            bottom: 30,
            left: 20,
            right: 20,
            child: ElevatedButton(
              onPressed: (_withinSchoolRadius == true && !_isConfirming)
                  ? _confirmLocation
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                _withinSchoolRadius == true
                    ? 'Konfirmasi Lokasi'
                    : _withinSchoolRadius == false
                    ? 'Kamu di luar radius sekolah'
                    : 'Menunggu deteksi lokasi',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
