import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/student_profile.dart';
import '../../services/auth_service.dart';
import '../../utils/attendance_workbook.dart';
import '../../utils/colors.dart';
import '../../widgets/app_header.dart';
import '../../widgets/blur_background.dart';
import '../../widgets/app_snackbar.dart';
import 'detail/presensi_detail_screen.dart';
import 'detail/riwayat_izin_detail_screen.dart';

class RiwayatScreen extends StatefulWidget {
  const RiwayatScreen({super.key, this.onBackToHome});

  final VoidCallback? onBackToHome;

  @override
  State<RiwayatScreen> createState() => _RiwayatScreenState();
}

class _RiwayatScreenState extends State<RiwayatScreen> {
  late String _selectedMonth;
  bool _isDownloading = false;
  bool _isLoading = false;
  String? _loadError;
  StudentMonthlyAttendanceResult? _monthlyResult;

  static const _monthNames = [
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

  int get _activeYear =>
      DateTime.now().toUtc().add(const Duration(hours: 7)).year;

  List<String> get _months =>
      _monthNames.map((m) => '$m $_activeYear').toList(growable: false);

  static const _shortDays = ['SEN', 'SEL', 'RAB', 'KAM', 'JUM', 'SAB', 'MIN'];
  static const _fullDays = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];
  static const _shortMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  @override
  void initState() {
    super.initState();
    final nowWib = DateTime.now().toUtc().add(const Duration(hours: 7));
    _selectedMonth = _months[nowWib.month - 1];
    if (AuthService.instance.isAuthenticated) {
      _loadMonthlyData();
    }
  }

  String get _selectedMonthKey {
    final idx = _months.indexOf(_selectedMonth);
    final monthNum = (idx >= 0 ? idx + 1 : DateTime.now().month)
        .toString()
        .padLeft(2, '0');
    return '$_activeYear-$monthNum';
  }

  Future<void> _loadMonthlyData() async {
    if (!AuthService.instance.isAuthenticated) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<Object?>([
        AuthService.instance.fetchMonthlyAttendance(month: _selectedMonthKey),
        AuthService.instance.fetchTodayAttendance().catchError((_) => null),
        AuthService.instance
            .fetchLeaveRequests()
            .catchError((_) => const <LeaveRequestModel>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _monthlyResult = results[0] as StudentMonthlyAttendanceResult;
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => _loadError = err.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadError = 'Gagal memuat riwayat kehadiran.');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  _RiwayatItem _mapDayToItem(MonthlyAttendanceDayItem dayItem) {
    final parsed = DateTime.tryParse(dayItem.date);
    final dayNum =
        parsed != null ? parsed.day.toString().padLeft(2, '0') : '--';
    final dayShort = parsed != null ? _shortDays[parsed.weekday - 1] : '-';
    final fullDate = parsed != null
        ? '${_fullDays[parsed.weekday - 1]}, ${parsed.day} ${_shortMonths[parsed.month - 1]} ${parsed.year}'
        : dayItem.date;

    final checkInText = dayItem.formattedCheckInTime;
    final subtitle = switch (dayItem.status) {
      'hadir' =>
        checkInText != null ? 'Masuk $checkInText' : 'Hadir Tepat Waktu',
      'terlambat' => checkInText != null
          ? 'Masuk $checkInText${dayItem.lateMinutes != null ? ' (+${dayItem.lateMinutes} mnt)' : ''}'
          : 'Terlambat',
      'izin' => dayItem.note.isNotEmpty ? dayItem.note : 'Surat Terverifikasi',
      'sakit' =>
        dayItem.note.isNotEmpty ? dayItem.note : 'Surat Keterangan Sakit',
      'alpa' => 'Tidak ada catatan presensi',
      _ => dayItem.note,
    };

    late final Color statusColor;
    late final Color statusBg;
    late final String statusTitle;
    var statusDetail = '';
    var kategori = '';

    switch (dayItem.status) {
      case 'hadir':
        statusColor = AppColors.hadir;
        statusBg = AppColors.hadirBg;
        statusTitle = 'Tepat Waktu';
      case 'terlambat':
        statusColor = const Color(0xFFB45309);
        statusBg = AppColors.sakitBg;
        statusTitle = 'Terlambat';
        statusDetail = dayItem.lateReason ?? '';
      case 'izin':
        statusColor = AppColors.izin;
        statusBg = AppColors.izinBg;
        statusTitle = 'Izin';
        statusDetail = dayItem.note;
        kategori = 'Izin';
      case 'sakit':
        statusColor = const Color(0xFF8B5A0F);
        statusBg = AppColors.sakitBg;
        statusTitle = 'Sakit';
        kategori = 'Sakit';
      default:
        statusColor = AppColors.error;
        statusBg = const Color(0xFFFEE2E2);
        statusTitle = 'Tanpa Keterangan';
    }

    return _RiwayatItem(
      dayNum,
      dayShort,
      fullDate,
      subtitle,
      statusTitle,
      statusDetail,
      statusColor,
      statusBg,
      dayItem.status == 'sakit' || dayItem.status == 'izin',
      kategori,
      dayItem.photoUrl,
    );
  }

  List<_RiwayatItem> get _attendanceRecords {
    if (AuthService.instance.isAuthenticated) {
      final days = _monthlyResult?.days ?? const <MonthlyAttendanceDayItem>[];
      return days.reversed.map(_mapDayToItem).toList();
    }
    return _fallbackAttendanceRecords;
  }

  List<_RiwayatItem> get _fallbackAttendanceRecords => [
    _RiwayatItem(
      '21',
      'JUM',
      'Jumat, 21 Mar 2026',
      '06.50 - 15.30 WIB',
      'Hadir',
      'Tepat Waktu',
      AppColors.hadir,
      AppColors.hadirBg,
      false,
    ),
    _RiwayatItem(
      '20',
      'KAM',
      'Kamis, 20 Mar 2026',
      '06.42 - 15.35 WIB',
      'Hadir',
      'Tepat Waktu',
      AppColors.hadir,
      AppColors.hadirBg,
      false,
    ),
    _RiwayatItem(
      '19',
      'RAB',
      'Rabu, 19 Mar 2026',
      'Surat Terverifikasi',
      'Izin',
      'Olimpiade Sains Kota',
      AppColors.izin,
      AppColors.izinBg,
      false,
      'Dispensasi',
    ),
    _RiwayatItem(
      '18',
      'SEL',
      'Selasa, 18 Mar 2026',
      '07.02 - 15.30 WIB',
      'Hadir',
      'Tepat Waktu',
      AppColors.hadir,
      AppColors.hadirBg,
      false,
    ),
    _RiwayatItem(
      '17',
      'SEN',
      'Senin, 17 Mar 2026',
      'Surat Dokter Terlampir',
      'Sakit',
      '',
      AppColors.izin,
      AppColors.sakitBg,
      true,
      'Sakit',
    ),
    _RiwayatItem(
      '14',
      'JUM',
      'Jumat, 14 Mar 2026',
      '06.48 - 15.30 WIB',
      'Hadir',
      'Tepat Waktu',
      AppColors.hadir,
      AppColors.hadirBg,
      false,
    ),
  ];

  Future<void> _handleDownload() async {
    setState(() => _isDownloading = true);
    try {
      late final Uint8List bytes;
      late final String fileName;

      if (AuthService.instance.isAuthenticated) {
        final report = await AuthService.instance.downloadMonthlyReportExcel(
          month: _selectedMonthKey,
        );
        bytes = report.bytes;
        fileName = report.filename;
      } else {
        final rows = <List<String>>[
          ['Tanggal', 'Waktu / Keterangan', 'Status', 'Keterangan', 'Kategori'],
          for (final item in _attendanceRecords)
            [
              item.date,
              item.subtitle,
              item.status,
              item.statusDetail,
              item.kategori,
            ],
        ];
        bytes = buildAttendanceWorkbook(rows);
        final monthFileName = _selectedMonth.replaceAll(' ', '_');
        fileName = 'Rekap_Presensi_$monthFileName.xlsx';
      }

      final savedFile = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        dialogTitle: 'Simpan Rekap Presensi Excel',
      );

      if (savedFile != null && mounted) {
        AppSnackBar.show(context, 'Rekap Excel berhasil disimpan.');
      }
    } on UnimplementedError {
      if (mounted) {
        AppSnackBar.show(
          context,
          'Fitur penyimpanan Excel tidak tersedia di perangkat ini.',
          isError: true,
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        AppSnackBar.show(context, error.message, isError: true);
      }
    } on Exception catch (error) {
      if (mounted) {
        AppSnackBar.show(
          context,
          'Gagal menyimpan rekap Excel: $error',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlurBackground(
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadMonthlyData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppHeader(
                  title: 'M-Class',
                  subtitle: 'Riwayat',
                  onBack: widget.onBackToHome,
                  notificationFromTabIndex: 1,
                ),
                const SizedBox(height: 16),
                _buildTitleBar(),
                const SizedBox(height: 16),
                _buildTodayCard(context),
                const SizedBox(height: 20),
                _StatistikSection(
                  summary: AuthService.instance.isAuthenticated
                      ? _monthlyResult?.summary
                      : null,
                  monthLabel: _selectedMonth,
                ),
                const SizedBox(height: 20),
                _buildRecentList(context),
                const SizedBox(height: 20),
                _buildDownloadButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleBar() {
    return Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Riwayat Presensi',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Catatan kedisiplinan & rekap kehadiran',
                style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _selectedMonth,
              isDense: true,
              icon: const Icon(
                Icons.keyboard_arrow_down,
                color: AppColors.primary,
                size: 20,
              ),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
              borderRadius: BorderRadius.circular(12),
              items: _months
                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                  .toList(),
              onChanged: (value) {
                if (value != null && value != _selectedMonth) {
                  setState(() {
                    _selectedMonth = value;
                    _monthlyResult = null;
                  });
                  _loadMonthlyData();
                }
              },
            ),
          ),
        ),
      ],
    );
  }

  // ==== KARTU PRESENSI HARI INI ====
  Widget _buildTodayCard(BuildContext context) {
    final isAuth = AuthService.instance.isAuthenticated;
    final today = AuthService.instance.todayAttendance;
    final studentName = isAuth && StudentProfile.instance.name.isNotEmpty
        ? StudentProfile.instance.name
        : 'Yasmine Shavira';

    String dateText = 'Senin, 24 Mar 2026';
    String badgeText = 'Hadir Tepat Waktu';
    Color badgeColor = AppColors.hadir;
    Color badgeBg = AppColors.hadirBg;
    IconData badgeIcon = Icons.check_circle;
    String subInfo = 'Gerbang Utama (GPS Valid • Radius 12m)';

    if (isAuth && today != null) {
      final parsed = DateTime.tryParse(today.date);
      if (parsed != null) {
        dateText =
            '${_fullDays[parsed.weekday - 1]}, ${parsed.day} ${_shortMonths[parsed.month - 1]} ${parsed.year}';
      } else if (today.date.isNotEmpty) {
        dateText = today.date;
      }

      switch (today.status) {
        case 'hadir':
          badgeText = 'Tepat Waktu';
          badgeColor = AppColors.hadir;
          badgeBg = AppColors.hadirBg;
          badgeIcon = Icons.check_circle;
        case 'terlambat':
          badgeText = today.statusLabel;
          badgeColor = const Color(0xFFB45309);
          badgeBg = AppColors.sakitBg;
          badgeIcon = Icons.schedule;
        case 'izin':
          badgeText = 'Izin';
          badgeColor = AppColors.izin;
          badgeBg = AppColors.izinBg;
          badgeIcon = Icons.event_note;
        case 'sakit':
          badgeText = 'Sakit';
          badgeColor = const Color(0xFF8B5A0F);
          badgeBg = AppColors.sakitBg;
          badgeIcon = Icons.sick;
        case 'alpa':
          badgeText = 'Tanpa Keterangan';
          badgeColor = AppColors.error;
          badgeBg = const Color(0xFFFEE2E2);
          badgeIcon = Icons.cancel;
        default:
          badgeText = today.isSchoolDay ? 'Belum Presensi' : 'Hari Libur';
          badgeColor = AppColors.primary;
          badgeBg = AppColors.agendaBg;
          badgeIcon = today.isSchoolDay
              ? Icons.hourglass_empty_rounded
              : Icons.beach_access_rounded;
      }

      if (today.hasCheckedIn && today.checkInAtIso != null) {
        final dt = DateTime.tryParse(today.checkInAtIso!);
        if (dt != null) {
          final wib = dt.toUtc().add(const Duration(hours: 7));
          final hh = wib.hour.toString().padLeft(2, '0');
          final mm = wib.minute.toString().padLeft(2, '0');
          subInfo = 'Tercatat masuk pukul $hh.$mm WIB';
        }
      } else if (!today.isSchoolDay) {
        subInfo = today.holidayTitle ?? 'Tidak ada jadwal presensi hari ini';
      } else {
        subInfo =
            'Jam presensi ${today.openTime} - ${today.closeTime} WIB (Batas ${today.lateAfterTime} WIB)';
      }
    }

    return GestureDetector(
      onTap: () {
        String checkInTimeText = '-';
        if (isAuth && today?.hasCheckedIn == true && today?.checkInAtIso != null) {
          final dt = DateTime.tryParse(today!.checkInAtIso!);
          if (dt != null) {
            final wib = dt.toUtc().add(const Duration(hours: 7));
            checkInTimeText =
                '${wib.hour.toString().padLeft(2, '0')}.${wib.minute.toString().padLeft(2, '0')} WIB';
          }
        }
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PresensiDetailScreen(
              statusLabel: badgeText,
              dateText: dateText,
              checkInTime: checkInTimeText,
              locationText: AuthService.instance.schoolConfig.schoolName,
              note: today?.lateReason ?? subInfo,
              photoUrl: today?.photoUrl,
              isSuccessStatus: !isAuth || today?.status == 'hadir',
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.circle, size: 8, color: AppColors.primary),
                const SizedBox(width: 8),
                const Text(
                  'PRESENSI HARI INI',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.5,
                  ),
                ),
                const Spacer(),
                Text(
                  dateText,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    studentName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(badgeIcon, size: 16, color: badgeColor),
                      const SizedBox(width: 8),
                      Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: badgeColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  size: 14,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    subInfo,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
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

  // ==== LIST RIWAYAT ====
  Widget _buildRecentList(BuildContext context) {
    final records = _attendanceRecords;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.history_rounded,
              size: 18,
              color: AppColors.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AuthService.instance.isAuthenticated
                    ? 'Riwayat Bulanan'
                    : '7 Hari Terakhir',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Text(
              _selectedMonth,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.primary.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_loadError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text(
                    _loadError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: _loadMonthlyData,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Coba Lagi'),
                  ),
                ],
              ),
            ),
          ),
        if (_isLoading && records.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_loadError != null && records.isEmpty)
          const SizedBox.shrink()
        else if (records.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Center(
              child: Text(
                'Belum ada catatan kehadiran pada bulan ini.',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          )
        else
          ...records.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _RiwayatCard(
                item: item,
                onTap: () {
                  if (item.status == 'Izin' || item.status == 'Sakit') {
                    final matchedLeave = AuthService.instance.leaveRequests
                        .cast<LeaveRequestModel?>()
                        .firstWhere(
                          (lr) =>
                              lr != null &&
                              lr.categoryLabel.toLowerCase() ==
                                  item.kategori.toLowerCase(),
                          orElse: () => null,
                        );
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RiwayatIzinDetailScreen(
                          leaveRequest: matchedLeave,
                          kategori: item.kategori,
                          tanggal: item.date,
                          deskripsi: item.status == 'Izin'
                              ? item.statusDetail
                              : null,
                          lampiran: matchedLeave != null
                              ? 'Lampiran_Izin_${matchedLeave.id}.${matchedLeave.attachmentExtension}'
                              : null,
                        ),
                      ),
                    );
                  } else {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PresensiDetailScreen(
                          statusLabel: item.status,
                          dateText: item.date,
                          checkInTime: item.subtitle,
                          locationText:
                              AuthService.instance.schoolConfig.schoolName,
                          note: item.statusDetail.isNotEmpty
                              ? item.statusDetail
                              : null,
                          photoUrl: item.photoUrl,
                          isSuccessStatus:
                              item.status == 'Tepat Waktu' ||
                              item.status == 'Hadir',
                        ),
                      ),
                    );
                  }
                },
              ),
            ),
          ),
      ],
    );
  }

  // ==== TOMBOL UNDUH ====
  Widget _buildDownloadButton() {
    return ElevatedButton(
      onPressed: _isDownloading ? null : _handleDownload,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        disabledBackgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        padding: EdgeInsets.zero,
        elevation: 8,
        shadowColor: AppColors.primary.withValues(alpha: 0.3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [
              AppColors.buttonGradientStart,
              AppColors.buttonGradientEnd,
            ],
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Center(
            child: _isDownloading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.table_chart_outlined,
                        color: Colors.white,
                        size: 20,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Unduh Rekap Bulanan Excel',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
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

// ======================= KOMPONEN STATISTIK =======================
class _StatistikSection extends StatelessWidget {
  const _StatistikSection({this.summary, required this.monthLabel});

  final MonthlyAttendanceSummary? summary;
  final String monthLabel;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final percent = s != null ? s.attendancePercent : 95;
    final progressValue = (percent.clamp(0, 100)) / 100.0;
    final hadirTotal = s != null ? (s.hadir + s.terlambat) : 20;
    final terlambatCount = s?.terlambat ?? 0;
    final izinCount = s?.izin ?? 1;
    final sakitCount = s?.sakit ?? 1;
    final alpaCount = s?.alpa ?? 0;
    final schoolDays = s?.schoolDays ?? 0;

    final subtitleNote = s == null
        ? 'Disiplin sangat baik! Tinggal 2 hari lagi untuk meraih...'
        : 'Tepat waktu ${s.hadir} hari • Terlambat $terlambatCount hari dari $schoolDays hari sekolah';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Statistik Kehadiran',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Rekap $monthLabel',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                children: [
                  Icon(Icons.trending_up, size: 12, color: AppColors.primary),
                  SizedBox(width: 4),
                  Text(
                    'Bulan Ini',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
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
              Row(
                children: [
                  SizedBox(
                    width: 90,
                    height: 90,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 90,
                          height: 90,
                          child: CircularProgressIndicator(
                            value: progressValue,
                            strokeWidth: 8,
                            backgroundColor: AppColors.primarySoft.withValues(
                              alpha: 0.4,
                            ),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.primary,
                            ),
                            strokeCap: StrokeCap.round,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$percent%',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: AppColors.primary,
                              ),
                            ),
                            const Text(
                              'Rating',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              s != null ? '$percent%' : '95.2%',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Text(
                              'Kehadiran',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          subtitleNote,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _statBox(
                      'Hadir',
                      '$hadirTotal',
                      'Hari',
                      Icons.check_circle_outline,
                      AppColors.hadirBg,
                      AppColors.hadir,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _statBox(
                      'Izin',
                      '$izinCount',
                      'Hari',
                      Icons.calendar_today_outlined,
                      AppColors.agendaBg,
                      AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _statBox(
                      'Sakit',
                      '$sakitCount',
                      'Hari',
                      Icons.sick_outlined,
                      AppColors.sakitBg,
                      const Color(0xFF8B5A0F),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _statBox(
                      'Alpa',
                      '$alpaCount',
                      'Hari',
                      Icons.cancel_outlined,
                      alpaCount > 0
                          ? const Color(0xFFFEE2E2)
                          : AppColors.hadirBg,
                      alpaCount > 0 ? AppColors.error : AppColors.hadir,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statBox(
    String label,
    String value,
    String unit,
    IconData icon,
    Color bg,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              Icon(icon, size: 16, color: color),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: color,
                  height: 1,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ======================= KOMPONEN RIWAYAT =======================
class _RiwayatItem {
  final String day;
  final String dayName;
  final String date;
  final String subtitle;
  final String status;
  final String statusDetail;
  final Color statusColor;
  final Color statusBg;
  final bool hasAttachment;
  final String kategori;
  final String? photoUrl;

  _RiwayatItem(
    this.day,
    this.dayName,
    this.date,
    this.subtitle,
    this.status,
    this.statusDetail,
    this.statusColor,
    this.statusBg,
    this.hasAttachment, [
    this.kategori = '',
    this.photoUrl,
  ]);
}

class _RiwayatCard extends StatelessWidget {
  final _RiwayatItem item;
  final VoidCallback onTap;

  const _RiwayatCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final IconData statusIcon = switch (item.status) {
      'Hadir' || 'Tepat Waktu' => Icons.check,
      'Terlambat' => Icons.schedule,
      'Izin' => Icons.calendar_today,
      'Sakit' => Icons.sick,
      _ => Icons.close,
    };

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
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
          children: [
            Container(
              width: 54,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: item.statusBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    item.day,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: item.statusColor,
                      height: 1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.dayName,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: item.statusColor.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.date,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: item.statusBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        statusIcon,
                        size: 10,
                        color: item.statusColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        item.status,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: item.statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.statusDetail.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.statusDetail,
                    style: TextStyle(
                      fontSize: 10,
                      color: item.statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (item.hasAttachment) ...[
                  const SizedBox(height: 4),
                  const Icon(
                    Icons.attach_file,
                    size: 14,
                    color: AppColors.textSecondary,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
