import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../utils/colors.dart';
import '../../widgets/app_header.dart';
import '../../widgets/blur_background.dart';
import 'detail/pengumuman_detail_screen.dart';

class KalenderScreen extends StatefulWidget {
  const KalenderScreen({super.key, this.onBackToHome});

  final VoidCallback? onBackToHome;

  @override
  State<KalenderScreen> createState() => _KalenderScreenState();
}

class _KalenderScreenState extends State<KalenderScreen> {
  late DateTime _currentDate;
  final DateTime _today = DateTime.now();

  bool _isLoading = false;
  String? _loadError;
  int? _selectedDay;
  StudentCalendarAttendanceResult? _calendarResult;
  List<CalendarEventModel> _monthEvents = const [];
  List<AnnouncementModel> _announcements = const [];

  @override
  void initState() {
    super.initState();
    _currentDate = DateTime(_today.year, _today.month);
    if (AuthService.instance.isAuthenticated) {
      _loadCalendarAndAnnouncements();
    }
  }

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

  String get _monthLabel =>
      '${_monthNames[_currentDate.month - 1]} ${_currentDate.year}';

  String get _monthKey =>
      '${_currentDate.year}-${_currentDate.month.toString().padLeft(2, '0')}';

  int get _daysInMonth =>
      DateTime(_currentDate.year, _currentDate.month + 1, 0).day;

  int get _firstWeekday =>
      DateTime(_currentDate.year, _currentDate.month, 1).weekday;

  String _dateKeyForDay(int day) {
    final m = _currentDate.month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '${_currentDate.year}-$m-$d';
  }

  String _formatDate(String ymd) {
    final dt = DateTime.tryParse(ymd);
    if (dt == null) return ymd;
    return '${dt.day} ${_shortMonths[dt.month - 1]} ${dt.year}';
  }

  Future<void> _loadCalendarAndAnnouncements() async {
    if (!AuthService.instance.isAuthenticated) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<Object>([
        AuthService.instance.fetchCalendarAttendance(month: _monthKey),
        AuthService.instance.fetchCalendarEvents(month: _monthKey),
        AuthService.instance.fetchAnnouncements(),
      ]);
      if (!mounted) return;
      final cal = results[0] as StudentCalendarAttendanceResult;
      final events = results[1] as List<CalendarEventModel>;
      final announcements = results[2] as List<AnnouncementModel>;
      setState(() {
        _calendarResult = cal;
        _monthEvents = events.isNotEmpty ? events : cal.events;
        _announcements = announcements;
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => _loadError = err.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadError = 'Gagal memuat kalender & pengumuman.');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _prevMonth() {
    setState(() {
      _currentDate = DateTime(_currentDate.year, _currentDate.month - 1);
      _selectedDay = null;
    });
    _loadCalendarAndAnnouncements();
  }

  void _nextMonth() {
    setState(() {
      _currentDate = DateTime(_currentDate.year, _currentDate.month + 1);
      _selectedDay = null;
    });
    _loadCalendarAndAnnouncements();
  }

  Map<String, CalendarDayMarkModel> get _marksByDate {
    final map = <String, CalendarDayMarkModel>{};
    for (final mark in _calendarResult?.calendarMarks ?? const []) {
      map[mark.date] = mark;
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    return BlurBackground(
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadCalendarAndAnnouncements,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppHeader(
                  title: 'M-Class',
                  subtitle: 'Kalender',
                  onBack: widget.onBackToHome,
                  notificationFromTabIndex: 2,
                ),
                const SizedBox(height: 14),
                _buildMonthSwitcher(),
                if (_loadError != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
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
                          onPressed: _isLoading
                              ? null
                              : _loadCalendarAndAnnouncements,
                          child: const Text(
                            'Muat Ulang',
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
                ],
                const SizedBox(height: 14),
                _buildStatRow(),
                const SizedBox(height: 14),
                _buildCalendarCard(),
                if (_selectedDay != null) ...[
                  const SizedBox(height: 12),
                  _buildSelectedDayDetail(_selectedDay!),
                ],
                if (_monthEvents.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _buildAgendaSection(),
                ],
                const SizedBox(height: 20),
                _buildPengumumanSection(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMonthSwitcher() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: _prevMonth,
            icon: const Icon(
              Icons.chevron_left,
              color: AppColors.primary,
              size: 24,
            ),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.calendar_month,
                  color: AppColors.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  _monthLabel,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _nextMonth,
            icon: const Icon(
              Icons.chevron_right,
              color: AppColors.primary,
              size: 24,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatRow() {
    final isAuth = AuthService.instance.isAuthenticated;
    final cal = _calendarResult;
    final hadirVal = isAuth
        ? '${(cal?.summary.hadir ?? 0) + (cal?.summary.terlambat ?? 0)}'
        : '20';
    final izinVal = isAuth
        ? '${(cal?.summary.izin ?? 0) + (cal?.summary.sakit ?? 0)}'
        : '2';
    final liburVal = isAuth
        ? '${_monthEvents.where((e) => e.category == 'holiday').length}'
        : '3';
    final agendaVal = isAuth
        ? '${_monthEvents.where((e) => e.category != 'holiday').length}'
        : '0';

    return Row(
      children: [
        Expanded(
          child: _statPill(hadirVal, 'Hadir', AppColors.hadirBg, AppColors.hadir),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statPill(
            izinVal,
            'Izin/Sakit',
            AppColors.izinBg,
            const Color(0xFF8B5A0F),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statPill(liburVal, 'Libur', AppColors.liburBg, AppColors.libur),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statPill(
            agendaVal,
            'Agenda',
            AppColors.primarySoft,
            AppColors.primary,
          ),
        ),
      ],
    );
  }

  Widget _statPill(String value, String label, Color bg, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: color,
              height: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarCard() {
    final leadingEmpty = _firstWeekday - 1;
    final totalCells = leadingEmpty + _daysInMonth;
    final totalRows = (totalCells / 7).ceil();
    final marks = _marksByDate;

    return Container(
      padding: const EdgeInsets.all(14),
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
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          Row(
            children: ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min']
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: (d == 'Sab' || d == 'Min')
                              ? AppColors.libur
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 10),
          ...List.generate(totalRows, (row) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: List.generate(7, (col) {
                  final cellIndex = row * 7 + col;
                  final day = cellIndex - leadingEmpty + 1;
                  if (day < 1 || day > _daysInMonth) {
                    return const Expanded(child: SizedBox(height: 40));
                  }
                  final mark = marks[_dateKeyForDay(day)];
                  return Expanded(child: _buildDayCell(day, mark));
                }),
              ),
            );
          }),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.inputFill,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Wrap(
              spacing: 14,
              runSpacing: 8,
              children: [
                _legend(AppColors.hadir, 'Hadir'),
                _legend(AppColors.izin, 'Izin/Sakit'),
                _legend(AppColors.libur, 'Libur'),
                _legend(AppColors.primary, 'Agenda'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayCell(int day, CalendarDayMarkModel? mark) {
    final isToday =
        _currentDate.year == _today.year &&
        _currentDate.month == _today.month &&
        day == _today.day;
    final isSelected = _selectedDay == day;

    final weekdayCol = (day + _firstWeekday - 2) % 7;
    final isWeekend = weekdayCol == 5 || weekdayCol == 6;

    Color? dotColor;
    bool isHolidayDay = isWeekend;

    if (AuthService.instance.isAuthenticated && mark != null) {
      isHolidayDay = mark.isHoliday || !mark.isSchoolDay;
      switch (mark.attendanceStatus) {
        case 'hadir':
          dotColor = AppColors.hadir;
        case 'terlambat':
          dotColor = const Color(0xFFB45309);
        case 'izin':
        case 'sakit':
          dotColor = AppColors.izin;
        case 'alpa':
          dotColor = AppColors.error;
        default:
          if (mark.isHoliday) {
            dotColor = AppColors.libur;
          } else if (mark.eventTitles.isNotEmpty) {
            dotColor = AppColors.primary;
          }
      }
      if (mark.eventTitles.isNotEmpty && dotColor == null) {
        dotColor = AppColors.primary;
      }
    } else if (!AuthService.instance.isAuthenticated) {
      dotColor = isWeekend
          ? AppColors.libur
          : (day % 7 == 0 || day % 11 == 0 ? AppColors.izin : AppColors.hadir);
    }

    return GestureDetector(
      onTap: () => setState(() {
        _selectedDay = _selectedDay == day ? null : day;
      }),
      child: Container(
        height: 40,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(
          color: isToday
              ? AppColors.primary
              : isSelected
              ? AppColors.primarySoft
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isSelected && !isToday
              ? Border.all(color: AppColors.primary, width: 1.5)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$day',
              style: TextStyle(
                fontSize: 13,
                fontWeight: isToday || isSelected
                    ? FontWeight.w800
                    : FontWeight.w600,
                color: isToday
                    ? Colors.white
                    : isHolidayDay
                    ? AppColors.libur
                    : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (dotColor != null)
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isToday ? Colors.white : dotColor,
                    ),
                  ),
                if (mark != null &&
                    mark.eventTitles.isNotEmpty &&
                    dotColor != AppColors.primary) ...[
                  const SizedBox(width: 2),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isToday ? Colors.white : AppColors.primary,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedDayDetail(int day) {
    final dateKey = _dateKeyForDay(day);
    final mark = _marksByDate[dateKey];
    final statusLabel = switch (mark?.attendanceStatus) {
      'hadir' => 'Tepat Waktu',
      'terlambat' => 'Terlambat',
      'izin' => 'Izin',
      'sakit' => 'Sakit',
      'alpa' => 'Tanpa Keterangan',
      'belum_presensi' => 'Belum Presensi',
      _ => (mark?.isHoliday == true || mark?.isSchoolDay == false)
          ? 'Hari Libur'
          : 'Tidak ada catatan presensi',
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _formatDate(dateKey),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Status Kehadiran: $statusLabel',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
          if (mark != null && mark.eventTitles.isNotEmpty) ...[
            const SizedBox(height: 6),
            ...mark.eventTitles.map(
              (title) => Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  children: [
                    const Icon(
                      Icons.event_note,
                      size: 13,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAgendaSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.event_available, size: 18, color: AppColors.primary),
            SizedBox(width: 8),
            Text(
              'Agenda & Hari Libur Bulan Ini',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ..._monthEvents.map((ev) {
          final isHoliday = ev.category == 'holiday';
          final color = isHoliday ? AppColors.libur : AppColors.primary;
          final bg = isHoliday ? AppColors.liburBg : AppColors.primarySoft;
          final range = ev.endDate != null && ev.endDate != ev.eventDate
              ? '${_formatDate(ev.eventDate)} - ${_formatDate(ev.endDate!)}'
              : _formatDate(ev.eventDate);
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    ev.categoryLabel,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ev.title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        range,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _legend(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  (Color, Color) _tagStyle(String category) {
    switch (category) {
      case 'holiday':
        return (AppColors.libur, AppColors.liburBg);
      case 'important':
        return (AppColors.error, const Color(0xFFFEE2E2));
      case 'achievement':
        return (AppColors.hadir, AppColors.hadirBg);
      case 'activity':
        return (const Color(0xFF8B5A0F), AppColors.sakitBg);
      default:
        return (AppColors.primary, AppColors.primarySoft);
    }
  }

  Widget _buildPengumumanSection() {
    final isAuth = AuthService.instance.isAuthenticated;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.campaign_outlined,
              size: 20,
              color: AppColors.primary,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Pengumuman Sekolah',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                isAuth
                    ? '${_announcements.length} Pengumuman'
                    : '2 Pengumuman Baru',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (isAuth) ...[
          if (_isLoading && _announcements.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_loadError != null && _announcements.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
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
                    onPressed: _loadCalendarAndAnnouncements,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Muat Ulang'),
                  ),
                ],
              ),
            )
          else if (_announcements.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Center(
                child: Text(
                  'Belum ada pengumuman sekolah saat ini.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            )
          else
            ..._announcements.map((item) {
              final (tagColor, tagBg) = _tagStyle(item.category);
              final startDate = _formatDate(item.publishDate);
              final endDate =
                  item.endDate != null && item.endDate!.isNotEmpty
                  ? _formatDate(item.endDate!)
                  : null;
              final subtitle = endDate != null && endDate != startDate
                  ? 'Pelaksanaan: $startDate - $endDate'
                  : 'Tanggal: $startDate';
              final source = item.audience == 'semua'
                  ? 'Sekolah (Semua Warga Sekolah)'
                  : 'Sekolah (Target: ${item.audience})';

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildPengumumanCard(
                  context,
                  announcementId: item.id,
                  tag: item.categoryLabel,
                  tagColor: tagColor,
                  tagBg: tagBg,
                  date: startDate,
                  title: item.title,
                  subtitle: subtitle,
                  body: item.description,
                  source: source,
                ),
              );
            }),
        ] else ...[
          _buildPengumumanCard(
            context,
            tag: 'Libur Nasional',
            tagColor: AppColors.libur,
            tagBg: AppColors.liburBg,
            date: '22 Mar 2026',
            title: 'Libur Bersama Awal Ramadhan 1446 H',
            subtitle: 'Pelaksanaan: 29 - 31 Maret 2026',
            body:
                'Seluruh kegiatan belajar mengajar tatap muka ditiadakan. Siswa diimbau memanfaatkan waktu untuk belajar mandiri di rumah masing-masing.',
            source: 'Kesiswaan & Kurikulum',
          ),
          const SizedBox(height: 12),
          _buildPengumumanCard(
            context,
            tag: 'Akademik',
            tagColor: AppColors.primary,
            tagBg: AppColors.primarySoft,
            date: '20 Mar 2026',
            title: 'Penilaian Tengah Semester (PTS) Genap',
            subtitle: 'Mulai: 10 April 2026',
            body:
                'Syarat Keikutsertaan: Presensi wajib minimal 90% dan bebas tanggungan administrasi. Jadwal ujian per mata pelajaran dapat diakses melalui portal siswa.',
            source: 'Waka Kurikulum',
          ),
        ],
      ],
    );
  }

  Widget _buildPengumumanCard(
    BuildContext context, {
    int? announcementId,
    required String tag,
    required Color tagColor,
    required Color tagBg,
    required String date,
    required String title,
    required String subtitle,
    required String body,
    required String source,
  }) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PengumumanDetailScreen(
              announcementId: announcementId,
              tag: tag,
              tagColor: tagColor,
              tagBg: tagBg,
              date: date,
              title: title,
              subtitle: subtitle,
              body: body,
              source: source,
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: tagBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.campaign_outlined, size: 10, color: tagColor),
                      const SizedBox(width: 4),
                      Text(
                        tag,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: tagColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(
                  date,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 12,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.person_outline,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    source,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    children: [
                      Text(
                        'Baca Selengkapnya',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(
                        Icons.arrow_forward,
                        size: 12,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
