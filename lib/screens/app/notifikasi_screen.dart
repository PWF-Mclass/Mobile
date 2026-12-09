import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../utils/colors.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/blur_background.dart';
import '../../widgets/profile_avatar.dart';
import '../main_shell.dart';
import 'detail/pengumuman_detail_screen.dart';
import 'detail/presensi_detail_screen.dart';
import 'detail/riwayat_izin_detail_screen.dart';
import 'map_picker_screen.dart';

class NotifikasiScreen extends StatefulWidget {
  final int fromTabIndex;

  const NotifikasiScreen({super.key, this.fromTabIndex = 0});

  @override
  State<NotifikasiScreen> createState() => _NotifikasiScreenState();
}

class _NotifikasiScreenState extends State<NotifikasiScreen> {
  int _tabIndex = 0;
  final _tabs = ['Semua', 'Presensi', 'Pengumuman & Libur'];

  bool _isLoading = false;
  bool _isMarkingAll = false;
  bool _isUpdatingPush = false;
  String? _loadError;
  List<NotificationItemModel> _notifications = const [];

  @override
  void initState() {
    super.initState();
    if (AuthService.instance.isAuthenticated) {
      _loadNotifications();
    }
  }

  Future<void> _loadNotifications() async {
    if (!AuthService.instance.isAuthenticated) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final result = await AuthService.instance.fetchNotifications();
      if (!mounted) return;
      setState(() {
        _notifications = result.items;
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => _loadError = err.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadError = 'Gagal memuat notifikasi.');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleMarkAllRead() async {
    setState(() => _isMarkingAll = true);
    try {
      await AuthService.instance.markAllNotificationsRead();
      if (!mounted) return;
      setState(() {
        _notifications = _notifications
            .map((item) => item.copyWith(isRead: true))
            .toList();
      });
      AppSnackBar.show(context, 'Semua notifikasi ditandai sudah dibaca.');
    } on ApiException catch (err) {
      if (mounted) AppSnackBar.show(context, err.message, isError: true);
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(
          context,
          'Gagal menandai semua notifikasi.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isMarkingAll = false);
    }
  }

  Future<void> _handleTogglePushDevice() async {
    if (_isUpdatingPush) return;
    setState(() => _isUpdatingPush = true);
    try {
      final existingToken = AuthService.instance.registeredFcmToken;
      if (existingToken != null && existingToken.isNotEmpty) {
        await AuthService.instance.unregisterDeviceToken(token: existingToken);
        if (mounted) {
          AppSnackBar.show(context, 'Notifikasi push perangkat dinonaktifkan.');
        }
      } else {
        const envFcmToken = String.fromEnvironment('FCM_DEVICE_TOKEN');
        if (envFcmToken.isEmpty) {
          if (mounted) {
            AppSnackBar.show(
              context,
              'Token FCM perangkat belum tersedia. Konfigurasi Firebase Cloud Messaging diperlukan untuk push notifikasi native.',
              isError: true,
            );
          }
          return;
        }
        final platform =
            !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
            ? 'ios'
            : 'android';
        await AuthService.instance.registerDeviceToken(
          token: envFcmToken,
          platform: platform,
        );
        if (mounted) {
          AppSnackBar.show(context, 'Notifikasi push perangkat diaktifkan.');
        }
      }
    } on ApiException catch (err) {
      if (mounted) AppSnackBar.show(context, err.message, isError: true);
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(
          context,
          'Gagal memperbarui status notifikasi push.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdatingPush = false);
    }
  }

  String _formatCheckInTimeWib(Object? rawCheckIn) {
    final raw = (rawCheckIn ?? '').toString().trim();
    if (raw.isEmpty) return '-';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final wib = parsed.toUtc().add(const Duration(hours: 7));
    final hh = wib.hour.toString().padLeft(2, '0');
    final mm = wib.minute.toString().padLeft(2, '0');
    return '$hh.$mm WIB';
  }

  /// Foto bukti presensi diambil dari status presensi hari ini bila notifikasi
  /// merujuk ke record yang sama (notifikasi tidak menyimpan URL foto).
  String? _resolveNotificationPhotoUrl(NotificationItemModel item) {
    final today = AuthService.instance.todayAttendance;
    final photoUrl = today?.photoUrl;
    if (today == null || photoUrl == null || photoUrl.trim().isEmpty) {
      return null;
    }
    final rawRecordId = item.data?['record_id'] ?? item.data?['id'];
    final recordId = rawRecordId is num
        ? rawRecordId.toInt()
        : int.tryParse(rawRecordId?.toString() ?? '');
    if (recordId != null &&
        today.recordId != null &&
        recordId == today.recordId) {
      return photoUrl;
    }
    final dataDate = item.data?['date']?.toString();
    if (dataDate != null && dataDate.trim().isNotEmpty && dataDate == today.date) {
      return photoUrl;
    }
    return null;
  }

  Future<void> _handleNotificationTap(NotificationItemModel item) async {
    if (!item.isRead) {
      setState(() {
        _notifications = _notifications
            .map((n) => n.id == item.id ? n.copyWith(isRead: true) : n)
            .toList();
      });
      AuthService.instance.markNotificationRead(item.id).catchError((Object e) {
        if (mounted) {
          setState(() {
            _notifications = _notifications
                .map((n) => n.id == item.id ? n.copyWith(isRead: false) : n)
                .toList();
          });
          AppSnackBar.show(
            context,
            'Gagal memperbarui status baca notifikasi.',
            isError: true,
          );
        }
        return item;
      });
    }

    if (!mounted) return;
    if (item.type == 'outside_radius_attempt') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const MapPickerScreen()),
      );
    } else if (item.isAttendanceType) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PresensiDetailScreen(
            statusLabel: item.title,
            dateText: _formatTimestamp(item.createdAt),
            checkInTime: _formatCheckInTimeWib(item.data?['check_in_at']),
            locationText: AuthService.instance.schoolConfig.schoolName,
            note: item.body,
            photoUrl: _resolveNotificationPhotoUrl(item),
            isSuccessStatus: item.type == 'attendance_recorded',
          ),
        ),
      );
    } else if (item.isLeaveType) {
      final rawLeaveId =
          item.data?['leave_id'] ??
          item.data?['leave_request_id'] ??
          item.data?['id'];
      final leaveId = rawLeaveId is num
          ? rawLeaveId.toInt()
          : int.tryParse(rawLeaveId?.toString() ?? '');
      final matchedLeave = leaveId != null
          ? AuthService.instance.leaveRequests
                .cast<LeaveRequestModel?>()
                .firstWhere((lr) => lr?.id == leaveId, orElse: () => null)
          : null;
      final statusLabel = item.type == 'leave_approved'
          ? 'Disetujui Wali Kelas'
          : item.type == 'leave_rejected'
              ? 'Ditolak Wali Kelas'
              : 'Menunggu Persetujuan';
      final category = (item.data?['category'] ?? 'Izin').toString();
      final startDate = (item.data?['start_date'] ?? item.createdAt).toString();
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RiwayatIzinDetailScreen(
            leaveId: leaveId,
            leaveRequest: matchedLeave,
            kategori: category,
            tanggal: startDate,
            status: statusLabel,
            deskripsi: item.body,
            lampiran: null,
          ),
        ),
      );
    } else if (item.isAnnouncementType) {
      final rawAnnId = item.data?['announcement_id'];
      final announcementId = rawAnnId is num ? rawAnnId.toInt() : null;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PengumumanDetailScreen(
            announcementId: announcementId,
            tag: 'Pengumuman',
            tagColor: AppColors.primary,
            tagBg: AppColors.primarySoft,
            date: _formatTimestamp(item.createdAt),
            title: item.title,
            subtitle: 'Pengumuman Sekolah',
            body: item.body,
            source: 'Sekolah',
          ),
        ),
      );
    }
  }

  List<NotificationItemModel> get _filteredNotifications {
    if (_tabIndex == 1) {
      return _notifications
          .where((n) => n.isAttendanceType || n.isLeaveType)
          .toList();
    }
    if (_tabIndex == 2) {
      return _notifications.where((n) => n.isAnnouncementType).toList();
    }
    return _notifications;
  }

  String _formatTimestamp(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return '';
    final wib = dt.toUtc().add(const Duration(hours: 7));
    final diff = DateTime.now().toUtc().add(const Duration(hours: 7)).difference(wib);
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    final hh = wib.hour.toString().padLeft(2, '0');
    final mm = wib.minute.toString().padLeft(2, '0');
    return '${wib.day}/${wib.month} $hh.$mm';
  }

  void _handleBack() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => MainShell(initialIndex: widget.fromTabIndex),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAuth = AuthService.instance.isAuthenticated;

    return Scaffold(
      backgroundColor: Colors.white,
      body: BlurBackground(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _loadNotifications,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(onBack: _handleBack),
                  const SizedBox(height: 16),
                  _buildTitleSection(),
                  const SizedBox(height: 14),
                  _buildFilterTabs(),
                  if (isAuth) ...[
                    const SizedBox(height: 12),
                    _buildPushBanner(),
                  ],
                  const SizedBox(height: 16),
                  if (isAuth)
                    _buildDynamicList()
                  else ...[
                    _buildBanner(),
                    const SizedBox(height: 14),
                    _notifAbsen(context),
                    const SizedBox(height: 12),
                    _notifPercobaan(context),
                    const SizedBox(height: 12),
                    _notifSuratIzin(context),
                    const SizedBox(height: 12),
                    _notifPulangCepat(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleSection() {
    final isAuth = AuthService.instance.isAuthenticated;
    final hasUnread = _notifications.any((n) => !n.isRead);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Notifikasi',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Pantau konfirmasi presensi & kabar penting sekolah',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        if (isAuth && hasUnread)
          TextButton.icon(
            onPressed: _isMarkingAll ? null : _handleMarkAllRead,
            icon: _isMarkingAll
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.done_all, size: 16),
            label: const Text(
              'Tandai Dibaca',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }

  Widget _buildPushBanner() {
    final isRegistered =
        AuthService.instance.registeredFcmToken != null &&
        AuthService.instance.registeredFcmToken!.isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (isRegistered ? AppColors.hadir : AppColors.primary)
              .withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isRegistered
                ? Icons.notifications_active_outlined
                : Icons.notifications_off_outlined,
            size: 18,
            color: isRegistered ? AppColors.hadir : AppColors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isRegistered
                      ? 'Push Notification Aktif'
                      : 'Push Notification Perangkat',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  isRegistered
                      ? 'Perangkat terdaftar untuk menerima notifikasi FCM'
                      : 'Aktifkan untuk menerima notifikasi langsung ke perangkat',
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _isUpdatingPush ? null : _handleTogglePushDevice,
            child: _isUpdatingPush
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    isRegistered ? 'Nonaktifkan' : 'Aktifkan',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDynamicList() {
    if (_isLoading && _notifications.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadError != null && _notifications.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(
              _loadError!,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _loadNotifications,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      );
    }

    final items = _filteredNotifications;
    if (items.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Column(
          children: [
            Icon(
              Icons.notifications_none_rounded,
              size: 40,
              color: AppColors.primary,
            ),
            SizedBox(height: 8),
            Text(
              'Belum ada notifikasi pada kategori ini.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (_loadError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _loadError!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF991B1B),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _loadNotifications,
                    child: const Text(
                      'Coba Lagi',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ...items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _buildNotificationApiCard(item),
          ),
        ),
      ],
    );
  }

  Widget _buildNotificationApiCard(NotificationItemModel item) {
    final (icon, iconColor, iconBg) = switch (item.type) {
      'outside_radius_attempt' || 'attendance_alpa' => (
        Icons.location_off,
        AppColors.error,
        const Color(0xFFFFEBEE),
      ),
      'attendance_recorded' => (
        Icons.check_circle_outline,
        AppColors.hadir,
        AppColors.hadirBg,
      ),
      'leave_approved' => (
        Icons.assignment_turned_in_outlined,
        AppColors.hadir,
        AppColors.hadirBg,
      ),
      'leave_rejected' => (
        Icons.cancel_outlined,
        AppColors.error,
        const Color(0xFFFFEBEE),
      ),
      'leave_submitted' => (
        Icons.description_outlined,
        const Color(0xFF8B5A0F),
        AppColors.izinBg,
      ),
      _ => (
        Icons.campaign_outlined,
        AppColors.primary,
        AppColors.primarySoft,
      ),
    };

    return GestureDetector(
      onTap: () => _handleNotificationTap(item),
      child: _NotifCard(
        borderColor: item.isRead ? Colors.grey.shade300 : AppColors.primary,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: iconBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: iconColor, size: 16),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: item.isRead ? FontWeight.w700 : FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  _formatTimestamp(item.createdAt),
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (!item.isRead) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(
              item.body,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterTabs() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: List.generate(_tabs.length, (i) {
          final selected = i == _tabIndex;
          return Padding(
            padding: EdgeInsets.only(right: i < _tabs.length - 1 ? 8 : 0),
            child: GestureDetector(
              onTap: () => setState(() => _tabIndex = i),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  gradient: selected
                      ? const LinearGradient(
                          colors: [
                            AppColors.buttonGradientStart,
                            AppColors.buttonGradientEnd,
                          ],
                        )
                      : null,
                  color: selected ? null : AppColors.inputFill,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    if (i != 0) ...[
                      Icon(
                        i == 1
                            ? Icons.how_to_reg_outlined
                            : Icons.campaign_outlined,
                        size: 14,
                        color: selected ? Colors.white : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      _tabs[i],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? Colors.white
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ==== FALLBACK STATIS UNTUK WIDGET TEST ====
  Widget _buildBanner() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF0F8A62), Color(0xFF0B6E4F)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.emoji_events, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Achievement: Presensi Lengkap!',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  '14 hari berturut-turut hadir tepat waktu. Pertahankan!',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white70,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.stars,
            color: Colors.white.withValues(alpha: 0.7),
            size: 20,
          ),
        ],
      ),
    );
  }

  Widget _notifAbsen(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PresensiDetailScreen()),
        );
      },
      child: _NotifCard(
        borderColor: AppColors.primary,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: AppColors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle_outline,
                    color: AppColors.primary,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Absensi Masuk Berhasil!',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const Text(
                  '15 mnt lalu',
                  style: TextStyle(
                    fontSize: 10,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Hari ini, pukul 06.45 WIB tercatat tepat waktu. Wajah terverifikasi cocok 99.4% & GPS berada di zona gerbang utama.',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _chip('Match 99.4%', Icons.face_retouching_natural),
                const SizedBox(width: 8),
                _chip('Radius 12m (Aman)', Icons.location_on_outlined),
              ],
            ),
            const SizedBox(height: 14),
            const Row(
              children: [
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: AppColors.primary,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Lihat Detail Presensi',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _notifPercobaan(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MapPickerScreen()),
        );
      },
      child: _NotifCard(
        borderColor: AppColors.primary,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFEBEE),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.location_off,
                    color: AppColors.error,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Percobaan Presensi di Luar Radius',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const Text(
                  'Kemarin 07.12',
                  style: TextStyle(
                    fontSize: 10,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            RichText(
              text: const TextSpan(
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
                children: [
                  TextSpan(
                    text:
                        'Gagal rekam presensi otomatis karena perangkat terdeteksi berada ',
                  ),
                  TextSpan(
                    text: '850 meter',
                    style: TextStyle(
                      color: AppColors.error,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  TextSpan(text: ' dari koordinat resmi MTs. Al-Ma\'arif 02'),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Row(
              children: [
                Icon(Icons.map_outlined, size: 14, color: AppColors.primary),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Cek Radius Sekolah',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: AppColors.primary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _notifSuratIzin(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const RiwayatIzinDetailScreen(
              kategori: 'Dispensasi',
              tanggal: '19 Maret 2026',
              deskripsi: 'Lomba OSN Matematika',
              lampiran: null,
            ),
          ),
        );
      },
      child: _NotifCard(
        borderColor: AppColors.primary,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: AppColors.izinBg,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.assignment_turned_in_outlined,
                    color: Color(0xFF8B5A0F),
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Surat Izin Disetujui Walikelas',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const Text(
                  '2 hari lalu',
                  style: TextStyle(
                    fontSize: 10,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Pengajuan dispensasi untuk agenda Lomba OSN Matematika telah diverifikasi dan disahkan oleh Bpk. Hendra S.Pd. Status: Dispensasi Resmi.',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFFFE8CC),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.school_outlined,
                    size: 11,
                    color: Color(0xFF8B5A0F),
                  ),
                  SizedBox(width: 4),
                  Text(
                    'Akademik / Prestasi',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF8B5A0F),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Row(
              children: [
                Icon(
                  Icons.visibility_outlined,
                  size: 14,
                  color: AppColors.primary,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Lihat Salinan Surat',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: AppColors.primary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _notifPulangCepat() {
    return _NotifCard(
      borderColor: AppColors.primary,
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: AppColors.primarySoft,
                child: Icon(Icons.alarm, color: AppColors.primary, size: 16),
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Jadwal Pulang Lebih Awal',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                '4 hari lalu',
                style: TextStyle(
                  fontSize: 10,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          SizedBox(height: 10),
          Text(
            'Khusus hari Jumat, Kegiatan Belajar Mengajar (KBM) berakhir pada pukul 11.30 WIB sehubungan dengan persiapan simulasi Asesmen Nasional.',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.info_outline, size: 14, color: AppColors.primary),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Presensi Pulang: 11.30 – 12.30 WIB',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String text, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.primarySoft.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Icon(icon, size: 11, color: AppColors.primary),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _NotifCard extends StatelessWidget {
  final Widget child;
  final Color borderColor;

  const _NotifCard({required this.child, required this.borderColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor.withValues(alpha: 0.55),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: borderColor.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _Header extends StatelessWidget {
  final VoidCallback onBack;

  const _Header({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(
          onTap: onBack,
          child: const Icon(
            Icons.arrow_back,
            color: AppColors.primary,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'M-Class',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
            Text(
              'Notifikasi',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
        const Spacer(),
        const ProfileAvatar(
          size: 44,
          borderColor: AppColors.primary,
          borderWidth: 1.5,
        ),
      ],
    );
  }
}
