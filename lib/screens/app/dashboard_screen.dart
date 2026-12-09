import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/student_profile.dart';
import '../../services/auth_service.dart';
import '../../utils/colors.dart';
import '../../widgets/app_header.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/attendance_reminder_dialog.dart';
import '../../widgets/blur_background.dart';
import '../../widgets/permission_request_dialog.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/school_location_map.dart';
import '../auth/face_registration_screen.dart';
import 'map_picker_screen.dart';
import 'panduan_scan_wajah_screen.dart';
import 'scan_wajah_screen.dart';
import 'surat_izin_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  bool _reminderShown = false;
  String _locationStatus = 'Mendeteksi lokasi...';
  String? _dashboardLoadError;
  bool _isRefreshing = false;

  static const _monthNamesId = [
    '',
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static const _dayNamesId = [
    '',
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshDashboardData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Saat pengguna kembali ke aplikasi, ambil ulang konfigurasi sekolah
    // agar perubahan lokasi/radius dari dashboard admin langsung tersinkron.
    if (state == AppLifecycleState.resumed &&
        AuthService.instance.isAuthenticated) {
      _refreshDashboardData();
    }
  }

  Future<void> _refreshDashboardData() async {
    if (!AuthService.instance.isAuthenticated) return;

    if (mounted) {
      setState(() {
        _isRefreshing = true;
        _dashboardLoadError = null;
      });
    }

    String? firstError;
    void recordError(Object err) {
      firstError ??= err is ApiException
          ? err.message
          : 'Gagal memuat data dashboard dari server. Periksa koneksi internet Anda.';
    }

    await Future.wait([
      AuthService.instance.fetchStudentProfile().catchError((Object e) {
        recordError(e);
        return <String, dynamic>{};
      }),
      AuthService.instance.fetchSchoolConfig().catchError((Object e) {
        recordError(e);
        return AuthService.instance.schoolConfig;
      }),
      AuthService.instance.fetchFaceStatus().catchError((Object e) {
        recordError(e);
        return AuthService.instance.faceStatus ??
            const FaceEnrollmentStatus(enrolled: false, samples: 0);
      }),
      AuthService.instance.fetchTodayAttendance().catchError((Object e) {
        recordError(e);
        return AuthService.instance.todayAttendance;
      }),
    ]);

    if (!mounted) return;
    setState(() {
      _isRefreshing = false;
      _dashboardLoadError = firstError;
    });

    final today = AuthService.instance.todayAttendance;
    if (today != null && today.needsLateReason && !_reminderShown) {
      _reminderShown = true;
      await showAttendanceReminderDialog(
        context,
        recordId: today.recordId,
        checkInTimeWib: today.checkInTimeWib,
        lateAfterTimeWib: today.lateAfterTime,
        lateMinutes: today.lateMinutes ?? 1,
      );
    }
  }

  String _greetingText() {
    final hourWib = DateTime.now().toUtc().add(const Duration(hours: 7)).hour;
    if (hourWib >= 4 && hourWib < 11) {
      return 'Halo, Selamat Pagi! 👋';
    } else if (hourWib >= 11 && hourWib < 15) {
      return 'Halo, Selamat Siang! 👋';
    } else if (hourWib >= 15 && hourWib < 18) {
      return 'Halo, Selamat Sore! 👋';
    }
    return 'Halo, Selamat Malam! 👋';
  }

  String _formatDateIndonesian(String? rawYmd) {
    final nowWib = DateTime.now().toUtc().add(const Duration(hours: 7));
    DateTime date = nowWib;
    if (rawYmd != null && rawYmd.length >= 10) {
      final parsed = DateTime.tryParse(rawYmd.substring(0, 10));
      if (parsed != null) {
        date = parsed;
      }
    }
    final dayName = _dayNamesId[date.weekday];
    final monthName = _monthNamesId[date.month];
    return '$dayName, ${date.day} $monthName ${date.year}';
  }

  String _currentWibHm() {
    final nowWib = DateTime.now().toUtc().add(const Duration(hours: 7));
    final hh = nowWib.hour.toString().padLeft(2, '0');
    final mm = nowWib.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Future<void> _handleScanOrEnrollFace() async {
    final today = AuthService.instance.todayAttendance;
    if (today != null && today.needsLateReason) {
      await showAttendanceReminderDialog(
        context,
        recordId: today.recordId,
        checkInTimeWib: today.checkInTimeWib,
        lateAfterTimeWib: today.lateAfterTime,
        lateMinutes: today.lateMinutes ?? 1,
      );
      return;
    }

    if (today != null && today.hasCheckedIn) {
      AppSnackBar.show(
        context,
        'Anda sudah melakukan presensi masuk hari ini (${today.statusLabel}).',
      );
      return;
    }

    // US-10 AC3: Cek status enrollment wajah sebelum presensi
    if (AuthService.instance.isAuthenticated &&
        !AuthService.instance.isFaceEnrolled) {
      final enrolled = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => const FaceRegistrationScreen(
            title: 'Pendaftaran Wajah (M-FACE)',
          ),
        ),
      );
      if (!mounted) return;
      if (enrolled != true) {
        AppSnackBar.show(
          context,
          'Anda harus mendaftarkan wajah terlebih dahulu sebelum melakukan presensi.',
          isError: true,
        );
        return;
      }
    }

    // Pastikan izin lokasi & GPS menyala sebelum membuka kamera absensi
    final locationAllowed = await AppPermissionDialog.request(
      context,
      type: AppPermissionType.location,
    );
    if (!mounted) return;
    if (!locationAllowed) {
      AppSnackBar.show(
        context,
        'Izin akses lokasi diperlukan sebelum melakukan absensi.',
        isError: true,
      );
      return;
    }

    try {
      await AuthService.instance.resolveCurrentGpsPosition();
    } on ApiException catch (error) {
      if (!mounted) return;
      AppSnackBar.show(context, error.message, isError: true);
      return;
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.show(
        context,
        'Pastikan GPS menyala dan terhubung sebelum melakukan absensi.',
        isError: true,
      );
      return;
    }

    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PanduanScanWajahScreen()),
    );
    if (mounted) {
      _refreshDashboardData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlurBackground(
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _refreshDashboardData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 128),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(context),
                if (_dashboardLoadError != null) ...[
                  const SizedBox(height: 14),
                  _buildDashboardErrorBanner(_dashboardLoadError!),
                ],
                const SizedBox(height: 20),
                _buildStudentCard(),
                const SizedBox(height: 20),
                _buildTimeCard(),
                const SizedBox(height: 20),
                _buildLocationCard(context),
                const SizedBox(height: 20),
                _buildPresensiCard(context),
                const SizedBox(height: 20),
                _buildActionCards(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==================== HEADER ====================
  Widget _buildHeader(BuildContext context) {
    return AnimatedBuilder(
      animation: StudentProfile.instance,
      builder: (context, _) => Row(
        children: [
          const ProfileAvatar(size: 44, borderColor: Colors.white),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _greetingText(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  StudentProfile.instance.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const AppNotificationButton(),
        ],
      ),
    );
  }

  Widget _buildDashboardErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.error,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF991B1B),
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: _isRefreshing ? null : _refreshDashboardData,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.error,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              _isRefreshing ? 'Memuat...' : 'Coba Lagi',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== STUDENT INFO PILL ====================
  Widget _buildStudentCard() {
    return AnimatedBuilder(
      animation: StudentProfile.instance,
      builder: (context, _) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.badge_outlined,
                  color: AppColors.primary,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  'NISN: ${StudentProfile.instance.nisn}',
                  style: TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Kelas ${StudentProfile.instance.grade}',
                style: const TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== TIME & DAILY STATUS CARD (M-STAT) ====================
  Widget _buildTimeCard() {
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (context, _) {
        final today = AuthService.instance.todayAttendance;
        final cfg = AuthService.instance.schoolConfig;

        final lateAfter =
            (today?.lateAfterTime ?? cfg.lateAfter ?? '07:15').replaceAll(
              ':',
              '.',
            );
        final displayTime = today?.checkInTimeWib ?? _currentWibHm();
        final displayDate = _formatDateIndonesian(
          today?.date.isNotEmpty == true ? today!.date : cfg.todayDate,
        );
        final statusText = today?.statusLabel ?? 'Belum Presensi';
        final statusCode = today?.status ?? 'belum_presensi';

        Color badgeTextColor = AppColors.primary;
        IconData badgeIcon = Icons.check_circle;
        if (statusCode == 'terlambat') {
          badgeTextColor = const Color(0xFFE65100);
          badgeIcon = Icons.warning_amber_rounded;
        } else if (statusCode == 'alpa') {
          badgeTextColor = AppColors.error;
          badgeIcon = Icons.cancel_rounded;
        } else if (statusCode == 'belum_presensi') {
          badgeTextColor = const Color(0xFF0B6E4F);
          badgeIcon = Icons.schedule_rounded;
        } else if (statusCode == 'izin' || statusCode == 'sakit') {
          badgeTextColor = const Color(0xFF1976D2);
          badgeIcon = Icons.description_outlined;
        }

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1FA87A), Color(0xFF0B6E4F)],
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.3),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.access_time_filled_rounded,
                    color: Colors.white70,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      today?.hasCheckedIn == true
                          ? 'Waktu Presensi Masuk'
                          : 'Presensi Masuk',
                      style: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Batas: $lateAfter WIB',
                      style: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                displayTime,
                style: const TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 52,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  height: 1,
                  letterSpacing: -2,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    color: Colors.white70,
                    size: 14,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      displayDate,
                      style: const TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: today?.needsLateReason == true
                        ? () => showAttendanceReminderDialog(
                            context,
                            recordId: today!.recordId,
                            checkInTimeWib: today.checkInTimeWib,
                            lateAfterTimeWib: today.lateAfterTime,
                            lateMinutes: today.lateMinutes ?? 1,
                          )
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            badgeIcon,
                            size: 14,
                            color: badgeTextColor,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            statusText,
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: badgeTextColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ==================== LOCATION CARD (Terhubung ke /api/school/config) ====================
  Widget _buildLocationCard(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (context, _) {
        final cfg = AuthService.instance.schoolConfig;

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Column(
              children: [
                SizedBox(
                  height: 180,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      SchoolLocationMap(
                        initialZoom: 16,
                        onLocationStatusChanged: (status) {
                          if (mounted && _locationStatus != status) {
                            setState(() => _locationStatus = status);
                          }
                        },
                      ),
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.my_location,
                                size: 14,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Radius sekolah ${cfg.radiusMeters.round()}m',
                                style: const TextStyle(
                                  fontFamily: 'PlusJakartaSans',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 12,
                        right: 12,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final confirmedStatus =
                                await Navigator.push<String>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const MapPickerScreen(),
                                  ),
                                );
                            if (!mounted || confirmedStatus == null) return;
                            setState(() => _locationStatus = confirmedStatus);
                            AppSnackBar.show(
                              context,
                              'Lokasi presensi terverifikasi: $confirmedStatus',
                            );
                          },
                          icon: const Icon(
                            Icons.open_in_full_rounded,
                            size: 16,
                          ),
                          label: const Text('Buka peta'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.primary,
                            elevation: 2,
                            visualDensity: VisualDensity.compact,
                            textStyle: const TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.location_on_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cfg.schoolName,
                              style: const TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _locationStatus,
                              style: const TextStyle(
                                fontFamily: 'PlusJakartaSans',
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _refreshDashboardData,
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==================== PRESENSI CARD (Terhubung ke M-FACE & M-ATT) ====================
  Widget _buildPresensiCard(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (context, _) {
        final isAuth = AuthService.instance.isAuthenticated;
        final isEnrolled = AuthService.instance.isFaceEnrolled;
        final faceStatus = AuthService.instance.faceStatus;
        final today = AuthService.instance.todayAttendance;
        final hasCheckedIn = today?.hasCheckedIn == true;
        final needsLateReason = today?.needsLateReason == true;
        final needsEnrollment = isAuth && !isEnrolled && !hasCheckedIn;

        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            children: [
              if (isAuth) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isEnrolled
                        ? AppColors.primarySoft
                        : const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isEnrolled
                            ? Icons.verified_user_rounded
                            : Icons.warning_amber_rounded,
                        size: 15,
                        color: isEnrolled
                            ? AppColors.primary
                            : const Color(0xFFE65100),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          isEnrolled
                              ? 'Biometrik Wajah Aktif (${faceStatus?.samples ?? 3} Sampel)'
                              : 'Wajah Belum Terdaftar (Wajib Enrollment)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isEnrolled
                                ? AppColors.primary
                                : const Color(0xFFE65100),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primarySoft.withValues(alpha: 0.4),
                    ),
                  ),
                  Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.3),
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Icon(
                        hasCheckedIn
                            ? Icons.verified_rounded
                            : Icons.face_retouching_natural_rounded,
                        size: 60,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                hasCheckedIn
                    ? 'Presensi Hari Ini Tercatat!'
                    : needsEnrollment
                    ? 'Daftarkan Wajah Anda'
                    : 'Siap untuk Absen?',
                style: const TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                hasCheckedIn
                    ? 'Tercatat ${today?.statusLabel} pada pukul ${today?.checkInTimeWib ?? '--:--'} WIB.'
                    : needsEnrollment
                    ? 'Anda belum mendaftarkan sampel wajah referensi. Daftarkan 3–5 foto wajah terlebih dahulu.'
                    : 'Pastikan wajah terlihat jelas dan berada di dalam radius sekolah.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              GestureDetector(
                onTap: _handleScanOrEnrollFace,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: hasCheckedIn && !needsLateReason
                          ? const [Color(0xFF4F7A68), Color(0xFF3E6354)]
                          : const [
                              AppColors.buttonGradientStart,
                              AppColors.buttonGradientEnd,
                            ],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        needsLateReason
                            ? Icons.edit_note_rounded
                            : hasCheckedIn
                            ? Icons.check_circle_outline_rounded
                            : Icons.camera_front_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          needsLateReason
                              ? 'Isi Alasan Keterlambatan'
                              : hasCheckedIn
                              ? 'Sudah Presensi (${today?.statusLabel})'
                              : needsEnrollment
                              ? 'Daftarkan Wajah Sekarang'
                              : 'Scan Wajah Sekarang',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ==================== ACTION CARDS ====================
  Widget _buildActionCards(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _ActionCard(
              icon: Icons.edit_document,
              title: 'Pengajuan\nBerhalangan',
              ctaText: 'Buat Pengajuan',
              ctaColor: AppColors.primary,
              bgGradient: const [Color(0xFFF0F9F4), Color(0xFFE0F2E9)],
              iconBgColor: Colors.white,
              iconColor: AppColors.primary,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SuratIzinScreen(initialIndex: 1),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: _ActionCard(
              icon: Icons.medical_services_rounded,
              title: 'Izin Sakit',
              ctaText: 'Kirim Berkas',
              ctaColor: const Color(0xFF8B5A0F),
              bgGradient: const [Color(0xFFFFFBF0), Color(0xFFFFF3D6)],
              iconBgColor: const Color(0xFFFDE68A),
              iconColor: const Color(0xFF8B5A0F),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SuratIzinScreen(initialIndex: 0),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String ctaText;
  final Color ctaColor;
  final List<Color> bgGradient;
  final Color? iconBgColor;
  final Color? iconColor;
  final VoidCallback? onTap;

  const _ActionCard({
    required this.icon,
    required this.title,
    required this.ctaText,
    required this.ctaColor,
    required this.bgGradient,
    this.iconBgColor,
    this.iconColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: bgGradient,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: iconBgColor ?? Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      size: 22,
                      color: iconColor ?? AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ctaText,
                      style: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: ctaColor,
                      ),
                    ),
                  ),
                  Icon(Icons.arrow_forward_rounded, size: 16, color: ctaColor),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
