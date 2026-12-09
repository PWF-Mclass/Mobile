import 'package:flutter/material.dart';

import '../../../services/auth_service.dart';
import '../../../utils/colors.dart';
import '../../../widgets/app_header.dart';
import '../../../widgets/blur_background.dart';

class PresensiDetailScreen extends StatelessWidget {
  const PresensiDetailScreen({
    super.key,
    this.statusLabel = 'Tepat Waktu',
    this.dateText = '-',
    this.checkInTime = '-',
    this.locationText = 'Area Sekolah',
    this.note,
    this.photoUrl,
    this.isSuccessStatus = true,
  });

  final String statusLabel;
  final String dateText;
  final String checkInTime;
  final String locationText;
  final String? note;
  final String? photoUrl;
  final bool isSuccessStatus;

  @override
  Widget build(BuildContext context) {
    final rawPhotoUrl = photoUrl?.trim();
    final resolvedPhotoUrl = rawPhotoUrl == null || rawPhotoUrl.isEmpty
        ? null
        : rawPhotoUrl.startsWith('http')
        ? rawPhotoUrl
        : rawPhotoUrl.startsWith('/')
        ? '${AuthService.instance.serverOrigin}$rawPhotoUrl'
        : rawPhotoUrl;

    return BlurBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: AppHeader(
                  title: 'M-Class',
                  subtitle: 'Bukti Presensi',
                  notificationFromTabIndex: 1,
                  onBack: () => Navigator.pop(context),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ==== FOTO BUKTI / VERIFIKASI BIOMETRIK ====
                      Container(
                        height: 220,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.2),
                          ),
                          image:
                              resolvedPhotoUrl != null &&
                                  resolvedPhotoUrl.startsWith('http')
                              ? DecorationImage(
                                  image: NetworkImage(resolvedPhotoUrl),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                        child: Stack(
                          children: [
                            if (resolvedPhotoUrl == null ||
                                !resolvedPhotoUrl.startsWith('http'))
                              const Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.face_retouching_natural_rounded,
                                      size: 64,
                                      color: AppColors.primary,
                                    ),
                                    SizedBox(height: 8),
                                    Text(
                                      'Verifikasi Biometrik & GPS',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            Align(
                              alignment: Alignment.bottomLeft,
                              child: Container(
                                margin: const EdgeInsets.all(12),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isSuccessStatus
                                          ? Icons.verified
                                          : Icons.info_outline,
                                      color: Colors.white,
                                      size: 14,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      isSuccessStatus
                                          ? 'Wajah & GPS Terverifikasi'
                                          : statusLabel,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // ==== DETAIL INFORMASI ====
                      Container(
                        padding: const EdgeInsets.all(20),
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
                              'Detail Presensi',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            _buildRow(
                              'Status',
                              statusLabel,
                              isHighlight: true,
                              isSuccess: isSuccessStatus,
                            ),
                            _buildDivider(),
                            _buildRow('Tanggal', dateText),
                            _buildDivider(),
                            _buildRow('Jam Masuk', checkInTime),
                            _buildDivider(),
                            _buildRow('Lokasi', locationText),
                            if (note != null && note!.trim().isNotEmpty) ...[
                              _buildDivider(),
                              _buildRow('Keterangan', note!.trim()),
                            ],
                          ],
                        ),
                      ),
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

  Widget _buildRow(
    String label,
    String value, {
    bool isHighlight = false,
    bool isSuccess = true,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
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
              textAlign: TextAlign.right,
              style: TextStyle(
                color: isHighlight
                    ? (isSuccess ? AppColors.primary : const Color(0xFFB45309))
                    : AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return const Divider(color: AppColors.inputFill, height: 1);
  }
}
