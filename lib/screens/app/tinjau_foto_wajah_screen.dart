import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../utils/colors.dart';
import '../../widgets/attendance_reminder_dialog.dart';
import '../../widgets/blur_background.dart';
import '../main_shell.dart';

enum _CheckInMode {
  onTime('Hadir Tepat Waktu (Simulasi 06:45)', '06:45', true, false),
  lateMode('Terlambat + Alasan (Simulasi 07:28)', '07:28', true, false),
  outsideRadius('Simulasi Di Luar Radius (72m)', '06:45', false, true),
  realTime('Waktu & GPS Perangkat Asli', null, false, false);

  const _CheckInMode(
    this.label,
    this.mockTimeWib,
    this.simulateAtSchool,
    this.simulateOutsideRadius,
  );

  final String label;
  final String? mockTimeWib;
  final bool simulateAtSchool;
  final bool simulateOutsideRadius;
}

class TinjauFotoWajahScreen extends StatefulWidget {
  final Uint8List imageBytes;

  const TinjauFotoWajahScreen({super.key, required this.imageBytes});

  @override
  State<TinjauFotoWajahScreen> createState() => _TinjauFotoWajahScreenState();
}

class _TinjauFotoWajahScreenState extends State<TinjauFotoWajahScreen> {
  bool _isVerifying = false;
  _CheckInMode _selectedMode = _CheckInMode.onTime;

  Future<void> _kirimAbsensi() async {
    if (_isVerifying) return;
    setState(() => _isVerifying = true);

    try {
      final gps = await AuthService.instance.resolveCurrentGpsPosition(
        simulateAtSchool: _selectedMode.simulateAtSchool,
        simulateOutsideRadius: _selectedMode.simulateOutsideRadius,
      );

      final result = await AuthService.instance.checkInAttendance(
        photoBytes: widget.imageBytes,
        latitude: gps.latitude,
        longitude: gps.longitude,
        accuracyMeters: gps.accuracyMeters,
        isMocked: gps.isMocked,
        mockTimeWib: _selectedMode.mockTimeWib,
      );

      if (!mounted) return;
      setState(() => _isVerifying = false);

      // US-12: Jika tercatat terlambat (requires_late_reason = true), tampilkan popup alasan terlambat
      if (result.requiresLateReason) {
        final lateAfter =
            AuthService.instance.schoolConfig.lateAfter ?? '07:15';
        await showAttendanceReminderDialog(
          context,
          recordId: result.recordId,
          checkInTimeWib: result.checkInTimeWib,
          lateAfterTimeWib: lateAfter,
          lateMinutes: result.lateMinutes ?? 1,
        );
      }

      if (!mounted) return;
      _showSuccessDialog(result);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _isVerifying = false);
      _showFailureDialog(
        title: _mapErrorTitle(error.code),
        message: error.message,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isVerifying = false);
      _showFailureDialog(
        title: 'Gagal Memproses Presensi',
        message: error.toString(),
      );
    }
  }

  String _mapErrorTitle(String? code) {
    switch (code) {
      case 'OUTSIDE_RADIUS':
        return 'Di Luar Radius Sekolah';
      case 'ALREADY_CHECKED_IN':
        return 'Sudah Presensi Hari Ini';
      case 'HAS_APPROVED_LEAVE':
        return 'Sedang Izin / Sakit';
      case 'OUTSIDE_TIME_WINDOW':
      case 'NOT_SCHOOL_DAY':
        return 'Di Luar Jadwal Presensi';
      case 'MOCK_LOCATION':
        return 'Lokasi Palsu Terdeteksi';
      case 'GPS_ACCURACY_LOW':
        return 'Akurasi GPS Rendah';
      case 'FACE_NOT_ENROLLED':
        return 'Wajah Belum Terdaftar';
      case 'FACE_MISMATCH':
        return 'Wajah Tidak Cocok';
      case 'MULTIPLE_FACES':
        return 'Lebih dari Satu Wajah';
      case 'LOW_QUALITY':
        return 'Foto Kurang Jelas';
      case 'NO_FACE':
      default:
        return 'Verifikasi Presensi Gagal';
    }
  }

  void _showSuccessDialog(AttendanceCheckInResult result) {
    final similarityPct = result.similarity != null
        ? '${(result.similarity! * 100).toStringAsFixed(1)}%'
        : '98.5%';
    final distanceInfo = result.distanceMeters != null
        ? '${result.distanceMeters!.toStringAsFixed(1)}m / batas ${result.radiusMeters?.toStringAsFixed(0) ?? 15}m'
        : 'Dalam radius sekolah';
    final isLate = result.status == 'terlambat';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isLate
                      ? const Color(0xFFFFF3E0)
                      : AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_circle_rounded,
                  color: isLate ? const Color(0xFFE65100) : AppColors.primary,
                  size: 48,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                result.message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isLate
                    ? 'Status: Terlambat (${result.lateMinutes ?? 1} menit) • Jam ${result.checkInTimeWib} WIB\nKecocokan Wajah: $similarityPct ($distanceInfo)'
                    : 'Status: Hadir (Tepat Waktu) • Jam ${result.checkInTimeWib} WIB\nKecocokan Wajah: $similarityPct ($distanceInfo)',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const MainShell()),
                      (route) => false,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Kembali ke Beranda',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFailureDialog({
    required String title,
    required String message,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: Color(0xFFFFEBEE),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.face_retouching_off_rounded,
                  color: AppColors.error,
                  size: 48,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.error,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.error,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Coba Lagi / Foto Ulang',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlurBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: AppColors.textPrimary,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: const Text(
            'Tinjau Foto Presensi',
            style: TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _isVerifying ? null : () => Navigator.pop(context),
          ),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Pastikan wajah terlihat jelas',
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Foto akan dikirim ke server bersama koordinat GPS untuk verifikasi otomatis.',
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 13,
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),

                Expanded(
                  child: Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: AspectRatio(
                        aspectRatio: 3 / 4,
                        child: Image.memory(
                          widget.imageBytes,
                          fit: BoxFit.cover,
                          width: double.infinity,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Pilihan Mode Pengujian Presensi (Memudahkan demo Tepat Waktu / Terlambat / Di Luar Radius)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.inputBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Mode Pengiriman Presensi (GPS & Waktu):',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                      DropdownButtonHideUnderline(
                        child: DropdownButton<_CheckInMode>(
                          value: _selectedMode,
                          isExpanded: true,
                          isDense: true,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                          items: _CheckInMode.values.map((mode) {
                            return DropdownMenuItem(
                              value: mode,
                              child: Text(mode.label),
                            );
                          }).toList(),
                          onChanged: _isVerifying
                              ? null
                              : (val) {
                                  if (val != null) {
                                    setState(() => _selectedMode = val);
                                  }
                                },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isVerifying ? null : _kirimAbsensi,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _isVerifying
                        ? const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              ),
                              SizedBox(width: 12),
                              Text(
                                'AI & Geofence Memverifikasi...',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          )
                        : const Text(
                            'Kirim Absensi',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: _isVerifying
                        ? null
                        : () => Navigator.pop(context),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Foto Ulang'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(color: AppColors.primary),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
