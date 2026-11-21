import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../services/auth_service.dart';
import '../../../utils/colors.dart';
import '../../../widgets/app_header.dart';
import '../../../widgets/app_snackbar.dart';
import '../../../widgets/blur_background.dart';

class RiwayatIzinDetailScreen extends StatefulWidget {
  const RiwayatIzinDetailScreen({
    super.key,
    this.kategori = 'Sakit',
    this.tanggal = '-',
    this.status = 'Menunggu Persetujuan',
    this.deskripsi,
    this.lampiran,
    this.notificationFromTabIndex = 1,
    this.leaveRequest,
    this.leaveId,
  });

  final String kategori;
  final String tanggal;
  final String status;
  final String? deskripsi;
  final String? lampiran;
  final int notificationFromTabIndex;
  final LeaveRequestModel? leaveRequest;
  final int? leaveId;

  @override
  State<RiwayatIzinDetailScreen> createState() =>
      _RiwayatIzinDetailScreenState();
}

class _RiwayatIzinDetailScreenState extends State<RiwayatIzinDetailScreen> {
  LeaveRequestModel? _detail;
  bool _isLoadingAttachment = false;
  bool _isCancelling = false;

  @override
  void initState() {
    super.initState();
    _detail = widget.leaveRequest;
    _refreshDetail();
  }

  Future<void> _refreshDetail() async {
    final id = _detail?.id ?? widget.leaveId;
    if (id == null || id <= 0 || !AuthService.instance.isAuthenticated) return;
    try {
      final fresh = await AuthService.instance.fetchLeaveRequestById(id);
      if (!mounted) return;
      setState(() => _detail = fresh);
    } on ApiException catch (err) {
      if (!mounted) return;
      AppSnackBar.show(context, err.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.show(
        context,
        'Gagal memuat detail pengajuan surat izin dari server.',
        isError: true,
      );
    }
  }

  String get _displayKategori => _detail?.categoryLabel ?? widget.kategori;
  String get _displayTanggal => _detail?.formattedDateRange ?? widget.tanggal;
  String get _displayStatus => _detail?.statusLabel ?? widget.status;
  String? get _displayDeskripsi => _detail?.reason ?? widget.deskripsi;
  String? get _displayLampiran => _detail != null
      ? 'Lampiran_Izin_${_detail!.id}.${_detail!.attachmentExtension}'
      : widget.lampiran;

  String get _judul =>
      _displayKategori == 'Sakit' ? 'Surat Izin Sakit' : 'Surat $_displayKategori';

  Future<void> _openAttachment() async {
    final item = _detail;
    if (item == null || item.id <= 0) {
      AppSnackBar.show(context, 'Membuka lampiran surat...');
      return;
    }
    if (_isLoadingAttachment) return;
    setState(() => _isLoadingAttachment = true);

    try {
      final bytes = await AuthService.instance.fetchLeaveAttachmentBytes(item.id);
      if (!mounted) return;
      setState(() => _isLoadingAttachment = false);

      if (!item.isPdf) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Lampiran Surat Izin',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(20),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 460),
                    child: Image.memory(bytes, fit: BoxFit.contain),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        final saved = await FilePicker.saveFile(
          dialogTitle: 'Simpan Lampiran Surat Izin',
          fileName: 'Lampiran_Izin_${item.id}.pdf',
          bytes: bytes,
          mimeType: 'application/pdf',
        );
        if (!mounted) return;
        if (saved != null) {
          AppSnackBar.show(context, 'Lampiran PDF berhasil disimpan.');
        }
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingAttachment = false);
      AppSnackBar.show(context, e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingAttachment = false);
      AppSnackBar.show(context, 'Gagal memuat lampiran: $e', isError: true);
    }
  }

  Future<void> _handleCancelLeave() async {
    final item = _detail;
    if (item == null || !item.isPending || _isCancelling) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Batalkan Surat Izin?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Pengajuan surat izin yang masih menunggu akan dibatalkan dan tidak diproses wali kelas.',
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

    setState(() => _isCancelling = true);
    try {
      final updated = await AuthService.instance.cancelLeaveRequest(item.id);
      if (!mounted) return;
      setState(() {
        _detail = updated;
        _isCancelling = false;
      });
      AppSnackBar.show(context, 'Pengajuan surat izin berhasil dibatalkan.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isCancelling = false);
      AppSnackBar.show(context, e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isCancelling = false);
      AppSnackBar.show(context, 'Gagal membatalkan pengajuan: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusCode = _detail?.status ?? 'disetujui';
    final Color statusColor;
    if (statusCode == 'ditolak' || statusCode == 'dibatalkan') {
      statusColor = AppColors.error;
    } else if (statusCode == 'menunggu') {
      statusColor = const Color(0xFFE65100);
    } else {
      statusColor = AppColors.primary;
    }

    return BlurBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: AppHeader(
                  title: 'M-Class',
                  subtitle: 'Bukti $_judul',
                  notificationFromTabIndex: widget.notificationFromTabIndex,
                  onBack: () => Navigator.pop(context),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        width: double.infinity,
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
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: const BoxDecoration(
                                color: Color(0xFFFDE68A),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _displayKategori == 'Sakit'
                                    ? Icons.medical_services_outlined
                                    : Icons.assignment_outlined,
                                size: 30,
                                color: const Color(0xFF8B5A0F),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _judul,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 20),
                            _buildRow('Kategori', _displayKategori),
                            if (_displayDeskripsi != null) ...[
                              const Divider(
                                color: AppColors.inputFill,
                                height: 1,
                              ),
                              _buildRow('Keperluan', _displayDeskripsi!),
                            ],
                            const Divider(
                              color: AppColors.inputFill,
                              height: 1,
                            ),
                            _buildRow('Tanggal', _displayTanggal),
                            if (_detail != null) ...[
                              const Divider(
                                color: AppColors.inputFill,
                                height: 1,
                              ),
                              _buildRow('Durasi', '${_detail!.days} Hari'),
                            ],
                            const Divider(
                              color: AppColors.inputFill,
                              height: 1,
                            ),
                            _buildRow(
                              'Status',
                              _displayStatus,
                              valueColor: statusColor,
                            ),
                            if (_detail?.reviewerName != null) ...[
                              const Divider(
                                color: AppColors.inputFill,
                                height: 1,
                              ),
                              _buildRow('Diproses Oleh', _detail!.reviewerName!),
                            ],
                            if (_detail?.reviewNote != null &&
                                _detail!.reviewNote!.trim().isNotEmpty) ...[
                              const Divider(
                                color: AppColors.inputFill,
                                height: 1,
                              ),
                              _buildRow('Catatan Guru', _detail!.reviewNote!),
                            ],
                          ],
                        ),
                      ),
                      if (_displayLampiran != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          width: double.infinity,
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
                              const Text(
                                'Lampiran Surat',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 12),
                              GestureDetector(
                                onTap: _openAttachment,
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.inputFill,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppColors.inputBorder,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: const BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          _detail != null && !_detail!.isPdf
                                              ? Icons.image_outlined
                                              : Icons.picture_as_pdf,
                                          color: _detail != null &&
                                                  !_detail!.isPdf
                                              ? AppColors.primary
                                              : Colors.red,
                                          size: 24,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          _displayLampiran!,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      _isLoadingAttachment
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.arrow_forward_ios,
                                              size: 14,
                                              color: AppColors.primary,
                                            ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_detail != null && _detail!.isPending) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: OutlinedButton.icon(
                            onPressed: _isCancelling ? null : _handleCancelLeave,
                            icon: const Icon(Icons.cancel_outlined),
                            label: Text(
                              _isCancelling
                                  ? 'Membatalkan...'
                                  : 'Batalkan Pengajuan Izin',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.error,
                              side: const BorderSide(color: AppColors.error),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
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

  Widget _buildRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: valueColor ?? AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
