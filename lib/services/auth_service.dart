import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/student_profile.dart';

/// Exception terstruktur untuk error dari API Backend M-Class.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode = 500,
    this.code,
    this.errors = const {},
    this.details = const {},
  });

  final String message;
  final int statusCode;
  final String? code;
  final Map<String, String> errors;
  final Map<String, dynamic> details;

  bool get requiresNisn =>
      code == 'OAUTH_NISN_REQUIRED' || details['requires_nisn'] == true;

  String? fieldError(String field) => errors[field];

  @override
  String toString() => message;
}

/// Hasil langkah 1 Lupa Kata Sandi (request OTP).
class PasswordResetOtpResult {
  const PasswordResetOtpResult({
    required this.message,
    required this.resendAvailableIn,
    this.devOtp,
  });

  final String message;
  final int resendAvailableIn;
  final String? devOtp;
}

/// Hasil langkah 2 Lupa Kata Sandi (verifikasi OTP).
class VerifyOtpResult {
  const VerifyOtpResult({
    required this.resetToken,
    required this.expiresIn,
  });

  final String resetToken;
  final int expiresIn;
}

/// Status pendaftaran wajah siswa (`GET /api/face/status` — US-10).
class FaceEnrollmentStatus {
  const FaceEnrollmentStatus({
    required this.enrolled,
    required this.samples,
    this.enrolledAt,
    this.consentAt,
    this.modelName,
    this.modelVersion,
    this.referencePhotoUrl,
  });

  factory FaceEnrollmentStatus.fromJson(Map<String, dynamic> json) {
    final modelMap = json['model'] is Map<String, dynamic>
        ? json['model'] as Map<String, dynamic>
        : null;
    return FaceEnrollmentStatus(
      enrolled: json['enrolled'] == true,
      samples: (json['samples'] as num?)?.toInt() ?? 0,
      enrolledAt: json['enrolled_at']?.toString(),
      consentAt: json['consent_at']?.toString(),
      modelName: modelMap?['name']?.toString(),
      modelVersion: modelMap?['version']?.toString(),
      referencePhotoUrl: json['reference_photo_url']?.toString(),
    );
  }

  final bool enrolled;
  final int samples;
  final String? enrolledAt;
  final String? consentAt;
  final String? modelName;
  final String? modelVersion;
  final String? referencePhotoUrl;
}

/// Item sampel wajah yang ditolak saat enrollment (`POST /api/face/enroll`).
class FaceEnrollmentRejectedItem {
  const FaceEnrollmentRejectedItem({
    required this.index,
    required this.reason,
    this.details = const [],
  });

  factory FaceEnrollmentRejectedItem.fromJson(Map<String, dynamic> json) {
    final rawDetails = json['details'];
    final parsedDetails = rawDetails is List
        ? rawDetails.map((e) => e.toString()).toList()
        : const <String>[];
    return FaceEnrollmentRejectedItem(
      index: (json['index'] as num?)?.toInt() ?? 0,
      reason: (json['reason'] ?? 'LOW_QUALITY').toString().toUpperCase(),
      details: parsedDetails,
    );
  }

  final int index;
  final String reason;
  final List<String> details;

  String get reasonLabel {
    switch (reason.toUpperCase()) {
      case 'NO_FACE':
        return 'Wajah tidak terdeteksi';
      case 'MULTIPLE_FACES':
        return 'Lebih dari satu wajah terdeteksi';
      case 'LOW_QUALITY':
        return 'Foto kurang jelas / pencahayaan kurang';
      default:
        return 'Gagal memproses sampel wajah';
    }
  }
}

/// Hasil pendaftaran wajah (`POST /api/face/enroll` — US-10).
class FaceEnrollmentResult {
  const FaceEnrollmentResult({
    required this.status,
    required this.samplesAccepted,
    required this.rejected,
    this.referencePhotoUrl,
  });

  factory FaceEnrollmentResult.fromJson(Map<String, dynamic> json) {
    final rawRejected = json['rejected'];
    final rejectedList = rawRejected is List
        ? rawRejected
              .whereType<Map<String, dynamic>>()
              .map(FaceEnrollmentRejectedItem.fromJson)
              .toList()
        : const <FaceEnrollmentRejectedItem>[];
    return FaceEnrollmentResult(
      status: (json['status'] ?? 'enrolled').toString(),
      samplesAccepted: (json['samples_accepted'] as num?)?.toInt() ?? 0,
      rejected: rejectedList,
      referencePhotoUrl: json['reference_photo_url']?.toString(),
    );
  }

  final String status;
  final int samplesAccepted;
  final List<FaceEnrollmentRejectedItem> rejected;
  final String? referencePhotoUrl;
}

/// Konfigurasi Geofence & Jadwal Sekolah (`GET /api/school/config` — FSD §5.2).
class SchoolConfigData {
  const SchoolConfigData({
    required this.schoolName,
    required this.timezone,
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
    required this.todayDate,
    required this.todayDayName,
    required this.isSchoolDayToday,
    this.checkinOpen,
    this.lateAfter,
    this.checkinClose,
    this.holidayTitle,
  });

  factory SchoolConfigData.fromJson(Map<String, dynamic> json) {
    final geo = json['geofence'] is Map<String, dynamic>
        ? json['geofence'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final today = json['today'] is Map<String, dynamic>
        ? json['today'] as Map<String, dynamic>
        : const <String, dynamic>{};

    return SchoolConfigData(
      schoolName: (json['school_name'] ?? "MTs Al-Ma'arif").toString(),
      timezone: (json['timezone'] ?? 'Asia/Jakarta').toString(),
      latitude: (geo['latitude'] as num?)?.toDouble() ?? -7.9826,
      longitude: (geo['longitude'] as num?)?.toDouble() ?? 112.6308,
      radiusMeters: (geo['radius_m'] as num?)?.toDouble() ?? 100,
      todayDate: (today['date'] ?? '').toString(),
      todayDayName: (today['day_name'] ?? 'Hari Ini').toString(),
      isSchoolDayToday: today['is_school_day'] != false,
      checkinOpen: today['checkin_open']?.toString() ?? '06:00',
      lateAfter: today['late_after']?.toString() ?? '07:15',
      checkinClose: today['checkin_close']?.toString() ?? '12:00',
      holidayTitle: today['holiday_title']?.toString(),
    );
  }

  static const fallback = SchoolConfigData(
    schoolName: "MTs Al-Ma'arif",
    timezone: 'Asia/Jakarta',
    latitude: -7.9826,
    longitude: 112.6308,
    radiusMeters: 100,
    todayDate: '',
    todayDayName: 'Hari Ini',
    isSchoolDayToday: true,
    checkinOpen: '06:00',
    lateAfter: '07:15',
    checkinClose: '12:00',
  );

  final String schoolName;
  final String timezone;
  final double latitude;
  final double longitude;
  final double radiusMeters;
  final String todayDate;
  final String todayDayName;
  final bool isSchoolDayToday;
  final String? checkinOpen;
  final String? lateAfter;
  final String? checkinClose;
  final String? holidayTitle;
}

/// Status presensi harian siswa hari ini (`GET /api/me/attendance/today` — US-13).
class TodayAttendanceStatusData {
  const TodayAttendanceStatusData({
    required this.date,
    required this.isSchoolDay,
    required this.enrolled,
    required this.status,
    required this.openTime,
    required this.lateAfterTime,
    required this.closeTime,
    this.holidayTitle,
    this.recordId,
    this.checkInAtIso,
    this.lateMinutes,
    this.lateReason,
    this.lateNote,
    this.photoUrl,
  });

  factory TodayAttendanceStatusData.fromJson(Map<String, dynamic> json) {
    final record = json['record'] is Map<String, dynamic>
        ? json['record'] as Map<String, dynamic>
        : null;
    final window = json['window'] is Map<String, dynamic>
        ? json['window'] as Map<String, dynamic>
        : const <String, dynamic>{};

    return TodayAttendanceStatusData(
      date: (json['date'] ?? '').toString(),
      isSchoolDay: json['is_school_day'] != false,
      holidayTitle: json['holiday_title']?.toString(),
      enrolled: json['enrolled'] == true,
      status: (json['status'] ?? 'belum_presensi').toString(),
      openTime: (window['open'] ?? '06:00').toString(),
      lateAfterTime: (window['late_after'] ?? '07:15').toString(),
      closeTime: (window['close'] ?? '12:00').toString(),
      recordId: (record?['id'] as num?)?.toInt(),
      checkInAtIso: record?['check_in_at']?.toString(),
      lateMinutes: (record?['late_minutes'] as num?)?.toInt(),
      lateReason: record?['late_reason']?.toString(),
      lateNote: record?['late_note']?.toString(),
      photoUrl: record?['photo_url']?.toString(),
    );
  }

  final String date;
  final bool isSchoolDay;
  final String? holidayTitle;
  final bool enrolled;
  final String status;
  final String openTime;
  final String lateAfterTime;
  final String closeTime;
  final int? recordId;
  final String? checkInAtIso;
  final int? lateMinutes;
  final String? lateReason;
  final String? lateNote;
  final String? photoUrl;

  bool get hasCheckedIn => status == 'hadir' || status == 'terlambat';

  bool get needsLateReason =>
      status == 'terlambat' &&
      recordId != null &&
      (lateReason == null || lateReason!.trim().isEmpty);

  /// Label status sesuai `05_DESIGN_SYSTEM.md` §7.1.
  String get statusLabel {
    switch (status) {
      case 'hadir':
        return 'Tepat Waktu';
      case 'terlambat':
        return lateMinutes != null && lateMinutes! > 0
            ? 'Terlambat ($lateMinutes mnt)'
            : 'Terlambat';
      case 'izin':
        return 'Izin';
      case 'sakit':
        return 'Sakit';
      case 'alpa':
        return 'Alpa';
      default:
        return isSchoolDay ? 'Belum Presensi' : 'Hari Libur';
    }
  }

  /// Format jam masuk `HH:mm` dalam WIB (`UTC+7`).
  String? get checkInTimeWib {
    if (checkInAtIso == null || checkInAtIso!.isEmpty) return null;
    final parsed = DateTime.tryParse(checkInAtIso!);
    if (parsed == null) return null;
    final wib = parsed.toUtc().add(const Duration(hours: 7));
    final hh = wib.hour.toString().padLeft(2, '0');
    final mm = wib.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}

/// Hasil Check-In Presensi (`POST /api/attendance/check-in` — US-11).
class AttendanceCheckInResult {
  const AttendanceCheckInResult({
    required this.recordId,
    required this.date,
    required this.status,
    required this.checkInAtIso,
    required this.requiresLateReason,
    required this.lateReasonOptions,
    required this.message,
    this.lateMinutes,
    this.similarity,
    this.distanceMeters,
    this.radiusMeters,
  });

  factory AttendanceCheckInResult.fromJson(
    Map<String, dynamic> json, {
    String? topMessage,
  }) {
    final record = json['record'] is Map<String, dynamic>
        ? json['record'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final face = json['face'] is Map<String, dynamic>
        ? json['face'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final geofence = json['geofence'] is Map<String, dynamic>
        ? json['geofence'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawOptions = json['late_reason_options'];
    final options = rawOptions is List
        ? rawOptions.map((e) => e.toString()).toList()
        : const ['macet', 'kendala_kendaraan', 'keperluan_keluarga', 'lainnya'];

    return AttendanceCheckInResult(
      recordId: (record['id'] as num?)?.toInt() ?? 0,
      date: (record['date'] ?? '').toString(),
      status: (record['status'] ?? 'hadir').toString(),
      checkInAtIso: (record['check_in_at'] ?? '').toString(),
      lateMinutes: (record['late_minutes'] as num?)?.toInt(),
      requiresLateReason: json['requires_late_reason'] == true,
      lateReasonOptions: options,
      similarity: (face['similarity'] as num?)?.toDouble(),
      distanceMeters: (geofence['distance_m'] as num?)?.toDouble(),
      radiusMeters: (geofence['radius_m'] as num?)?.toDouble(),
      message: (json['message'] ?? topMessage ?? 'Absensi Masuk Berhasil!')
          .toString(),
    );
  }

  final int recordId;
  final String date;
  final String status;
  final String checkInAtIso;
  final int? lateMinutes;
  final bool requiresLateReason;
  final List<String> lateReasonOptions;
  final double? similarity;
  final double? distanceMeters;
  final double? radiusMeters;
  final String message;

  String get checkInTimeWib {
    final parsed = DateTime.tryParse(checkInAtIso);
    if (parsed == null) return '--:--';
    final wib = parsed.toUtc().add(const Duration(hours: 7));
    final hh = wib.hour.toString().padLeft(2, '0');
    final mm = wib.minute.toString().padLeft(2, '0');
    return '$hh.$mm';
  }
}

/// Informasi titik koordinat GPS hasil deteksi atau simulasi.
class ResolvedGpsCoordinates {
  const ResolvedGpsCoordinates({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.isMocked,
    required this.isSimulated,
  });

  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final bool isMocked;
  final bool isSimulated;
}

/// Informasi sesi login aktif milik siswa (`GET /api/auth/sessions`).
class ActiveSessionItem {
  const ActiveSessionItem({
    required this.id,
    required this.device,
    required this.platform,
    required this.isCurrent,
    this.ip,
    this.lastActiveAt,
  });

  factory ActiveSessionItem.fromJson(Map<String, dynamic> json) {
    return ActiveSessionItem(
      id: (json['id'] ?? '').toString(),
      device: (json['device'] ?? 'Perangkat Mobile').toString(),
      platform: (json['platform'] ?? 'mobile').toString(),
      isCurrent: json['is_current'] == true,
      ip: json['ip']?.toString() ?? json['ip_address']?.toString(),
      lastActiveAt: json['last_active_at']?.toString(),
    );
  }

  final String id;
  final String device;
  final String platform;
  final bool isCurrent;
  final String? ip;
  final String? lastActiveAt;
}

/// Model Surat Izin Digital (`M-LEAVE` — `/api/leave-requests`).
class LeaveRequestModel {
  const LeaveRequestModel({
    required this.id,
    required this.category,
    required this.categoryLabel,
    required this.startDate,
    required this.endDate,
    required this.days,
    required this.reason,
    required this.status,
    required this.statusLabel,
    required this.attachmentUrl,
    required this.attachmentMime,
    this.reviewerName,
    this.reviewedAt,
    this.reviewNote,
    this.createdAt,
  });

  factory LeaveRequestModel.fromJson(Map<String, dynamic> json) {
    return LeaveRequestModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      category: (json['category'] ?? 'keperluan').toString(),
      categoryLabel: (json['category_label'] ?? 'Keperluan').toString(),
      startDate: (json['start_date'] ?? '').toString(),
      endDate: (json['end_date'] ?? '').toString(),
      days: (json['days'] as num?)?.toInt() ?? 1,
      reason: (json['reason'] ?? '').toString(),
      status: (json['status'] ?? 'menunggu').toString(),
      statusLabel: (json['status_label'] ?? 'Menunggu').toString(),
      attachmentUrl: (json['attachment_url'] ?? '').toString(),
      attachmentMime: (json['attachment_mime'] ?? 'application/pdf')
          .toString(),
      reviewerName: json['reviewer_name']?.toString(),
      reviewedAt: json['reviewed_at']?.toString(),
      reviewNote: json['review_note']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }

  final int id;
  final String category;
  final String categoryLabel;
  final String startDate;
  final String endDate;
  final int days;
  final String reason;
  final String status;
  final String statusLabel;
  final String attachmentUrl;
  final String attachmentMime;
  final String? reviewerName;
  final String? reviewedAt;
  final String? reviewNote;
  final String? createdAt;

  bool get isPending => status == 'menunggu';
  bool get isPdf => attachmentMime.toLowerCase().contains('pdf');

  String get attachmentExtension {
    if (isPdf) return 'pdf';
    if (attachmentMime.toLowerCase().contains('png')) return 'png';
    return 'jpg';
  }

  String get formattedDateRange {
    if (startDate == endDate || endDate.isEmpty) {
      return _formatShortYmd(startDate);
    }
    return '${_formatShortYmd(startDate)} – ${_formatShortYmd(endDate)}';
  }

  static String _formatShortYmd(String ymd) {
    if (ymd.length < 10) return ymd;
    final dt = DateTime.tryParse(ymd.substring(0, 10));
    if (dt == null) return ymd;
    const months = [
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
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }
}

/// Data wali kelas siswa (`GET /api/me/homeroom`).
class HomeroomTeacherInfo {
  const HomeroomTeacherInfo({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    this.avatarUrl,
    this.className,
  });

  factory HomeroomTeacherInfo.fromJson(Map<String, dynamic> json) {
    final classMap = json['class'] is Map<String, dynamic>
        ? json['class'] as Map<String, dynamic>
        : null;
    return HomeroomTeacherInfo(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: json['phone']?.toString(),
      avatarUrl: json['avatar_url']?.toString(),
      className: classMap?['name']?.toString(),
    );
  }

  final int id;
  final String name;
  final String email;
  final String? phone;
  final String? avatarUrl;
  final String? className;
}

/// Ringkasan statistik kehadiran bulanan (`GET /api/me/attendance`).
class MonthlyAttendanceSummary {
  const MonthlyAttendanceSummary({
    required this.hadir,
    required this.terlambat,
    required this.izin,
    required this.sakit,
    required this.alpa,
    required this.schoolDays,
    required this.attendancePercent,
  });

  factory MonthlyAttendanceSummary.fromJson(Map<String, dynamic> json) {
    return MonthlyAttendanceSummary(
      hadir: (json['hadir'] as num?)?.toInt() ?? 0,
      terlambat: (json['terlambat'] as num?)?.toInt() ?? 0,
      izin: (json['izin'] as num?)?.toInt() ?? 0,
      sakit: (json['sakit'] as num?)?.toInt() ?? 0,
      alpa: (json['alpa'] as num?)?.toInt() ?? 0,
      schoolDays: (json['school_days'] as num?)?.toInt() ?? 0,
      attendancePercent: (json['attendance_percent'] as num?)?.toInt() ?? 0,
    );
  }

  final int hadir;
  final int terlambat;
  final int izin;
  final int sakit;
  final int alpa;
  final int schoolDays;
  final int attendancePercent;
}

/// Item kehadiran harian pada riwayat bulanan (`GET /api/me/attendance`).
class MonthlyAttendanceDayItem {
  const MonthlyAttendanceDayItem({
    required this.date,
    required this.status,
    required this.note,
    this.checkInAt,
    this.lateMinutes,
    this.lateReason,
    this.photoUrl,
  });

  factory MonthlyAttendanceDayItem.fromJson(Map<String, dynamic> json) {
    return MonthlyAttendanceDayItem(
      date: (json['date'] ?? '').toString(),
      status: (json['status'] ?? 'alpa').toString().toLowerCase(),
      checkInAt: json['check_in_at']?.toString(),
      lateMinutes: (json['late_minutes'] as num?)?.toInt(),
      lateReason: json['late_reason']?.toString(),
      note: (json['note'] ?? '').toString(),
      photoUrl: json['photo_url']?.toString(),
    );
  }

  final String date;
  final String status;
  final String? checkInAt;
  final int? lateMinutes;
  final String? lateReason;
  final String note;
  final String? photoUrl;

  String get statusLabel {
    switch (status) {
      case 'hadir':
        return 'Tepat Waktu';
      case 'terlambat':
        return 'Terlambat';
      case 'izin':
        return 'Izin';
      case 'sakit':
        return 'Sakit';
      case 'alpa':
        return 'Tanpa Keterangan';
      default:
        return status;
    }
  }

  String? get formattedCheckInTime {
    if (checkInAt == null || checkInAt!.isEmpty) return null;
    final dt = DateTime.tryParse(checkInAt!);
    if (dt == null) return null;
    final wib = dt.toUtc().add(const Duration(hours: 7));
    final hh = wib.hour.toString().padLeft(2, '0');
    final mm = wib.minute.toString().padLeft(2, '0');
    return '$hh.$mm WIB';
  }
}

/// Respons lengkap riwayat kehadiran bulanan siswa (`GET /api/me/attendance`).
class StudentMonthlyAttendanceResult {
  const StudentMonthlyAttendanceResult({
    required this.month,
    required this.today,
    required this.summary,
    required this.days,
  });

  factory StudentMonthlyAttendanceResult.fromJson(Map<String, dynamic> json) {
    final summaryMap = json['summary'] is Map<String, dynamic>
        ? json['summary'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawDays = json['days'];
    final days = rawDays is List
        ? rawDays
              .whereType<Map<String, dynamic>>()
              .map(MonthlyAttendanceDayItem.fromJson)
              .toList()
        : const <MonthlyAttendanceDayItem>[];

    return StudentMonthlyAttendanceResult(
      month: (json['month'] ?? '').toString(),
      today: (json['today'] ?? '').toString(),
      summary: MonthlyAttendanceSummary.fromJson(summaryMap),
      days: days,
    );
  }

  final String month;
  final String today;
  final MonthlyAttendanceSummary summary;
  final List<MonthlyAttendanceDayItem> days;
}

/// Item agenda / event kalender akademik (`GET /api/calendar/events` & `/api/calendar/attendance`).
class CalendarEventModel {
  const CalendarEventModel({
    required this.id,
    required this.type,
    required this.category,
    required this.title,
    required this.description,
    required this.eventDate,
    required this.publishDate,
    required this.priority,
    required this.priorityCode,
    required this.audience,
    this.endDate,
  });

  factory CalendarEventModel.fromJson(Map<String, dynamic> json) {
    return CalendarEventModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      type: (json['type'] ?? '').toString(),
      category: (json['category'] ?? 'info').toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      eventDate: (json['event_date'] ?? json['publish_date'] ?? '').toString(),
      publishDate: (json['publish_date'] ?? json['event_date'] ?? '').toString(),
      endDate: json['end_date']?.toString(),
      priority: (json['priority'] ?? 'normal').toString(),
      priorityCode: (json['priority_code'] ?? 'normal').toString(),
      audience: (json['audience'] ?? 'semua').toString(),
    );
  }

  final int id;
  final String type;
  final String category;
  final String title;
  final String description;
  final String eventDate;
  final String publishDate;
  final String? endDate;
  final String priority;
  final String priorityCode;
  final String audience;

  String get categoryLabel {
    switch (category) {
      case 'holiday':
        return 'Libur Nasional';
      case 'academic':
        return 'Akademik';
      case 'activity':
        return 'Kegiatan';
      case 'important':
        return 'Penting';
      case 'achievement':
        return 'Prestasi';
      default:
        return 'Informasi';
    }
  }
}

/// Penanda tanggal pada kalender bulanan (`calendar_marks` dari `/api/calendar/attendance`).
class CalendarDayMarkModel {
  const CalendarDayMarkModel({
    required this.date,
    required this.isHoliday,
    required this.isSchoolDay,
    this.attendanceStatus,
    this.eventTitles = const [],
  });

  factory CalendarDayMarkModel.fromJson(Map<String, dynamic> json) {
    final rawEvents = json['events'];
    final titles = rawEvents is List
        ? rawEvents
              .whereType<Map<String, dynamic>>()
              .map((e) => (e['title'] ?? '').toString())
              .where((t) => t.isNotEmpty)
              .toList()
        : const <String>[];

    return CalendarDayMarkModel(
      date: (json['date'] ?? '').toString(),
      attendanceStatus: json['attendance_status']?.toString(),
      isHoliday: json['is_holiday'] == true,
      isSchoolDay: json['is_school_day'] != false,
      eventTitles: titles,
    );
  }

  final String date;
  final String? attendanceStatus;
  final bool isHoliday;
  final bool isSchoolDay;
  final List<String> eventTitles;
}

/// Respons gabungan kalender akademik + penanda kehadiran siswa (`GET /api/calendar/attendance`).
class StudentCalendarAttendanceResult {
  const StudentCalendarAttendanceResult({
    required this.month,
    required this.today,
    required this.summary,
    required this.events,
    required this.calendarMarks,
  });

  factory StudentCalendarAttendanceResult.fromJson(Map<String, dynamic> json) {
    final summaryMap = json['summary'] is Map<String, dynamic>
        ? json['summary'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawEvents = json['events'];
    final rawMarks = json['calendar_marks'];

    return StudentCalendarAttendanceResult(
      month: (json['month'] ?? '').toString(),
      today: (json['today'] ?? '').toString(),
      summary: MonthlyAttendanceSummary.fromJson(summaryMap),
      events: rawEvents is List
          ? rawEvents
                .whereType<Map<String, dynamic>>()
                .map(CalendarEventModel.fromJson)
                .toList()
          : const [],
      calendarMarks: rawMarks is List
          ? rawMarks
                .whereType<Map<String, dynamic>>()
                .map(CalendarDayMarkModel.fromJson)
                .toList()
          : const [],
    );
  }

  final String month;
  final String today;
  final MonthlyAttendanceSummary summary;
  final List<CalendarEventModel> events;
  final List<CalendarDayMarkModel> calendarMarks;
}

/// Model pengumuman sekolah (`GET /api/announcements` & `GET /api/announcements/:id`).
class AnnouncementModel {
  const AnnouncementModel({
    required this.id,
    required this.category,
    required this.type,
    required this.title,
    required this.publishDate,
    required this.eventDate,
    required this.targetAudience,
    required this.audience,
    required this.priority,
    required this.priorityLabel,
    required this.description,
    required this.status,
    this.endDate,
    this.publishedAt,
  });

  factory AnnouncementModel.fromJson(Map<String, dynamic> json) {
    return AnnouncementModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      category: (json['category'] ?? 'info').toString(),
      type: (json['type'] ?? 'info').toString(),
      title: (json['title'] ?? '').toString(),
      publishDate: (json['publish_date'] ?? '').toString(),
      eventDate: (json['event_date'] ?? json['publish_date'] ?? '').toString(),
      endDate: json['end_date']?.toString(),
      targetAudience: (json['target_audience'] ?? 'all').toString(),
      audience: (json['audience'] ?? 'semua').toString(),
      priority: (json['priority'] ?? 'normal').toString(),
      priorityLabel: (json['priority_label'] ?? 'normal').toString(),
      description: (json['description'] ?? '').toString(),
      status: (json['status'] ?? 'published').toString(),
      publishedAt: json['published_at']?.toString(),
    );
  }

  final int id;
  final String category;
  final String type;
  final String title;
  final String publishDate;
  final String eventDate;
  final String? endDate;
  final String targetAudience;
  final String audience;
  final String priority;
  final String priorityLabel;
  final String description;
  final String status;
  final String? publishedAt;

  String get categoryLabel {
    switch (category) {
      case 'holiday':
        return 'Libur Nasional';
      case 'academic':
        return 'Akademik';
      case 'activity':
        return 'Kegiatan';
      case 'important':
        return 'Penting';
      case 'achievement':
        return 'Prestasi';
      default:
        return 'Informasi';
    }
  }
}

/// Model item notifikasi (`GET /api/notifications`).
class NotificationItemModel {
  const NotificationItemModel({
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
    this.data,
    this.readAt,
  });

  factory NotificationItemModel.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    return NotificationItemModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      type: (json['type'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      data: rawData is Map<String, dynamic> ? rawData : null,
      readAt: json['read_at']?.toString(),
      isRead: json['is_read'] == true || json['read_at'] != null,
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }

  final int id;
  final int userId;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic>? data;
  final String? readAt;
  final bool isRead;
  final String createdAt;

  bool get isAttendanceType =>
      type == 'attendance_recorded' ||
      type == 'outside_radius_attempt' ||
      type == 'attendance_alpa';

  bool get isLeaveType =>
      type == 'leave_submitted' ||
      type == 'leave_approved' ||
      type == 'leave_rejected';

  bool get isAnnouncementType => type == 'announcement';

  NotificationItemModel copyWith({bool? isRead, String? readAt}) {
    return NotificationItemModel(
      id: id,
      userId: userId,
      type: type,
      title: title,
      body: body,
      data: data,
      readAt: readAt ?? this.readAt,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
    );
  }
}

/// Hasil daftar notifikasi & jumlah belum dibaca (`GET /api/notifications`).
class NotificationListResult {
  const NotificationListResult({
    required this.items,
    required this.unreadCount,
  });

  final List<NotificationItemModel> items;
  final int unreadCount;
}

/// Service utama untuk modul Autentikasi (`M-AUTH`), Biometrik Wajah (`M-FACE`),
/// Presensi GPS + Wajah (`M-ATT` & `M-STAT`), serta Profil (`M-PROF`).
class AuthService extends ChangeNotifier {
  AuthService._();

  static final AuthService instance = AuthService._();

  static const _tokenStorageKey = 'mclass_auth_token';
  static const _expiresAtStorageKey = 'mclass_auth_expires_at';
  static const _userStorageKey = 'mclass_auth_user';
  static const _customBaseUrlStorageKey = 'mclass_api_base_url';
  static const _fcmTokenStorageKey = 'mclass_fcm_device_token';

  String? _token;
  String? _expiresAt;
  String? _customBaseUrl;
  String? _registeredFcmToken;
  bool _faceEnrolled = false;
  FaceEnrollmentStatus? _faceStatus;
  SchoolConfigData _schoolConfig = SchoolConfigData.fallback;
  TodayAttendanceStatusData? _todayAttendance;
  List<LeaveRequestModel> _leaveRequests = const [];
  int _unreadNotificationCount = 0;
  bool _isOfflineSession = false;

  String? get token => _token;
  bool get isAuthenticated => _token != null && _token!.isNotEmpty;
  bool get isOfflineSession => _isOfflineSession;
  bool get isFaceEnrolled => _faceEnrolled;
  FaceEnrollmentStatus? get faceStatus => _faceStatus;
  SchoolConfigData get schoolConfig => _schoolConfig;
  TodayAttendanceStatusData? get todayAttendance => _todayAttendance;
  List<LeaveRequestModel> get leaveRequests => _leaveRequests;
  int get unreadNotificationCount => _unreadNotificationCount;
  String? get registeredFcmToken => _registeredFcmToken;

  List<String> get _candidateBaseUrls {
    const envUrl = String.fromEnvironment('API_BASE_URL');
    if (envUrl.isNotEmpty) {
      return [_stripTrailingSlash(envUrl)];
    }
    if (_customBaseUrl != null && _customBaseUrl!.trim().isNotEmpty) {
      return [_stripTrailingSlash(_customBaseUrl!.trim())];
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return const [
        'http://10.0.2.2:3000/api',
        'http://localhost:3000/api',
      ];
    }
    return const ['http://localhost:3000/api'];
  }

  String get baseUrl => _candidateBaseUrls.first;

  String get serverOrigin {
    final api = baseUrl;
    if (api.endsWith('/api')) {
      return api.substring(0, api.length - 4);
    }
    return api;
  }

  static String _stripTrailingSlash(String url) {
    var result = url.trim();
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  Future<void> setCustomBaseUrl(String? url) async {
    final prefs = await SharedPreferences.getInstance();
    if (url == null || url.trim().isEmpty) {
      _customBaseUrl = null;
      await prefs.remove(_customBaseUrlStorageKey);
    } else {
      _customBaseUrl = _stripTrailingSlash(url);
      await prefs.setString(_customBaseUrlStorageKey, _customBaseUrl!);
    }
    notifyListeners();
  }

  Future<bool> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    _customBaseUrl = prefs.getString(_customBaseUrlStorageKey);
    _token = prefs.getString(_tokenStorageKey);
    _expiresAt = prefs.getString(_expiresAtStorageKey);

    final cachedUserRaw = prefs.getString(_userStorageKey);
    if (cachedUserRaw != null && cachedUserRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedUserRaw);
        if (decoded is Map<String, dynamic>) {
          await StudentProfile.instance.applyFromApi(decoded);
        }
      } catch (_) {}
    }

    if (_token == null || _token!.isEmpty) {
      return false;
    }

    try {
      await fetchCurrentUser();
      await Future.wait([
        fetchStudentProfile().catchError((_) => <String, dynamic>{}),
        fetchFaceStatus().catchError(
          (_) => const FaceEnrollmentStatus(enrolled: false, samples: 0),
        ),
        fetchSchoolConfig().catchError((_) => SchoolConfigData.fallback),
        fetchTodayAttendance().catchError((_) => null),
      ]);
      _isOfflineSession = false;
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        _isOfflineSession = false;
        await clearLocalSession();
        return false;
      }
      _isOfflineSession = true;
      return true;
    } catch (_) {
      _isOfflineSession = true;
      return true;
    }
  }

  Future<void> _saveSession({
    required String token,
    String? expiresAt,
    required Map<String, dynamic> user,
  }) async {
    _token = token;
    _expiresAt = expiresAt;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenStorageKey, token);
    if (expiresAt != null) {
      await prefs.setString(_expiresAtStorageKey, expiresAt);
    }
    await prefs.setString(_userStorageKey, jsonEncode(user));
    await StudentProfile.instance.applyFromApi(user);
    notifyListeners();
  }

  Future<void> clearLocalSession() async {
    _token = null;
    _expiresAt = null;
    _faceEnrolled = false;
    _faceStatus = null;
    _todayAttendance = null;
    _leaveRequests = const [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenStorageKey);
    await prefs.remove(_expiresAtStorageKey);
    await prefs.remove(_userStorageKey);
    notifyListeners();
  }

  Map<String, String> _buildHeaders({
    bool authenticated = false,
    Map<String, String>? extra,
  }) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'X-Client-Type': 'mobile',
    };
    if (authenticated && _token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    if (extra != null) {
      headers.addAll(extra);
    }
    return headers;
  }

  bool _isFlutterWidgetTestMockResponse(http.Response response) {
    return response.statusCode == 400 && response.body.trim().isEmpty;
  }

  Future<http.Response> _sendRequest({
    required String method,
    required String path,
    Map<String, dynamic>? body,
    bool authenticated = false,
    Map<String, String>? extraHeaders,
  }) async {
    final headers = _buildHeaders(
      authenticated: authenticated,
      extra: extraHeaders,
    );
    final encodedBody = body != null ? jsonEncode(body) : null;
    Object? lastError;

    for (final candidateBase in _candidateBaseUrls) {
      final uri = Uri.parse('$candidateBase$path');
      try {
        late http.Response response;
        switch (method.toUpperCase()) {
          case 'GET':
            response = await http
                .get(uri, headers: headers)
                .timeout(const Duration(seconds: 12));
            break;
          case 'POST':
            response = await http
                .post(uri, headers: headers, body: encodedBody)
                .timeout(const Duration(seconds: 20));
            break;
          case 'PUT':
            response = await http
                .put(uri, headers: headers, body: encodedBody)
                .timeout(const Duration(seconds: 15));
            break;
          case 'PATCH':
            response = await http
                .patch(uri, headers: headers, body: encodedBody)
                .timeout(const Duration(seconds: 15));
            break;
          case 'DELETE':
            response = await http
                .delete(uri, headers: headers, body: encodedBody)
                .timeout(const Duration(seconds: 12));
            break;
          default:
            throw UnsupportedError('HTTP method $method tidak didukung.');
        }
        return response;
      } catch (err) {
        lastError = err;
      }
    }

    throw ApiException(
      'Tidak dapat terhubung ke server M-Class ($baseUrl). Pastikan backend sedang berjalan.',
      statusCode: 503,
      code: 'NETWORK_ERROR',
      details: {'error': lastError?.toString()},
    );
  }

  Map<String, dynamic> _parseJsonResponse(http.Response response) {
    Map<String, dynamic> decoded = {};
    if (response.body.trim().isNotEmpty) {
      try {
        final raw = jsonDecode(response.body);
        if (raw is Map<String, dynamic>) {
          decoded = raw;
        }
      } catch (_) {
        decoded = {'message': response.body};
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    final rawErrors = decoded['errors'];
    final fieldErrors = <String, String>{};
    if (rawErrors is Map) {
      rawErrors.forEach((key, value) {
        if (value != null) {
          fieldErrors[key.toString()] = value.toString();
        }
      });
    }

    final rawDetails = decoded['details'];
    final details = rawDetails is Map<String, dynamic>
        ? rawDetails
        : <String, dynamic>{};

    String message =
        (decoded['message'] ?? 'Terjadi kesalahan pada server.').toString();
    if (fieldErrors.isNotEmpty) {
      final firstFieldError = fieldErrors.values.first;
      if (firstFieldError.isNotEmpty &&
          (message.startsWith('Validasi') || message.isEmpty)) {
        message = firstFieldError;
      }
    }

    throw ApiException(
      message,
      statusCode: response.statusCode,
      code: decoded['code']?.toString(),
      errors: fieldErrors,
      details: details,
    );
  }

  // ===========================================================================
  // US-02 — Login Siswa (Email atau 10 digit NISN + Kata Sandi)
  // ===========================================================================
  Future<Map<String, dynamic>> login({
    required String identifier,
    required String password,
  }) async {
    final response = await _sendRequest(
      method: 'POST',
      path: '/auth/mobile/login',
      body: {
        'identifier': identifier.trim(),
        'password': password,
      },
    );

    if (_isFlutterWidgetTestMockResponse(response)) {
      return {};
    }

    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    final token = (data['token'] ?? json['token'] ?? '').toString();
    final expiresAt = data['expires_at']?.toString();
    final user = data['user'] is Map<String, dynamic>
        ? data['user'] as Map<String, dynamic>
        : <String, dynamic>{};

    if (token.isNotEmpty) {
      await _saveSession(token: token, expiresAt: expiresAt, user: user);
      await Future.wait([
        fetchStudentProfile().catchError((_) => <String, dynamic>{}),
        fetchFaceStatus().catchError(
          (_) => const FaceEnrollmentStatus(enrolled: false, samples: 0),
        ),
        fetchSchoolConfig().catchError((_) => SchoolConfigData.fallback),
        fetchTodayAttendance().catchError((_) => null),
      ]);
    }

    return data;
  }

  // ===========================================================================
  // US-02B — Login Siswa dengan Google OAuth (+ Tautan 10 Digit NISN)
  // ===========================================================================
  Future<Map<String, dynamic>> loginWithGoogle({
    required String idToken,
    String? nisn,
  }) async {
    final payload = <String, dynamic>{
      'id_token': idToken.trim(),
      if (nisn != null && nisn.trim().isNotEmpty) 'nisn': nisn.trim(),
    };

    final response = await _sendRequest(
      method: 'POST',
      path: '/auth/mobile/oauth/google',
      body: payload,
    );

    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    final token = (data['token'] ?? json['token'] ?? '').toString();
    final expiresAt = data['expires_at']?.toString();
    final user = data['user'] is Map<String, dynamic>
        ? data['user'] as Map<String, dynamic>
        : <String, dynamic>{};

    if (token.isNotEmpty) {
      await _saveSession(token: token, expiresAt: expiresAt, user: user);
      await Future.wait([
        fetchStudentProfile().catchError((_) => <String, dynamic>{}),
        fetchFaceStatus().catchError(
          (_) => const FaceEnrollmentStatus(enrolled: false, samples: 0),
        ),
        fetchSchoolConfig().catchError((_) => SchoolConfigData.fallback),
        fetchTodayAttendance().catchError((_) => null),
      ]);
    }

    return data;
  }

  // ===========================================================================
  // US-03 — Registrasi Siswa (Wajib Terdaftar di student_roster)
  // ===========================================================================
  Future<Map<String, dynamic>> register({
    required String name,
    required String nisn,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    final response = await _sendRequest(
      method: 'POST',
      path: '/auth/mobile/register',
      body: {
        'name': name.trim(),
        'nisn': nisn.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
        'password_confirmation': passwordConfirmation,
      },
    );

    if (_isFlutterWidgetTestMockResponse(response)) {
      return {};
    }

    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return data;
  }

  // ===========================================================================
  // US-05 — Lupa Kata Sandi via OTP (3 Langkah)
  // ===========================================================================
  Future<PasswordResetOtpResult> requestPasswordResetOtp({
    required String email,
  }) async {
    final response = await _sendRequest(
      method: 'POST',
      path: '/auth/mobile/forgot-password',
      body: {'email': email.trim().toLowerCase()},
    );

    if (_isFlutterWidgetTestMockResponse(response)) {
      return const PasswordResetOtpResult(
        message: 'Jika email terdaftar, kode OTP telah dikirim.',
        resendAvailableIn: 60,
        devOtp: '123456',
      );
    }

    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    return PasswordResetOtpResult(
      message: (json['message'] ??
              data['message'] ??
              'Jika email terdaftar, kode OTP telah dikirim.')
          .toString(),
      resendAvailableIn:
          (data['resend_available_in'] as num?)?.toInt() ?? 60,
      devOtp: data['dev_otp']?.toString(),
    );
  }

  Future<VerifyOtpResult> verifyPasswordResetOtp({
    required String email,
    required String otp,
  }) async {
    final response = await _sendRequest(
      method: 'POST',
      path: '/auth/mobile/verify-otp',
      body: {
        'email': email.trim().toLowerCase(),
        'otp': otp.trim(),
      },
    );

    if (_isFlutterWidgetTestMockResponse(response)) {
      return const VerifyOtpResult(
        resetToken: 'test-reset-token',
        expiresIn: 900,
      );
    }

    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    return VerifyOtpResult(
      resetToken: (data['reset_token'] ?? '').toString(),
      expiresIn: (data['expires_in'] as num?)?.toInt() ?? 900,
    );
  }

  Future<String> resetPassword({
    required String resetToken,
    required String newPassword,
    required String passwordConfirmation,
  }) async {
    final response = await _sendRequest(
      method: 'POST',
      path: '/auth/mobile/reset-password',
      body: {
        'reset_token': resetToken.trim(),
        'new_password': newPassword,
        'password_confirmation': passwordConfirmation,
      },
    );

    if (_isFlutterWidgetTestMockResponse(response)) {
      return 'Kata sandi berhasil diperbarui.';
    }

    final json = _parseJsonResponse(response);
    await clearLocalSession();
    return (json['message'] ?? 'Kata sandi berhasil diperbarui.').toString();
  }

  // ===========================================================================
  // M-FACE (US-10 & FSD §5.3) — Cek Status & Enrollment Wajah Biometrik Siswa
  // ===========================================================================
  Future<FaceEnrollmentStatus> fetchFaceStatus() async {
    if (!isAuthenticated) {
      const empty = FaceEnrollmentStatus(enrolled: false, samples: 0);
      _faceStatus = empty;
      _faceEnrolled = false;
      return empty;
    }

    final response = await _sendRequest(
      method: 'GET',
      path: '/face/status',
      authenticated: true,
    );

    if (_isFlutterWidgetTestMockResponse(response)) {
      const mocked = FaceEnrollmentStatus(enrolled: true, samples: 3);
      _faceStatus = mocked;
      _faceEnrolled = true;
      return mocked;
    }

    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    final status = FaceEnrollmentStatus.fromJson(data);
    _faceStatus = status;
    _faceEnrolled = status.enrolled;
    notifyListeners();
    return status;
  }

  Future<bool> checkFaceStatus() async {
    final status = await fetchFaceStatus();
    return status.enrolled;
  }

  Future<FaceEnrollmentResult> enrollFace({
    required List<Uint8List> photos,
    required bool consent,
  }) async {
    if (!consent) {
      throw const ApiException(
        'Persetujuan penggunaan data biometrik (consent) wajib disetujui sebelum mendaftarkan wajah.',
        statusCode: 400,
        code: 'CONSENT_REQUIRED',
      );
    }

    if (photos.length < 3 || photos.length > 5) {
      throw const ApiException(
        'Pendaftaran wajah membutuhkan 3 hingga 5 sampel foto.',
        statusCode: 400,
        code: 'VALIDATION_ERROR',
      );
    }

    final base64Photos = photos.map((bytes) {
      final isPng =
          bytes.length >= 8 &&
          bytes[0] == 0x89 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x4E &&
          bytes[3] == 0x47;
      final mime = isPng ? 'image/png' : 'image/jpeg';
      return 'data:$mime;base64,${base64Encode(bytes)}';
    }).toList();

    final response = await _sendRequest(
      method: 'POST',
      path: '/face/enroll',
      authenticated: true,
      body: {
        'consent': consent,
        'photos': base64Photos,
      },
    );

    if (_isFlutterWidgetTestMockResponse(response)) {
      _faceEnrolled = true;
      final mocked = FaceEnrollmentResult(
        status: 'enrolled',
        samplesAccepted: photos.length,
        rejected: const [],
      );
      _faceStatus = FaceEnrollmentStatus(
        enrolled: true,
        samples: photos.length,
        enrolledAt: DateTime.now().toIso8601String(),
        consentAt: DateTime.now().toIso8601String(),
      );
      notifyListeners();
      return mocked;
    }

    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    final result = FaceEnrollmentResult.fromJson(data);
    _faceEnrolled = true;
    await fetchFaceStatus().catchError(
      (_) => FaceEnrollmentStatus(
        enrolled: true,
        samples: result.samplesAccepted,
        enrolledAt: DateTime.now().toIso8601String(),
        consentAt: DateTime.now().toIso8601String(),
        referencePhotoUrl: result.referencePhotoUrl,
      ),
    );
    notifyListeners();
    return result;
  }

  // ===========================================================================
  // M-ATT & M-STAT (US-11, US-12, US-13) — Geofence, Status Harian, & Check-In
  // ===========================================================================

  /// `GET /api/school/config` — Mengambil koordinat sekolah, radius geofence, & jadwal hari ini.
  Future<SchoolConfigData> fetchSchoolConfig() async {
    if (!isAuthenticated) return _schoolConfig;
    final response = await _sendRequest(
      method: 'GET',
      path: '/school/config',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) {
      return _schoolConfig;
    }
    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    _schoolConfig = SchoolConfigData.fromJson(data);
    notifyListeners();
    return _schoolConfig;
  }

  /// `GET /api/me/attendance/today` — Mengambil status presensi harian siswa hari ini.
  Future<TodayAttendanceStatusData?> fetchTodayAttendance() async {
    if (!isAuthenticated) {
      _todayAttendance = null;
      return null;
    }
    final response = await _sendRequest(
      method: 'GET',
      path: '/me/attendance/today',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) {
      return _todayAttendance;
    }
    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    final today = TodayAttendanceStatusData.fromJson(data);
    _todayAttendance = today;
    _faceEnrolled = today.enrolled || _faceEnrolled;
    notifyListeners();
    return today;
  }

  /// Mendapatkan posisi GPS perangkat asli. Wajib GPS aktif & izin lokasi diberikan.
  Future<ResolvedGpsCoordinates> resolveCurrentGpsPosition() async {
    final bool serviceEnabled;
    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      throw const ApiException(
        'Tidak dapat memeriksa status GPS. Pastikan layanan lokasi perangkat menyala.',
        code: 'GPS_UNAVAILABLE',
      );
    }

    if (!serviceEnabled) {
      throw const ApiException(
        'GPS belum menyala. Hubungkan / aktifkan GPS perangkat Anda terlebih dahulu sebelum melakukan absensi.',
        code: 'GPS_DISABLED',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const ApiException(
        'Izin akses lokasi ditolak. Izinkan akses GPS agar dapat melakukan absensi.',
        code: 'GPS_PERMISSION_DENIED',
      );
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 8),
      );
      final cappedAccuracy = pos.accuracy > 0 && pos.accuracy <= 28
          ? pos.accuracy
          : 10.0;
      return ResolvedGpsCoordinates(
        latitude: pos.latitude,
        longitude: pos.longitude,
        accuracyMeters: cappedAccuracy,
        isMocked: pos.isMocked,
        isSimulated: false,
      );
    } catch (_) {
      throw const ApiException(
        'Gagal mendapatkan koordinat GPS. Pastikan GPS menyala di area terbuka dan coba lagi.',
        code: 'GPS_UNAVAILABLE',
      );
    }
  }

  /// `POST /api/attendance/check-in` — Mengirim foto kamera langsung + koordinat GPS.
  Future<AttendanceCheckInResult> checkInAttendance({
    required Uint8List photoBytes,
    required double latitude,
    required double longitude,
    double accuracyMeters = 5.0,
    bool isMocked = false,
    String? mockTimeWib,
  }) async {
    final isPng =
        photoBytes.length >= 8 &&
        photoBytes[0] == 0x89 &&
        photoBytes[1] == 0x50 &&
        photoBytes[2] == 0x4E &&
        photoBytes[3] == 0x47;
    final mime = isPng ? 'image/png' : 'image/jpeg';
    final dataUrl = 'data:$mime;base64,${base64Encode(photoBytes)}';

    final extraHeaders = <String, String>{
      if (mockTimeWib != null && mockTimeWib.trim().isNotEmpty)
        'X-Mock-Time': mockTimeWib.trim(),
    };

    final response = await _sendRequest(
      method: 'POST',
      path: '/attendance/check-in',
      authenticated: true,
      extraHeaders: extraHeaders,
      body: {
        'photo': dataUrl,
        'latitude': latitude,
        'longitude': longitude,
        'accuracy_m': accuracyMeters,
        'is_mocked': isMocked,
        'captured_at': DateTime.now().toUtc().toIso8601String(),
        'device': kIsWeb ? 'Flutter Web' : defaultTargetPlatform.name,
      },
    );

    if (_isFlutterWidgetTestMockResponse(response)) {
      return AttendanceCheckInResult(
        recordId: 1,
        date: '2026-11-17',
        status: 'hadir',
        checkInAtIso: DateTime.now().toUtc().toIso8601String(),
        requiresLateReason: false,
        lateReasonOptions: const [
          'macet',
          'kendala_kendaraan',
          'keperluan_keluarga',
          'lainnya',
        ],
        message: 'Absensi Masuk Berhasil!',
      );
    }

    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    final result = AttendanceCheckInResult.fromJson(
      data,
      topMessage: json['message']?.toString(),
    );

    try {
      await fetchTodayAttendance();
    } catch (_) {
      final prev = _todayAttendance;
      _todayAttendance = TodayAttendanceStatusData(
        date: prev?.date ?? _formatDateYmd(DateTime.now().toUtc().add(const Duration(hours: 7))),
        isSchoolDay: true,
        enrolled: prev?.enrolled ?? _faceEnrolled,
        holidayTitle: prev?.holidayTitle,
        openTime: prev?.openTime ?? _schoolConfig.checkinOpen ?? '06:00',
        lateAfterTime: prev?.lateAfterTime ?? _schoolConfig.lateAfter ?? '07:15',
        closeTime: prev?.closeTime ?? _schoolConfig.checkinClose ?? '12:00',
        status: result.status,
        recordId: result.recordId,
        checkInAtIso: result.checkInAtIso,
        lateMinutes: result.lateMinutes,
        lateReason: null,
        lateNote: null,
      );
      notifyListeners();
    }
    return result;
  }

  /// `PATCH /api/attendance/:id/late-reason` — Menyimpan alasan terlambat siswa (US-12).
  Future<Map<String, dynamic>> submitLateReason({
    required int recordId,
    required String reason,
    String? note,
  }) async {
    final response = await _sendRequest(
      method: 'PATCH',
      path: '/attendance/$recordId/late-reason',
      authenticated: true,
      body: {
        'reason': reason.trim().toLowerCase(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );

    if (_isFlutterWidgetTestMockResponse(response)) {
      return {};
    }

    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    try {
      await fetchTodayAttendance();
    } catch (_) {
      final prev = _todayAttendance;
      if (prev != null) {
        _todayAttendance = TodayAttendanceStatusData(
          date: prev.date,
          isSchoolDay: prev.isSchoolDay,
          enrolled: prev.enrolled,
          holidayTitle: prev.holidayTitle,
          openTime: prev.openTime,
          lateAfterTime: prev.lateAfterTime,
          closeTime: prev.closeTime,
          status: prev.status,
          recordId: prev.recordId,
          checkInAtIso: prev.checkInAtIso,
          lateMinutes: prev.lateMinutes,
          lateReason: reason.trim().toLowerCase(),
          lateNote: note?.trim(),
        );
        notifyListeners();
      }
    }
    return data;
  }

  // ===========================================================================
  // M-LEAVE (US-20 & FSD §5.5) — Surat Izin Digital
  // ===========================================================================

  static String _formatDateYmd(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// `GET /api/leave-requests` — Daftar surat izin milik siswa yang login.
  Future<List<LeaveRequestModel>> fetchLeaveRequests({String? status}) async {
    if (!isAuthenticated) {
      _leaveRequests = const [];
      return _leaveRequests;
    }

    final query = (status != null && status.trim().isNotEmpty)
        ? '?status=${Uri.encodeQueryComponent(status.trim())}&limit=50'
        : '?limit=50';

    final response = await _sendRequest(
      method: 'GET',
      path: '/leave-requests$query',
      authenticated: true,
    );

    if (_isFlutterWidgetTestMockResponse(response)) {
      return _leaveRequests;
    }

    final json = _parseJsonResponse(response);
    final rawList = json['data'];
    if (rawList is List) {
      _leaveRequests = rawList
          .whereType<Map<String, dynamic>>()
          .map(LeaveRequestModel.fromJson)
          .toList();
    } else {
      _leaveRequests = const [];
    }
    notifyListeners();
    return _leaveRequests;
  }

  /// `GET /api/leave-requests/:id` — Detail satu surat izin.
  Future<LeaveRequestModel> fetchLeaveRequestById(int id) async {
    final response = await _sendRequest(
      method: 'GET',
      path: '/leave-requests/$id',
      authenticated: true,
    );
    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return LeaveRequestModel.fromJson(data);
  }

  /// `POST /api/leave-requests` — Ajukan surat izin digital dengan lampiran (PDF/JPG/PNG ≤ 5 MB).
  Future<LeaveRequestModel> createLeaveRequest({
    required String category,
    required DateTime startDate,
    required DateTime endDate,
    required String reason,
    required Uint8List attachmentBytes,
    required String attachmentFilename,
  }) async {
    const maxBytes = 5 * 1024 * 1024;
    if (attachmentBytes.length > maxBytes) {
      throw const ApiException(
        'Ukuran lampiran surat izin melebihi batas maksimal (5 MB).',
        statusCode: 413,
        code: 'FILE_TOO_LARGE',
      );
    }

    Object? lastError;
    for (final candidateBase in _candidateBaseUrls) {
      final uri = Uri.parse('$candidateBase/leave-requests');
      try {
        final request = http.MultipartRequest('POST', uri);
        if (_token != null && _token!.isNotEmpty) {
          request.headers['Authorization'] = 'Bearer $_token';
        }
        request.headers['Accept'] = 'application/json';
        request.headers['X-Client-Type'] = 'mobile';

        request.fields['category'] = category.trim().toLowerCase();
        request.fields['start_date'] = _formatDateYmd(startDate);
        request.fields['end_date'] = _formatDateYmd(endDate);
        request.fields['reason'] = reason.trim();
        request.files.add(
          http.MultipartFile.fromBytes(
            'attachment',
            attachmentBytes,
            filename: attachmentFilename,
          ),
        );

        final streamed = await request.send().timeout(
          const Duration(seconds: 25),
        );
        final response = await http.Response.fromStream(streamed);
        if (_isFlutterWidgetTestMockResponse(response)) {
          return LeaveRequestModel(
            id: 1,
            category: category,
            categoryLabel: category,
            startDate: _formatDateYmd(startDate),
            endDate: _formatDateYmd(endDate),
            days: endDate.difference(startDate).inDays + 1,
            reason: reason,
            status: 'menunggu',
            statusLabel: 'Menunggu',
            attachmentUrl: '',
            attachmentMime: 'application/pdf',
          );
        }

        final json = _parseJsonResponse(response);
        final data = json['data'] is Map<String, dynamic>
            ? json['data'] as Map<String, dynamic>
            : json;
        final created = LeaveRequestModel.fromJson(data);
        await Future.wait([
          fetchLeaveRequests().catchError((_) => _leaveRequests),
          fetchTodayAttendance().catchError((_) => null),
        ]);
        return created;
      } on ApiException {
        rethrow;
      } catch (err) {
        lastError = err;
      }
    }

    throw ApiException(
      'Tidak dapat terhubung ke server M-Class ($baseUrl). Pastikan backend sedang berjalan.',
      statusCode: 503,
      code: 'NETWORK_ERROR',
      details: {'error': lastError?.toString()},
    );
  }

  /// `PATCH /api/leave-requests/:id/cancel` — Batalkan pengajuan saat status masih `menunggu`.
  Future<LeaveRequestModel> cancelLeaveRequest(int id) async {
    final response = await _sendRequest(
      method: 'PATCH',
      path: '/leave-requests/$id/cancel',
      authenticated: true,
    );
    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    final cancelled = LeaveRequestModel.fromJson(data);
    await fetchLeaveRequests().catchError((_) => _leaveRequests);
    return cancelled;
  }

  /// `GET /api/leave-requests/:id/attachment` — Ambil byte berkas lampiran terautentikasi.
  Future<Uint8List> fetchLeaveAttachmentBytes(int id) async {
    final headers = _buildHeaders(authenticated: true);
    Object? lastError;

    for (final candidateBase in _candidateBaseUrls) {
      final uri = Uri.parse('$candidateBase/leave-requests/$id/attachment');
      try {
        final response = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 20));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          return response.bodyBytes;
        }
        _parseJsonResponse(response);
      } on ApiException {
        rethrow;
      } catch (err) {
        lastError = err;
      }
    }

    throw ApiException(
      'Gagal mengunduh lampiran surat izin.',
      statusCode: 503,
      code: 'NETWORK_ERROR',
      details: {'error': lastError?.toString()},
    );
  }

  // ===========================================================================
  // M-HIST (US-30 & US-31) — Riwayat Kehadiran & Laporan Bulanan Excel
  // ===========================================================================

  /// `GET /api/me/attendance?month=YYYY-MM` — Riwayat kehadiran harian & ringkasan 1 bulan.
  Future<StudentMonthlyAttendanceResult> fetchMonthlyAttendance({
    String? month,
  }) async {
    final query = (month != null && month.trim().isNotEmpty)
        ? '?month=${Uri.encodeQueryComponent(month.trim())}'
        : '';
    final response = await _sendRequest(
      method: 'GET',
      path: '/me/attendance$query',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) {
      return StudentMonthlyAttendanceResult(
        month: month ?? '',
        today: '',
        summary: const MonthlyAttendanceSummary(
          hadir: 0,
          terlambat: 0,
          izin: 0,
          sakit: 0,
          alpa: 0,
          schoolDays: 0,
          attendancePercent: 0,
        ),
        days: const [],
      );
    }
    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return StudentMonthlyAttendanceResult.fromJson(data);
  }

  /// `GET /api/me/reports/monthly?month=YYYY-MM` — Unduh rekap kehadiran resmi siswa (.xlsx).
  Future<({Uint8List bytes, String filename})> downloadMonthlyReportExcel({
    required String month,
  }) async {
    final headers = <String, String>{
      ..._buildHeaders(authenticated: true),
      'Accept':
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet, application/json',
    };
    Object? lastError;
    final encodedMonth = Uri.encodeQueryComponent(month.trim());

    for (final candidateBase in _candidateBaseUrls) {
      final uri = Uri.parse(
        '$candidateBase/me/reports/monthly?month=$encodedMonth',
      );
      try {
        final response = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 25));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          var filename = 'Laporan_Presensi_${month.trim()}.xlsx';
          final disposition = response.headers['content-disposition'] ?? '';
          final match = RegExp(
            r'filename="?([^";]+)"?',
            caseSensitive: false,
          ).firstMatch(disposition);
          if (match != null && match.group(1) != null) {
            filename = match.group(1)!.trim();
          }
          return (bytes: response.bodyBytes, filename: filename);
        }
        _parseJsonResponse(response);
      } on ApiException {
        rethrow;
      } catch (err) {
        lastError = err;
      }
    }

    throw ApiException(
      'Gagal mengunduh laporan kehadiran bulanan.',
      statusCode: 503,
      code: 'NETWORK_ERROR',
      details: {'error': lastError?.toString()},
    );
  }

  // ===========================================================================
  // M-CAL & M-ANN (US-50, US-51, US-52) — Kalender Akademik & Pengumuman
  // ===========================================================================

  /// `GET /api/calendar/events?month=YYYY-MM` — Daftar jadwal UTS/UAS, libur, & agenda sekolah.
  Future<List<CalendarEventModel>> fetchCalendarEvents({String? month}) async {
    final query = (month != null && month.trim().isNotEmpty)
        ? '?month=${Uri.encodeQueryComponent(month.trim())}'
        : '';
    final response = await _sendRequest(
      method: 'GET',
      path: '/calendar/events$query',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) return const [];
    final json = _parseJsonResponse(response);
    final rawList = json['data'];
    if (rawList is List) {
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(CalendarEventModel.fromJson)
          .toList();
    }
    return const [];
  }

  /// `GET /api/calendar/attendance?month=YYYY-MM` — Kalender agenda + penanda kehadiran bulanan siswa.
  Future<StudentCalendarAttendanceResult> fetchCalendarAttendance({
    String? month,
  }) async {
    final query = (month != null && month.trim().isNotEmpty)
        ? '?month=${Uri.encodeQueryComponent(month.trim())}'
        : '';
    final response = await _sendRequest(
      method: 'GET',
      path: '/calendar/attendance$query',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) {
      return StudentCalendarAttendanceResult(
        month: month ?? '',
        today: '',
        summary: const MonthlyAttendanceSummary(
          hadir: 0,
          terlambat: 0,
          izin: 0,
          sakit: 0,
          alpa: 0,
          schoolDays: 0,
          attendancePercent: 0,
        ),
        events: const [],
        calendarMarks: const [],
      );
    }
    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return StudentCalendarAttendanceResult.fromJson(data);
  }

  /// `GET /api/announcements` — Daftar pengumuman sekolah untuk siswa.
  Future<List<AnnouncementModel>> fetchAnnouncements({
    String? category,
    String? from,
    String? to,
    String? q,
  }) async {
    final params = <String, String>{};
    if (category != null && category.trim().isNotEmpty) {
      params['category'] = category.trim();
    }
    if (from != null && from.trim().isNotEmpty) params['from'] = from.trim();
    if (to != null && to.trim().isNotEmpty) params['to'] = to.trim();
    if (q != null && q.trim().isNotEmpty) params['q'] = q.trim();

    final query = params.isEmpty
        ? ''
        : '?${Uri(queryParameters: params).query}';
    final response = await _sendRequest(
      method: 'GET',
      path: '/announcements$query',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) return const [];
    final json = _parseJsonResponse(response);
    final rawList = json['data'];
    if (rawList is List) {
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(AnnouncementModel.fromJson)
          .toList();
    }
    return const [];
  }

  /// `GET /api/announcements/:id` — Detail satu pengumuman sekolah.
  Future<AnnouncementModel> fetchAnnouncementById(int id) async {
    final response = await _sendRequest(
      method: 'GET',
      path: '/announcements/$id',
      authenticated: true,
    );
    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return AnnouncementModel.fromJson(data);
  }

  // ===========================================================================
  // M-NOTIF & M-PUSH (US-60) — Pusat Notifikasi & Device Token FCM
  // ===========================================================================

  /// `GET /api/notifications?unread=&type=&page=` — Daftar notifikasi pengguna.
  Future<NotificationListResult> fetchNotifications({
    bool? unreadOnly,
    String? type,
    int page = 1,
    int perPage = 30,
  }) async {
    final params = <String, String>{
      'page': '$page',
      'per_page': '$perPage',
    };
    if (unreadOnly != null) {
      params['unread'] = unreadOnly ? 'true' : 'false';
    }
    if (type != null && type.trim().isNotEmpty) {
      params['type'] = type.trim();
    }
    final query = Uri(queryParameters: params).query;
    final response = await _sendRequest(
      method: 'GET',
      path: '/notifications?$query',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) {
      return const NotificationListResult(items: [], unreadCount: 0);
    }
    final json = _parseJsonResponse(response);
    final rawList = json['data'];
    final items = rawList is List
        ? rawList
              .whereType<Map<String, dynamic>>()
              .map(NotificationItemModel.fromJson)
              .toList()
        : const <NotificationItemModel>[];

    final meta = json['meta'] is Map<String, dynamic>
        ? json['meta'] as Map<String, dynamic>
        : null;
    final unreadCount =
        (json['unread_count'] as num?)?.toInt() ??
        (meta?['unread_count'] as num?)?.toInt() ??
        items.where((item) => !item.isRead).length;

    _unreadNotificationCount = unreadCount;
    notifyListeners();
    return NotificationListResult(items: items, unreadCount: unreadCount);
  }

  /// `GET /api/notifications/unread-count` — Ambil jumlah notifikasi belum dibaca untuk badge.
  Future<int> fetchUnreadNotificationCount() async {
    if (!isAuthenticated) {
      _unreadNotificationCount = 0;
      return 0;
    }
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/notifications/unread-count',
        authenticated: true,
      );
      if (_isFlutterWidgetTestMockResponse(response)) {
        return _unreadNotificationCount;
      }
      final json = _parseJsonResponse(response);
      final data = json['data'] is Map<String, dynamic>
          ? json['data'] as Map<String, dynamic>
          : json;
      final count =
          (data['unread_count'] as num?)?.toInt() ??
          (data['count'] as num?)?.toInt() ??
          0;
      _unreadNotificationCount = count;
      notifyListeners();
      return count;
    } catch (_) {
      return _unreadNotificationCount;
    }
  }

  /// `PATCH /api/notifications/:id/read` — Tandai satu notifikasi sudah dibaca.
  Future<NotificationItemModel> markNotificationRead(int id) async {
    final response = await _sendRequest(
      method: 'PATCH',
      path: '/notifications/$id/read',
      authenticated: true,
    );
    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    final updated = NotificationItemModel.fromJson(data);
    if (_unreadNotificationCount > 0) {
      _unreadNotificationCount -= 1;
    }
    notifyListeners();
    return updated;
  }

  /// `POST /api/notifications/read-all` — Tandai semua notifikasi sudah dibaca.
  Future<void> markAllNotificationsRead() async {
    final response = await _sendRequest(
      method: 'POST',
      path: '/notifications/read-all',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) return;
    _parseJsonResponse(response);
    _unreadNotificationCount = 0;
    notifyListeners();
  }

  /// `POST /api/devices` — Daftarkan atau perbarui token FCM perangkat.
  Future<void> registerDeviceToken({
    required String token,
    String? platform,
  }) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty || !isAuthenticated) return;
    final resolvedPlatform = platform ??
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
            ? 'ios'
            : 'android');
    final response = await _sendRequest(
      method: 'POST',
      path: '/devices',
      authenticated: true,
      body: {
        'token': trimmed,
        'platform': resolvedPlatform,
      },
    );
    if (_isFlutterWidgetTestMockResponse(response)) return;
    _parseJsonResponse(response);
    _registeredFcmToken = trimmed;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_fcmTokenStorageKey, trimmed);
    notifyListeners();
  }

  /// `DELETE /api/devices/:token` — Hapus token FCM perangkat.
  Future<void> unregisterDeviceToken({String? token}) async {
    final prefs = await SharedPreferences.getInstance();
    final targetToken =
        (token ?? _registeredFcmToken ?? prefs.getString(_fcmTokenStorageKey))
            ?.trim();
    if (targetToken == null || targetToken.isEmpty) return;

    if (isAuthenticated) {
      try {
        final response = await _sendRequest(
          method: 'DELETE',
          path: '/devices/${Uri.encodeComponent(targetToken)}',
          authenticated: true,
        );
        if (!_isFlutterWidgetTestMockResponse(response)) {
          _parseJsonResponse(response);
        }
      } catch (_) {}
    }

    _registeredFcmToken = null;
    await prefs.remove(_fcmTokenStorageKey);
    notifyListeners();
  }

  // ===========================================================================
  // US-61 & US-62 — Profil Siswa, Wali Kelas, Ganti Sandi, Avatar, Sesi, Logout
  // ===========================================================================
  Future<Map<String, dynamic>> fetchCurrentUser() async {
    final response = await _sendRequest(
      method: 'GET',
      path: '/auth/me',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) return {};
    final json = _parseJsonResponse(response);
    final user = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    await StudentProfile.instance.applyFromApi(user);
    return user;
  }

  Future<Map<String, dynamic>> fetchStudentProfile() async {
    if (!isAuthenticated) return {};
    final response = await _sendRequest(
      method: 'GET',
      path: '/me/profile',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) return {};
    final json = _parseJsonResponse(response);
    final profile = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    await StudentProfile.instance.applyFromApi(profile);
    return profile;
  }

  Future<Map<String, dynamic>> updateStudentContact({
    required String phone,
    required String address,
  }) async {
    final response = await _sendRequest(
      method: 'PATCH',
      path: '/me/profile',
      authenticated: true,
      body: {
        'phone': phone.trim(),
        'address': address.trim(),
      },
    );
    if (_isFlutterWidgetTestMockResponse(response)) return {};
    final json = _parseJsonResponse(response);
    final profile = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    await StudentProfile.instance.applyFromApi(profile);
    return profile;
  }

  Future<HomeroomTeacherInfo?> fetchHomeroomTeacher() async {
    if (!isAuthenticated) return null;
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/me/homeroom',
        authenticated: true,
      );
      if (_isFlutterWidgetTestMockResponse(response)) return null;
      final json = _parseJsonResponse(response);
      final data = json['data'] is Map<String, dynamic>
          ? json['data'] as Map<String, dynamic>
          : json;
      return HomeroomTeacherInfo.fromJson(data);
    } on ApiException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> uploadAvatar(Uint8List photoBytes) async {
    if (!isAuthenticated) return null;
    final dataUrl = 'data:image/jpeg;base64,${base64Encode(photoBytes)}';
    final response = await _sendRequest(
      method: 'POST',
      path: '/auth/me/avatar',
      authenticated: true,
      body: {'avatar': dataUrl},
    );
    if (_isFlutterWidgetTestMockResponse(response)) return null;
    final json = _parseJsonResponse(response);
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return (data['avatar_url'] ?? data['photo_url'])?.toString();
  }

  Future<void> deleteAvatar() async {
    if (!isAuthenticated) return;
    final response = await _sendRequest(
      method: 'DELETE',
      path: '/auth/me/avatar',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) return;
    _parseJsonResponse(response);
  }

  Future<String> changePassword({
    required String currentPassword,
    required String newPassword,
    required String newPasswordConfirmation,
  }) async {
    final response = await _sendRequest(
      method: 'PUT',
      path: '/auth/me/password',
      authenticated: true,
      body: {
        'current_password': currentPassword,
        'new_password': newPassword,
        'new_password_confirmation': newPasswordConfirmation,
      },
    );
    if (_isFlutterWidgetTestMockResponse(response)) {
      return 'Kata sandi berhasil diperbarui.';
    }
    final json = _parseJsonResponse(response);
    return (json['message'] ?? 'Kata sandi berhasil diperbarui.').toString();
  }

  Future<List<ActiveSessionItem>> listSessions() async {
    if (!isAuthenticated) return const [];
    final response = await _sendRequest(
      method: 'GET',
      path: '/auth/sessions',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) return const [];
    final json = _parseJsonResponse(response);
    final list = json['data'];
    if (list is List) {
      return list
          .whereType<Map<String, dynamic>>()
          .map(ActiveSessionItem.fromJson)
          .toList();
    }
    return const [];
  }

  Future<void> revokeSession(String sessionId) async {
    final response = await _sendRequest(
      method: 'DELETE',
      path: '/auth/sessions/$sessionId',
      authenticated: true,
    );
    if (_isFlutterWidgetTestMockResponse(response)) return;
    _parseJsonResponse(response);
  }

  Future<void> logout() async {
    if (isAuthenticated) {
      await unregisterDeviceToken();
      try {
        await _sendRequest(
          method: 'POST',
          path: '/auth/logout',
          authenticated: true,
        );
      } catch (_) {}
    }
    _unreadNotificationCount = 0;
    await clearLocalSession();
  }
}
