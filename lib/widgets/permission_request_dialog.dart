import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/colors.dart';

enum AppPermissionType { location, camera, storage }

enum _PermissionChoice { alwaysWhileUsing, onlyThisTime, deny }

/// Dialog UI perizinan kontekstual M-Class untuk:
/// - Lokasi GPS (muncul di Dashboard / Peta Lokasi)
/// - Kamera (muncul di Pendaftaran Wajah & Scan Wajah)
/// - Akses File & Penyimpanan (muncul di Unggah Lampiran Surat Izin & Galeri Profil)
class AppPermissionDialog {
  AppPermissionDialog._();

  static const _storagePrefix = 'mclass_permission_always_';
  static final Set<AppPermissionType> _activeDialogs = {};

  static String _prefKey(AppPermissionType type) =>
      '$_storagePrefix${type.name}';

  static Future<bool> isPermanentlyAllowed(AppPermissionType type) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_prefKey(type)) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _saveAlwaysAllowed(AppPermissionType type) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey(type), true);
    } catch (_) {}
  }

  /// Menampilkan dialog perizinan UI M-Class sebelum mengakses fitur perangkat.
  /// Mengembalikan `true` jika pengguna mengizinkan (Saat aplikasi digunakan / Kali ini),
  /// dan `false` jika ditolak atau ditutup.
  static Future<bool> request(
    BuildContext context, {
    required AppPermissionType type,
    bool forcePrompt = false,
  }) async {
    if (!forcePrompt && await isPermanentlyAllowed(type)) {
      return true;
    }
    if (!context.mounted) return false;
    if (_activeDialogs.contains(type)) return false;

    _activeDialogs.add(type);
    try {
      final choice = await showDialog<_PermissionChoice>(
        context: context,
        barrierDismissible: true,
        barrierColor: AppColors.primary.withValues(alpha: 0.28),
        builder: (_) => _PermissionPromptDialog(type: type),
      );

      if (choice == _PermissionChoice.alwaysWhileUsing) {
        await _saveAlwaysAllowed(type);
        return true;
      }
      return choice == _PermissionChoice.onlyThisTime;
    } finally {
      _activeDialogs.remove(type);
    }
  }
}

class _PermissionPromptDialog extends StatelessWidget {
  const _PermissionPromptDialog({required this.type});

  final AppPermissionType type;

  @override
  Widget build(BuildContext context) {
    final config = _configFor(type);

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(
          color: AppColors.primary.withValues(alpha: 0.25),
          width: 1.2,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Baris header: badge M-Class + tombol tutup
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_user_outlined,
                          size: 13,
                          color: AppColors.primary,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Izin M-Class',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Material(
                    color: AppColors.inputFill,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () =>
                          Navigator.pop(context, _PermissionChoice.deny),
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Ikon utama permission
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: config.iconBg,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: config.iconColor.withValues(alpha: 0.22),
                    width: 2,
                  ),
                ),
                child: Icon(config.icon, size: 32, color: config.iconColor),
              ),
              const SizedBox(height: 16),

              // Judul
              Text(
                config.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 8),

              // Deskripsi
              Text(
                config.description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),

              // Chip ringkas informasi fitur
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.inputFill,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(config.detailIcon, size: 14, color: config.iconColor),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        config.detailText,
                        style: const TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Tombol 1: Izinkan saat aplikasi digunakan
              SizedBox(
                width: double.infinity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        AppColors.buttonGradientStart,
                        AppColors.buttonGradientEnd,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => Navigator.pop(
                        context,
                        _PermissionChoice.alwaysWhileUsing,
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 13,
                        ),
                        child: Text(
                          'Izinkan saat aplikasi digunakan',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Tombol 2: Izinkan kali ini
              SizedBox(
                width: double.infinity,
                child: Material(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => Navigator.pop(
                      context,
                      _PermissionChoice.onlyThisTime,
                    ),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      child: Text(
                        'Izinkan kali ini',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Tombol 3: Jangan izinkan
              SizedBox(
                width: double.infinity,
                child: Material(
                  color: const Color(0xFFF3F5F4),
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () =>
                        Navigator.pop(context, _PermissionChoice.deny),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      child: Text(
                        'Jangan izinkan',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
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

  _PermissionDialogConfig _configFor(AppPermissionType type) {
    switch (type) {
      case AppPermissionType.location:
        return const _PermissionDialogConfig(
          icon: Icons.location_on_rounded,
          iconColor: AppColors.primary,
          iconBg: AppColors.primarySoft,
          title: 'Izinkan M-Class mengakses lokasi perangkat?',
          description:
              'Lokasi GPS diperlukan untuk mendeteksi posisi Anda dan memastikan presensi dilakukan dalam radius sekolah.',
          detailIcon: Icons.my_location_rounded,
          detailText: 'Lokasi presisi • Validasi radius 100m',
        );
      case AppPermissionType.camera:
        return const _PermissionDialogConfig(
          icon: Icons.camera_alt_rounded,
          iconColor: Color(0xFF0F766E),
          iconBg: Color(0xFFE0F2F1),
          title: 'Izinkan M-Class mengakses kamera?',
          description:
              'Kamera diperlukan untuk pendaftaran wajah biometrik (M-FACE) dan scan wajah saat melakukan presensi.',
          detailIcon: Icons.face_retouching_natural_rounded,
          detailText: 'Kamera depan • Verifikasi wajah otomatis',
        );
      case AppPermissionType.storage:
        return const _PermissionDialogConfig(
          icon: Icons.folder_open_rounded,
          iconColor: Color(0xFF8B5A0F),
          iconBg: AppColors.izinBg,
          title: 'Izinkan M-Class membuka file & penyimpanan?',
          description:
              'Akses penyimpanan diperlukan untuk memilih surat dokter/wali (PDF, JPG, PNG) atau foto dari perangkat Anda.',
          detailIcon: Icons.upload_file_rounded,
          detailText: 'Berkas PDF, JPG, PNG • Foto Galeri',
        );
    }
  }
}

class _PermissionDialogConfig {
  const _PermissionDialogConfig({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.description,
    required this.detailIcon,
    required this.detailText,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String description;
  final IconData detailIcon;
  final String detailText;
}
