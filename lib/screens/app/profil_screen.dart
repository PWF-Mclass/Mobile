import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/student_profile.dart';
import '../../services/auth_service.dart';
import '../../utils/colors.dart';
import '../../widgets/app_header.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/blur_background.dart';
import '../../widgets/logout_dialog.dart';
import '../../widgets/permission_request_dialog.dart';
import '../../widgets/profile_avatar.dart';
import '../auth/face_registration_screen.dart';
import '../auth/login_screen.dart';

class ProfilScreen extends StatefulWidget {
  const ProfilScreen({super.key, this.onBackToHome});

  final VoidCallback? onBackToHome;

  @override
  State<ProfilScreen> createState() => _ProfilScreenState();
}

class _ProfilScreenState extends State<ProfilScreen> {
  final _nomorAbsenController = TextEditingController(
    text: StudentProfile.instance.attendanceNumber,
  );
  final _waController = TextEditingController(
    text: StudentProfile.instance.phoneNumber,
  );
  final _kontakWaliController = TextEditingController(
    text: StudentProfile.instance.guardianPhone,
  );
  final _alamatController = TextEditingController(
    text: StudentProfile.instance.address,
  );

  String _selectedKelas = _normalizeGrade(StudentProfile.instance.grade);
  static const _kelasOptions = ['7', '8', '9'];
  bool _isSaving = false;
  HomeroomTeacherInfo? _homeroomTeacher;
  FaceEnrollmentStatus? _faceStatus;

  static String _normalizeGrade(String grade) {
    if (_kelasOptions.contains(grade)) return grade;
    final match = RegExp(r'[789]').firstMatch(grade);
    return match?.group(0) ?? '7';
  }

  @override
  void initState() {
    super.initState();
    StudentProfile.instance.addListener(_syncControllersFromModel);
    _loadProfileFromBackend();
  }

  @override
  void dispose() {
    StudentProfile.instance.removeListener(_syncControllersFromModel);
    _nomorAbsenController.dispose();
    _waController.dispose();
    _kontakWaliController.dispose();
    _alamatController.dispose();
    super.dispose();
  }

  void _syncControllersFromModel() {
    if (!mounted) return;
    final profile = StudentProfile.instance;
    setState(() {
      _selectedKelas = _normalizeGrade(profile.grade);
      _nomorAbsenController.text = profile.attendanceNumber;
      _waController.text = profile.phoneNumber;
      _kontakWaliController.text = profile.guardianPhone;
      _alamatController.text = profile.address;
    });
  }

  String? _profileLoadError;

  Future<void> _loadProfileFromBackend() async {
    if (!AuthService.instance.isAuthenticated) return;
    if (mounted) {
      setState(() => _profileLoadError = null);
    }

    String? firstError;
    void recordError(Object err) {
      firstError ??= err is ApiException
          ? err.message
          : 'Gagal memuat data profil dari server.';
    }

    await AuthService.instance.fetchStudentProfile().catchError((Object e) {
      recordError(e);
      return <String, dynamic>{};
    });
    final homeroom = await AuthService.instance.fetchHomeroomTeacher();
    final faceStatus = await AuthService.instance.fetchFaceStatus().catchError(
      (Object e) {
        recordError(e);
        return _faceStatus ??
            const FaceEnrollmentStatus(enrolled: false, samples: 0);
      },
    );
    if (!mounted) return;
    setState(() {
      _homeroomTeacher = homeroom;
      _faceStatus = faceStatus;
      _profileLoadError = firstError;
    });
  }

  Future<void> _openFaceEnrollment() async {
    final completed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => const FaceRegistrationScreen(
          title: 'Biometrik Wajah (M-FACE)',
        ),
      ),
    );
    if (!mounted || completed != true) return;
    try {
      final updatedStatus = await AuthService.instance.fetchFaceStatus();
      if (!mounted) return;
      setState(() {
        _faceStatus = updatedStatus;
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      AppSnackBar.show(context, err.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.show(
        context,
        'Gagal menyegarkan status biometrik wajah dari server.',
        isError: true,
      );
    }
  }

  bool _isNumeric(TextEditingController controller) =>
      RegExp(r'^\d+$').hasMatch(controller.text);

  bool get _hasUnsavedChanges {
    final newPhone = _waController.text.trim();
    final newAddress = _alamatController.text.trim();
    final currentPhone = StudentProfile.instance.phoneNumber.trim();
    final currentAddress = StudentProfile.instance.address.trim();
    return newPhone != currentPhone || newAddress != currentAddress;
  }

  Future<void> _handleSave() async {
    setState(() {});
    if (!_hasUnsavedChanges) {
      AppSnackBar.show(
        context,
        'Data belum diperbarui karena belum ada perubahan data.',
        isError: true,
      );
      return;
    }

    if (!_isNumeric(_waController)) {
      AppSnackBar.show(
        context,
        'Periksa kembali nomor WhatsApp siswa (harus angka).',
        isError: true,
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      if (AuthService.instance.isAuthenticated) {
        await AuthService.instance.updateStudentContact(
          phone: _waController.text.trim(),
          address: _alamatController.text.trim(),
        );
      }

      await StudentProfile.instance.saveDetails(
        grade: _selectedKelas,
        attendanceNumber: _nomorAbsenController.text,
        phoneNumber: _waController.text.trim(),
        guardianPhone: _kontakWaliController.text,
        address: _alamatController.text.trim(),
      );

      if (mounted) {
        setState(() => _isSaving = false);
        AppSnackBar.show(context, 'Kontak & alamat berhasil diperbarui');
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _isSaving = false);
        AppSnackBar.show(context, error.message, isError: true);
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() => _isSaving = false);
        AppSnackBar.show(
          context,
          'Data profil gagal disimpan: $error',
          isError: true,
        );
      }
    }
  }

  Future<void> _showAvatarOptions() async {
    final hasAvatar =
        StudentProfile.instance.photoBytes != null ||
        (StudentProfile.instance.avatarUrl?.isNotEmpty ?? false);

    if (!hasAvatar) {
      await _changeProfilePhoto();
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.inputBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.primary,
                ),
                title: const Text(
                  'Pilih Foto Baru dari Galeri',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _changeProfilePhoto();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.error,
                ),
                title: const Text(
                  'Hapus Foto Profil',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.error,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _deleteProfilePhoto();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _deleteProfilePhoto() async {
    try {
      if (AuthService.instance.isAuthenticated) {
        await AuthService.instance.deleteAvatar();
      }
      await StudentProfile.instance.clearPhoto();
      if (mounted) {
        AppSnackBar.show(context, 'Foto profil berhasil dihapus');
      }
    } on ApiException catch (error) {
      if (mounted) {
        AppSnackBar.show(context, error.message, isError: true);
      }
    } catch (error) {
      if (mounted) {
        AppSnackBar.show(
          context,
          'Gagal menghapus foto profil: $error',
          isError: true,
        );
      }
    }
  }

  Future<void> _changeProfilePhoto() async {
    final allowed = await AppPermissionDialog.request(
      context,
      type: AppPermissionType.storage,
    );
    if (!mounted) return;
    if (!allowed) {
      AppSnackBar.show(
        context,
        'Izin akses penyimpanan/galeri diperlukan untuk memilih foto profil.',
        isError: true,
      );
      return;
    }

    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      if (image == null) return;

      final bytes = await image.readAsBytes();
      String? remoteUrl;
      if (AuthService.instance.isAuthenticated) {
        remoteUrl = await AuthService.instance.uploadAvatar(bytes);
      }
      await StudentProfile.instance.savePhoto(bytes, avatarUrl: remoteUrl);
      if (mounted) {
        AppSnackBar.show(context, 'Foto profil berhasil diperbarui');
      }
    } on ApiException catch (error) {
      if (mounted) {
        AppSnackBar.show(context, error.message, isError: true);
      }
    } on PlatformException catch (error) {
      if (mounted) {
        AppSnackBar.show(
          context,
          'Galeri tidak dapat dibuka: ${error.message ?? error.code}',
          isError: true,
        );
      }
    } on Exception catch (error) {
      if (mounted) {
        AppSnackBar.show(
          context,
          'Foto profil gagal disimpan: $error',
          isError: true,
        );
      }
    }
  }

  Future<void> _showChangePasswordDialog() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool isSubmitting = false;
    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.inputBorder,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Ganti Kata Sandi',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: currentCtrl,
                      obscureText: obscureCurrent,
                      decoration: InputDecoration(
                        labelText: 'Kata Sandi Saat Ini',
                        filled: true,
                        fillColor: AppColors.inputFill,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscureCurrent
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () => setModalState(
                            () => obscureCurrent = !obscureCurrent,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: newCtrl,
                      obscureText: obscureNew,
                      decoration: InputDecoration(
                        labelText: 'Kata Sandi Baru (Min. 8 karakter)',
                        filled: true,
                        fillColor: AppColors.inputFill,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscureNew
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () => setModalState(
                            () => obscureNew = !obscureNew,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: confirmCtrl,
                      obscureText: obscureConfirm,
                      decoration: InputDecoration(
                        labelText: 'Konfirmasi Kata Sandi Baru',
                        filled: true,
                        fillColor: AppColors.inputFill,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscureConfirm
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () => setModalState(
                            () => obscureConfirm = !obscureConfirm,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                setModalState(() => isSubmitting = true);
                                try {
                                  final msg = await AuthService.instance
                                      .changePassword(
                                        currentPassword: currentCtrl.text,
                                        newPassword: newCtrl.text,
                                        newPasswordConfirmation:
                                            confirmCtrl.text,
                                      );
                                  if (!sheetContext.mounted) return;
                                  Navigator.pop(sheetContext);
                                  if (mounted) {
                                    AppSnackBar.show(this.context, msg);
                                  }
                                } on ApiException catch (e) {
                                  if (sheetContext.mounted) {
                                    setModalState(() => isSubmitting = false);
                                  }
                                  if (mounted) {
                                    AppSnackBar.show(
                                      this.context,
                                      e.message,
                                      isError: true,
                                    );
                                  }
                                } catch (e) {
                                  if (sheetContext.mounted) {
                                    setModalState(() => isSubmitting = false);
                                  }
                                  if (mounted) {
                                    AppSnackBar.show(
                                      this.context,
                                      'Gagal memperbarui kata sandi: $e',
                                      isError: true,
                                    );
                                  }
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          isSubmitting ? 'Menyimpan...' : 'Perbarui Kata Sandi',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showActiveSessionsSheet() async {
    List<ActiveSessionItem> sessions;
    try {
      sessions = await AuthService.instance.listSessions();
    } on ApiException catch (e) {
      if (mounted) AppSnackBar.show(context, e.message, isError: true);
      return;
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(
          context,
          'Gagal memuat daftar sesi perangkat aktif.',
          isError: true,
        );
      }
      return;
    }
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.inputBorder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Sesi Perangkat Aktif',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              if (sessions.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Tidak ada data sesi aktif dari server.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                ...sessions.map(
                  (s) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.phone_android_rounded,
                      color: AppColors.primary,
                    ),
                    title: Text(
                      s.device,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      s.isCurrent ? 'Sesi perangkat ini' : (s.ip ?? s.platform),
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: s.isCurrent
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'Aktif',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          )
                        : IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: AppColors.error,
                            ),
                            onPressed: () async {
                              try {
                                await AuthService.instance.revokeSession(s.id);
                                if (sheetContext.mounted) {
                                  Navigator.pop(sheetContext);
                                }
                                if (mounted) {
                                  AppSnackBar.show(
                                    context,
                                    'Sesi perangkat berhasil dicabut.',
                                  );
                                }
                              } on ApiException catch (e) {
                                if (mounted) {
                                  AppSnackBar.show(
                                    context,
                                    e.message,
                                    isError: true,
                                  );
                                }
                              } catch (_) {
                                if (mounted) {
                                  AppSnackBar.show(
                                    context,
                                    'Gagal mencabut sesi perangkat.',
                                    isError: true,
                                  );
                                }
                              }
                            },
                          ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlurBackground(
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadProfileFromBackend,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppHeader(
                title: 'M-Class',
                subtitle: 'Profil',
                onBack: widget.onBackToHome,
                notificationFromTabIndex: 4,
              ),
              const SizedBox(height: 16),
              _buildTitleBar(),
              if (_profileLoadError != null) ...[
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
                          _profileLoadError!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF991B1B),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _loadProfileFromBackend,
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
              ],
              const SizedBox(height: 16),
              _buildStudentCard(),
              const SizedBox(height: 16),
              _buildFaceBiometricCard(),
              if (_homeroomTeacher != null) ...[
                const SizedBox(height: 16),
                _buildHomeroomCard(_homeroomTeacher!),
              ],
              const SizedBox(height: 16),
              _buildDataSection(),
              const SizedBox(height: 16),
              _buildAccountSecurityRow(),
              const SizedBox(height: 18),
              _buildSaveButton(),
              const SizedBox(height: 12),
              _buildLogoutButton(context),
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildTitleBar() {
    return const Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Profil Siswa',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Kelola data identitas dan kehadiran',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStudentCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Stack(
            children: [
              const ProfileAvatar(
                size: 64,
                borderColor: AppColors.primarySoft,
                borderWidth: 2,
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Material(
                  color: AppColors.primary,
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: _showAvatarOptions,
                    customBorder: const CircleBorder(),
                    child: const Padding(
                      padding: EdgeInsets.all(5),
                      child: Icon(Icons.edit, color: Colors.white, size: 13),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Siswa Aktif',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _selectedKelas,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  StudentProfile.instance.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'NISN: ${StudentProfile.instance.nisn}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Kartu Status Biometrik Wajah (`GET /api/face/status` & `POST /api/face/enroll` — M-FACE).
  Widget _buildFaceBiometricCard() {
    final status = _faceStatus ?? AuthService.instance.faceStatus;
    final isEnrolled = status?.enrolled ?? AuthService.instance.isFaceEnrolled;
    final samplesCount = status?.samples ?? 0;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isEnrolled
              ? AppColors.primary.withValues(alpha: 0.25)
              : const Color(0xFFFFB74D),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isEnrolled
                  ? AppColors.primarySoft
                  : const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isEnrolled
                  ? Icons.face_retouching_natural_rounded
                  : Icons.face_retouching_off_rounded,
              color: isEnrolled ? AppColors.primary : const Color(0xFFE65100),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEnrolled
                      ? 'Biometrik Wajah Terdaftar'
                      : 'Biometrik Wajah Belum Terdaftar',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: isEnrolled
                        ? AppColors.textPrimary
                        : const Color(0xFFE65100),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isEnrolled
                      ? '$samplesCount sampel wajah aktif • Persetujuan biometrik tercatat'
                      : 'Wajib mendaftarkan 3–5 sampel wajah untuk presensi',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: _openFaceEnrollment,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
            child: Text(
              isEnrolled ? 'Perbarui' : 'Daftar',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeroomCard(HomeroomTeacherInfo teacher) {
    final contactText = (teacher.phone != null && teacher.phone!.trim().isNotEmpty)
        ? teacher.phone!.trim()
        : teacher.email;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.supervisor_account_rounded,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  teacher.className != null && teacher.className!.isNotEmpty
                      ? 'Wali Kelas ${teacher.className}'
                      : 'Wali Kelas',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  teacher.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  contactText,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (contactText.isNotEmpty)
            IconButton(
              tooltip: 'Salin kontak wali kelas',
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: contactText));
                if (mounted) {
                  AppSnackBar.show(
                    context,
                    'Kontak wali kelas disalin: $contactText',
                  );
                }
              },
              icon: const Icon(
                Icons.copy_rounded,
                size: 18,
                color: AppColors.primary,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAccountSecurityRow() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _showChangePasswordDialog,
            icon: const Icon(Icons.lock_reset_rounded, size: 18),
            label: const Text('Ganti Sandi'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: BorderSide(color: AppColors.primary.withValues(alpha: 0.3)),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _showActiveSessionsSheet,
            icon: const Icon(Icons.devices_rounded, size: 18),
            label: const Text('Sesi Login'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: BorderSide(color: AppColors.primary.withValues(alpha: 0.3)),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDataSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Data Akademik & Pribadi',
                  style: TextStyle(
                    fontSize: 16,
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
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Status: Siap Diperbarui',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          _readonlyField(
            label: 'NISN (Nomor Induk Siswa Nasional)',
            value: StudentProfile.instance.nisn,
          ),
          const SizedBox(height: 8),
          const Text(
            'Data akademik dikunci oleh sekolah. Hubungi Operator TU jika terdapat kesalahan.',
            style: TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _readonlyField(
                  label: 'Kelas',
                  value: StudentProfile.instance.className.isNotEmpty
                      ? StudentProfile.instance.className
                      : 'Kelas $_selectedKelas',
                  icon: Icons.school_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _readonlyField(
                  label: 'Nomor Absen',
                  value: StudentProfile.instance.attendanceNumber.isNotEmpty
                      ? StudentProfile.instance.attendanceNumber
                      : '-',
                  icon: Icons.format_list_numbered_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _readonlyField(
                  label: 'Jenis Kelamin',
                  value: StudentProfile.instance.genderLabel,
                  icon: Icons.person_outline_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _readonlyField(
                  label: 'Kontak Wali Murid',
                  value: StudentProfile.instance.guardianPhone.isNotEmpty
                      ? StudentProfile.instance.guardianPhone
                      : '-',
                  icon: Icons.family_restroom_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          _inputField(
            label: 'Nomor WhatsApp Siswa',
            controller: _waController,
            icon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
            numericOnly: true,
          ),
          const SizedBox(height: 16),

          _inputField(
            label: 'Alamat Domisili Siswa',
            controller: _alamatController,
            icon: Icons.location_on_outlined,
            maxLines: 2,
          ),
        ],
      ),
    );
  }

  Widget _inputField({
    required String label,
    required TextEditingController controller,
    IconData? icon,
    TextInputType? keyboardType,
    int maxLines = 1,
    bool numericOnly = false,
  }) {
    final hasInvalidNumber = numericOnly && !_isNumeric(controller);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.inputFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasInvalidNumber ? AppColors.error : AppColors.inputBorder,
            ),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: AppColors.primary),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: keyboardType,
                  maxLines: maxLines,
                  onChanged: numericOnly ? (_) => setState(() {}) : null,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (hasInvalidNumber) ...[
          const SizedBox(height: 5),
          const Text(
            'Harus diisi angka.',
            style: TextStyle(
              color: AppColors.error,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }

  Widget _readonlyField({
    required String label,
    required String value,
    IconData icon = Icons.badge_outlined,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.inputFill,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const Icon(
                Icons.lock_outline_rounded,
                size: 16,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSaveButton() {
    return GestureDetector(
      onTap: _isSaving ? null : _handleSave,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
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
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.save_outlined, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Text(
              _isSaving ? 'Menyimpan...' : 'Simpan Perubahan Data',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogoutButton(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        final confirmed = await showLogoutDialog(context);
        if (!context.mounted) return;
        if (confirmed) {
          await AuthService.instance.logout();
          if (!context.mounted) return;
          AppSnackBar.show(context, 'Berhasil keluar dari akun');
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const LoginPage()),
            (route) => false,
          );
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFE0E0),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.logout, color: AppColors.error, size: 18),
            SizedBox(width: 8),
            Text(
              'Keluar dari Akun',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.error,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
