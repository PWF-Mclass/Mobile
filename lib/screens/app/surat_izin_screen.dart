import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/student_profile.dart';
import '../../services/auth_service.dart';
import '../../utils/colors.dart';
import '../../utils/leave_attachment.dart';
import '../../utils/leave_picker_web_options_stub.dart'
    if (dart.library.js_interop) '../../utils/leave_picker_web_options.dart';
import '../../widgets/app_header.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/blur_background.dart';
import '../../widgets/permission_request_dialog.dart';
import 'detail/riwayat_izin_detail_screen.dart';
import 'surat_izin_berhasil_screen.dart';

class SuratIzinScreen extends StatefulWidget {
  final int initialIndex; // 0 = Sakit, 1 = Keperluan, 2 = Dispensasi
  final bool showBackButton;
  final VoidCallback? onBackToHome;

  const SuratIzinScreen({
    super.key,
    this.initialIndex = 0,
    this.showBackButton = true,
    this.onBackToHome,
  });

  @override
  State<SuratIzinScreen> createState() => _SuratIzinScreenState();
}

class _SuratIzinScreenState extends State<SuratIzinScreen> {
  final _scrollController = ScrollController();
  final _formKey = GlobalKey();
  final _alasanController = TextEditingController();

  int _selectedKategori = 0;
  DateTime? _tanggalDari;
  DateTime? _tanggalSampai;
  bool _isLoading = false;
  bool _isPickingLampiran = false;
  String? _historyLoadError;
  PlatformFile? _lampiran;
  int _lampiranSizeBytes = 0;

  final _kategori = ['Sakit', 'Keperluan', 'Dispensasi'];
  final _kategoriCodes = ['sakit', 'keperluan', 'dispensasi'];
  final _kategoriIcons = [
    Icons.medical_services_outlined,
    Icons.groups_outlined,
    Icons.emoji_events_outlined,
  ];

  @override
  void initState() {
    super.initState();
    _selectedKategori = widget.initialIndex;
    if (AuthService.instance.isAuthenticated) {
      _loadLeaveHistory();
    }
  }

  Future<void> _loadLeaveHistory() async {
    if (!AuthService.instance.isAuthenticated) return;
    if (mounted) {
      setState(() => _historyLoadError = null);
    }
    try {
      await AuthService.instance.fetchLeaveRequests();
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => _historyLoadError = err.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _historyLoadError =
            'Gagal memuat riwayat pengajuan surat izin dari server.',
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _alasanController.dispose();
    super.dispose();
  }

  void _scrollToForm() {
    final context = _formKey.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
      );
    }
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'Pilih Tanggal';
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
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final firstDate = isFrom
        ? DateTime(2024)
        : (_tanggalDari ?? DateTime(2024));
    final selectedDate = isFrom
        ? (_tanggalDari ?? DateTime.now())
        : (_tanggalSampai ?? _tanggalDari ?? DateTime.now());

    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate.isBefore(firstDate) ? firstDate : selectedDate,
      firstDate: firstDate,
      lastDate: DateTime(2030),
      barrierColor: const Color(0x66000000),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: AppColors.textPrimary,
              surfaceTint: Colors.transparent,
              outline: AppColors.inputBorder,
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(foregroundColor: AppColors.primary),
            ),
            datePickerTheme: DatePickerThemeData(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              headerBackgroundColor: AppColors.primary,
              headerForegroundColor: Colors.white,
              confirmButtonStyle: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
              ),
              cancelButtonStyle: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
              ),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        if (isFrom) {
          _tanggalDari = picked;
          if (_tanggalSampai != null && _tanggalSampai!.isBefore(picked)) {
            _tanggalSampai = null;
          }
        } else {
          _tanggalSampai = picked;
        }
      });
    }
  }

  int get _durasiHari {
    if (_tanggalDari == null || _tanggalSampai == null) return 0;
    return _tanggalSampai!.difference(_tanggalDari!).inDays + 1;
  }

  Future<void> _pickLampiran() async {
    if (_isPickingLampiran) return;

    final allowed = await AppPermissionDialog.request(
      context,
      type: AppPermissionType.storage,
    );
    if (!mounted) return;
    if (!allowed) {
      AppSnackBar.show(
        context,
        'Izin akses file penyimpanan diperlukan untuk memilih lampiran surat izin.',
        isError: true,
      );
      return;
    }

    setState(() => _isPickingLampiran = true);

    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Pilih lampiran surat izin',
        type: FileType.custom,
        allowedExtensions: supportedLeaveAttachmentExtensions.toList(),
        webOptions: leavePickerWebOptions,
      );
      if (!mounted || file == null) return;

      final sizeBytes = file.lengthSync() ?? await file.length();
      if (!mounted) return;
      if (sizeBytes == null) {
        AppSnackBar.show(
          context,
          'Ukuran berkas tidak dapat dibaca. Coba pilih berkas lain.',
          isError: true,
        );
        return;
      }

      final validationError = validateLeaveAttachment(
        extension: file.extension,
        sizeBytes: sizeBytes,
      );
      if (validationError != null) {
        AppSnackBar.show(context, validationError, isError: true);
        return;
      }

      if (sizeBytes > 5 * 1024 * 1024) {
        AppSnackBar.show(
          context,
          'Ukuran lampiran surat izin melebihi batas maksimal server (5 MB).',
          isError: true,
        );
        return;
      }

      setState(() {
        _lampiran = file;
        _lampiranSizeBytes = sizeBytes;
      });
      AppSnackBar.show(context, 'Lampiran berhasil dipilih');
    } on Exception catch (error) {
      if (mounted) {
        AppSnackBar.show(
          context,
          'Berkas gagal dipilih: $error',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingLampiran = false);
    }
  }

  Future<void> _handleSubmit() async {
    if (_tanggalDari == null) {
      AppSnackBar.show(context, 'Tanggal mulai belum dipilih', isError: true);
      return;
    }
    if (_tanggalSampai == null) {
      AppSnackBar.show(context, 'Tanggal selesai belum dipilih', isError: true);
      return;
    }
    final reason = _alasanController.text.trim();
    if (reason.isEmpty) {
      AppSnackBar.show(
        context,
        'Keterangan / alasan tidak boleh kosong',
        isError: true,
      );
      return;
    }
    if (reason.length < 5) {
      AppSnackBar.show(
        context,
        'Keterangan surat izin minimal 5 karakter.',
        isError: true,
      );
      return;
    }
    if (_lampiran == null) {
      AppSnackBar.show(
        context,
        'Lampiran bukti resmi wajib diunggah',
        isError: true,
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      LeaveRequestModel? created;
      final selectedLampiran = _lampiran!;
      final selectedKategoriLabel = _kategori[_selectedKategori];
      final selectedStart = _tanggalDari!;
      final selectedEnd = _tanggalSampai!;

      if (AuthService.instance.isAuthenticated) {
        final bytes = await selectedLampiran.xFile.readAsBytes();
        created = await AuthService.instance.createLeaveRequest(
          category: _kategoriCodes[_selectedKategori],
          startDate: selectedStart,
          endDate: selectedEnd,
          reason: reason,
          attachmentBytes: bytes,
          attachmentFilename: selectedLampiran.name,
        );
      } else {
        await Future.delayed(const Duration(milliseconds: 600));
      }

      if (!mounted) return;
      final submittedSizeBytes = _lampiranSizeBytes;
      setState(() {
        _isLoading = false;
        if (created != null) {
          _alasanController.clear();
          _tanggalDari = null;
          _tanggalSampai = null;
          _lampiran = null;
          _lampiranSizeBytes = 0;
        }
      });

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SuratIzinBerhasilScreen(
            kategori: selectedKategoriLabel,
            tanggalDari: selectedStart,
            tanggalSampai: selectedEnd,
            alasan: reason,
            namaLampiran: selectedLampiran.name,
            ukuranLampiranBytes: submittedSizeBytes > 0
                ? submittedSizeBytes
                : 1024,
            leaveRequest: created,
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppSnackBar.show(context, error.message, isError: true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppSnackBar.show(
        context,
        'Gagal mengirim surat izin: $error',
        isError: true,
      );
    }
  }

  Future<void> _handleQuickCancel(LeaveRequestModel item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Batalkan Pengajuan?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Batalkan pengajuan ${item.categoryLabel} (${item.formattedDateRange})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Kembali'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await AuthService.instance.cancelLeaveRequest(item.id);
      if (!mounted) return;
      AppSnackBar.show(context, 'Pengajuan surat izin berhasil dibatalkan.');
    } on ApiException catch (error) {
      if (!mounted) return;
      AppSnackBar.show(context, error.message, isError: true);
    } catch (error) {
      if (!mounted) return;
      AppSnackBar.show(
        context,
        'Gagal membatalkan pengajuan surat izin: $error',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final guardianPhone = StudentProfile.instance.guardianPhone;
    final guardianName = StudentProfile.instance.guardianName.isNotEmpty
        ? StudentProfile.instance.guardianName
        : 'Wali Murid';

    return Material(
      color: Colors.transparent,
      child: BlurBackground(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _loadLeaveHistory,
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 132),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppHeader(
                    title: 'M-Class',
                    subtitle: 'Surat Izin',
                    showBackButton: widget.showBackButton,
                    onBack: widget.onBackToHome,
                    notificationFromTabIndex: 3,
                  ),
                  const SizedBox(height: 16),
                  _buildRangkumanCard(),
                  const SizedBox(height: 16),
                  Container(key: _formKey),
                  _buildFormHeader(),
                  const SizedBox(height: 14),

                  const Text(
                    'Kategori Izin',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: List.generate(_kategori.length, (i) {
                      final selected = i == _selectedKategori;
                      return Expanded(
                        child: GestureDetector(
                          key: ValueKey('leave-category-$i'),
                          onTap: () => setState(() => _selectedKategori = i),
                          child: Container(
                            margin: EdgeInsets.only(
                              right: i == _kategori.length - 1 ? 0 : 8,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 16),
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
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  _kategoriIcons[i],
                                  size: 20,
                                  color: selected
                                      ? Colors.white
                                      : AppColors.textSecondary,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _kategori[i],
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
                  const SizedBox(height: 18),

                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Periode Tanggal Izin',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (_durasiHari > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Durasi: $_durasiHari Hari',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _dateField(
                          label: 'Dari',
                          date: _tanggalDari,
                          onTap: () => _pickDate(isFrom: true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _dateField(
                          label: 'Sampai',
                          date: _tanggalSampai,
                          onTap: () => _pickDate(isFrom: false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  const Text(
                    'Keterangan / Alasan Lengkap',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.inputFill,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.inputBorder),
                    ),
                    child: TextField(
                      controller: _alasanController,
                      maxLines: 4,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textPrimary,
                        height: 1.5,
                      ),
                      decoration: const InputDecoration(
                        hintText:
                            'Contoh: Mengalami demam dan disarankan istirahat oleh dokter klinik...',
                        hintStyle: TextStyle(
                          fontSize: 13,
                          color: AppColors.textHint,
                        ),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Lampiran Bukti Resmi',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const Text(
                        'PDF/JPG/PNG • Maks. 5 MB',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: _isPickingLampiran ? null : _pickLampiran,
                      mouseCursor: SystemMouseCursors.click,
                      borderRadius: BorderRadius.circular(14),
                      child: Ink(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        decoration: BoxDecoration(
                          color: _lampiran != null
                              ? AppColors.primarySoft.withValues(alpha: 0.4)
                              : AppColors.inputFill,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _lampiran != null
                                ? AppColors.primary
                                : AppColors.inputBorder,
                            width: _lampiran != null ? 1.5 : 1,
                          ),
                        ),
                        child: _lampiran == null
                            ? Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: const BoxDecoration(
                                      color: AppColors.primarySoft,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      _isPickingLampiran
                                          ? Icons.hourglass_top_rounded
                                          : Icons.upload_file,
                                      color: AppColors.primary,
                                      size: 24,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _isPickingLampiran
                                        ? 'Membuka pemilih berkas...'
                                        : 'Unggah Surat Dokter / Surat Wali',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Pilih dokumen PDF atau gambar JPG/PNG',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: AppColors.primary.withValues(
                                          alpha: 0.3,
                                        ),
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.add_photo_alternate_outlined,
                                          size: 14,
                                          color: AppColors.primary,
                                        ),
                                        SizedBox(width: 6),
                                        Text(
                                          'Pilih Berkas / Foto',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  const SizedBox(width: 8),
                                  Icon(
                                    switch (_lampiran!.extension
                                        ?.toLowerCase()) {
                                      'jpg' ||
                                      'jpeg' ||
                                      'png' => Icons.image_outlined,
                                      _ => Icons.picture_as_pdf_outlined,
                                    },
                                    color: AppColors.primary,
                                    size: 32,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _lampiran!.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${formatLeaveAttachmentSize(_lampiranSizeBytes)} • Ketuk untuk mengganti',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Hapus lampiran',
                                    onPressed: () {
                                      setState(() {
                                        _lampiran = null;
                                        _lampiranSizeBytes = 0;
                                      });
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      color: AppColors.error,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.chat_outlined,
                            color: AppColors.primary,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Kontak Wali Murid Terdaftar',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$guardianPhone ($guardianName)',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.verified,
                          color: AppColors.primary,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  GestureDetector(
                    onTap: _isLoading ? null : _handleSubmit,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            AppColors.buttonGradientStart,
                            AppColors.buttonGradientEnd,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.3),
                            blurRadius: 14,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Center(
                        child: _isLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.send,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'Kirim Permohonan Izin',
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

                  const SizedBox(height: 24),
                  _buildLeaveHistorySection(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeaveHistorySection() {
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (context, _) {
        if (!AuthService.instance.isAuthenticated) {
          return const SizedBox.shrink();
        }
        final items = AuthService.instance.leaveRequests;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.history_edu_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Daftar Pengajuan Izin Saya',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  '${items.length} Berkas',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_historyLoadError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _historyLoadError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF991B1B),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _loadLeaveHistory,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Coba Lagi'),
                      ),
                    ],
                  ),
                ),
              ),
            if (items.isEmpty && _historyLoadError == null)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.inputBorder),
                ),
                child: const Text(
                  'Belum ada riwayat pengajuan surat izin.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              )
            else
              ...items.map((item) => _buildLeaveItemCard(item)),
          ],
        );
      },
    );
  }

  Widget _buildLeaveItemCard(LeaveRequestModel item) {
    Color badgeBg = AppColors.izinBg;
    Color badgeFg = const Color(0xFF8B5A0F);
    if (item.status == 'disetujui') {
      badgeBg = AppColors.primarySoft;
      badgeFg = AppColors.primary;
    } else if (item.status == 'ditolak' || item.status == 'dibatalkan') {
      badgeBg = const Color(0xFFFFEBEE);
      badgeFg = AppColors.error;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.inputBorder),
      ),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => RiwayatIzinDetailScreen(
                leaveRequest: item,
                notificationFromTabIndex: 3,
              ),
            ),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${item.categoryLabel} • ${item.days} Hari',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    item.statusLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: badgeFg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              item.formattedDateRange,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.reason,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            if (item.isPending) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _handleQuickCancel(item),
                  icon: const Icon(
                    Icons.cancel_outlined,
                    size: 16,
                    color: AppColors.error,
                  ),
                  label: const Text(
                    'Batalkan Pengajuan',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.error,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dateField({
    required String label,
    required DateTime? date,
    required VoidCallback onTap,
  }) {
    final isEmpty = date == null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.inputFill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isEmpty ? AppColors.inputBorder : AppColors.primary,
            width: isEmpty ? 1 : 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 12,
                  color: isEmpty ? AppColors.textHint : AppColors.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _formatDate(date),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isEmpty
                          ? AppColors.textHint
                          : AppColors.textPrimary,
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

  Widget _buildRangkumanCard() {
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (context, _) {
        final leaves = AuthService.instance.leaveRequests;
        final isAuth = AuthService.instance.isAuthenticated;

        final disetujuiCount = isAuth
            ? leaves
                  .where((e) => e.status == 'disetujui')
                  .fold<int>(0, (sum, e) => sum + e.days)
            : 3;
        final sakitCount = isAuth
            ? leaves
                  .where((e) => e.category == 'sakit' && e.status != 'dibatalkan')
                  .fold<int>(0, (sum, e) => sum + e.days)
            : 1;
        final menungguCount = isAuth
            ? leaves.where((e) => e.status == 'menunggu').length
            : 1;

        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0F8A62), Color(0xFF0B6E4F)],
            ),
            borderRadius: BorderRadius.circular(20),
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
                    Icons.description_outlined,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'RINGKASAN SURAT IZIN',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      DateTime.now().toUtc().add(const Duration(hours: 7)).month >= 7
                          ? 'Semester Ganjil'
                          : 'Semester Genap',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _stat(
                      isAuth ? 'Disetujui' : 'Sisa Kuota',
                      '$disetujuiCount',
                      'Hari',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: _stat('Sakit', '$sakitCount', 'Hari')),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _stat('Menunggu', '$menungguCount', 'Berkas'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: _scrollToForm,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.add_circle_outline,
                        color: AppColors.primary,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Ajukan Surat Izin Baru',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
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

  Widget _stat(String label, String value, String unit) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10, color: Colors.white70),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  height: 1,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                style: const TextStyle(fontSize: 10, color: Colors.white70),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFormHeader() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.edit_document,
            size: 18,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Text(
            'Formulir Surat Izin',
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
            color: AppColors.inputFill,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Text(
            'Langkah 1/2',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}
