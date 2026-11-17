import 'package:flutter/material.dart';

import '../models/student_profile.dart';
import '../services/auth_service.dart';
import '../utils/colors.dart';
import 'app_snackbar.dart';

/// Menampilkan dialog keterlambatan (`US-12` — `PATCH /api/attendance/:id/late-reason`).
Future<bool> showAttendanceReminderDialog(
  BuildContext context, {
  int? recordId,
  String? checkInTimeWib,
  String? lateAfterTimeWib,
  int? lateMinutes,
  String? guardianName,
}) async {
  final submitted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: AppColors.primary.withValues(alpha: 0.25),
    builder: (context) => _AttendanceReminderDialog(
      recordId: recordId,
      checkInTimeWib: checkInTimeWib ?? '07.28',
      lateAfterTimeWib: lateAfterTimeWib ?? '07.15',
      lateMinutes: lateMinutes ?? 13,
      guardianName: guardianName,
    ),
  );
  return submitted ?? false;
}

class _AttendanceReminderDialog extends StatefulWidget {
  const _AttendanceReminderDialog({
    this.recordId,
    required this.checkInTimeWib,
    required this.lateAfterTimeWib,
    required this.lateMinutes,
    this.guardianName,
  });

  final int? recordId;
  final String checkInTimeWib;
  final String lateAfterTimeWib;
  final int lateMinutes;
  final String? guardianName;

  @override
  State<_AttendanceReminderDialog> createState() =>
      _AttendanceReminderDialogState();
}

class _AttendanceReminderDialogState extends State<_AttendanceReminderDialog> {
  int _selectedReason = 0;
  bool _isSubmitting = false;
  final _noteController = TextEditingController();

  static const _reasonItems = [
    (code: 'macet', label: 'Macet Lalu Lintas'),
    (code: 'kendala_kendaraan', label: 'Kendala Kendaraan'),
    (code: 'keperluan_keluarga', label: 'Keperluan Keluarga'),
    (code: 'lainnya', label: 'Lainnya'),
  ];

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submitReason() async {
    if (_isSubmitting) return;
    final selected = _reasonItems[_selectedReason];
    final recordId =
        widget.recordId ?? AuthService.instance.todayAttendance?.recordId;

    if (recordId != null &&
        recordId > 0 &&
        AuthService.instance.isAuthenticated) {
      setState(() => _isSubmitting = true);
      try {
        await AuthService.instance.submitLateReason(
          recordId: recordId,
          reason: selected.code,
          note: _noteController.text.trim(),
        );
        if (!mounted) return;
        setState(() => _isSubmitting = false);
        AppSnackBar.show(context, 'Alasan keterlambatan berhasil disimpan.');
        Navigator.pop(context, true);
        return;
      } on ApiException catch (error) {
        if (!mounted) return;
        setState(() => _isSubmitting = false);
        AppSnackBar.show(context, error.message, isError: true);
        return;
      } catch (error) {
        if (!mounted) return;
        setState(() => _isSubmitting = false);
        AppSnackBar.show(
          context,
          'Gagal menyimpan alasan terlambat: $error',
          isError: true,
        );
        return;
      }
    }

    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final guardianDisplay =
        (widget.guardianName != null && widget.guardianName!.trim().isNotEmpty)
        ? widget.guardianName!
        : (StudentProfile.instance.guardianName.isNotEmpty
              ? StudentProfile.instance.guardianName
              : 'Wali Murid');

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.topRight,
                child: GestureDetector(
                  onTap: _isSubmitting
                      ? null
                      : () => Navigator.pop(context, false),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close,
                      color: AppColors.textPrimary,
                      size: 22,
                    ),
                  ),
                ),
              ),

              const Text(
                'Tercatat Terlambat!',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: AppColors.error,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'PERINGATAN DISIPLIN',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.error,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 20),

              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.inputBorder),
                ),
                child: Column(
                  children: [
                    _timeRow(
                      'Waktu Presensi',
                      widget.checkInTimeWib.replaceAll(':', '.'),
                      'WIB',
                    ),
                    const Divider(height: 1, color: AppColors.inputBorder),
                    _timeRow(
                      'Batas Toleransi',
                      widget.lateAfterTimeWib.replaceAll(':', '.'),
                      'WIB',
                    ),
                    const Divider(height: 1, color: AppColors.inputBorder),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Selisih Keterlambatan',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFE8CC),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Terlambat ${widget.lateMinutes} Menit',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF8B5A0F),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E8),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFF8B5A0F),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textPrimary,
                            height: 1.5,
                          ),
                          children: [
                            const TextSpan(text: 'Poin kedisiplinan '),
                            const TextSpan(
                              text: '-2 poin',
                              style: TextStyle(
                                color: AppColors.error,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            TextSpan(
                              text:
                                  '. Catatan keterlambatan akan diteruskan ke pihak sekolah dan wali murid ($guardianDisplay).',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              const Row(
                children: [
                  Icon(Icons.edit_note, size: 16, color: AppColors.primary),
                  SizedBox(width: 6),
                  Text(
                    'Klarifikasi Alasan Keterlambatan',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...List.generate(_reasonItems.length, (i) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedReason = i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _selectedReason == i
                              ? AppColors.primary
                              : AppColors.inputBorder,
                          width: _selectedReason == i ? 1.8 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _selectedReason == i
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            color: _selectedReason == i
                                ? AppColors.primary
                                : AppColors.textHint,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _reasonItems[i].label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: _selectedReason == i
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 4),
              TextField(
                controller: _noteController,
                maxLength: 120,
                decoration: InputDecoration(
                  hintText: 'Catatan tambahan (opsional, maks. 120 karakter)',
                  hintStyle: const TextStyle(fontSize: 12),
                  counterText: '',
                  filled: true,
                  fillColor: AppColors.inputFill,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              GestureDetector(
                onTap: _isSubmitting ? null : _submitReason,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        AppColors.buttonGradientStart,
                        AppColors.buttonGradientEnd,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(14),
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
                      const Icon(Icons.send, color: Colors.white, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        _isSubmitting
                            ? 'Menyimpan Alasan...'
                            : 'Konfirmasi & Kirim Alasan',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _timeRow(String label, String time, String tz) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          Text(
            time,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            tz,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
