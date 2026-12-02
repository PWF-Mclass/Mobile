import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/auth_service.dart';
import '../../utils/colors.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/auth_brand_header.dart';
import 'face_registration_screen.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();

  final _namaController = TextEditingController();
  final _nisnController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _konfirmasiController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureKonfirmasi = true;
  bool _isLoading = false;

  double _passwordStrength = 0.0;
  String _passwordStrengthText = '';
  Color _passwordStrengthColor = Colors.transparent;

  late AnimationController _animationController;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _slideAnimation = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );

    _animationController.forward();
    _passwordController.addListener(_checkPasswordStrength);
  }

  @override
  void dispose() {
    _animationController.dispose();
    _passwordController.removeListener(_checkPasswordStrength);
    _namaController.dispose();
    _nisnController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _konfirmasiController.dispose();
    super.dispose();
  }

  void _checkPasswordStrength() {
    final password = _passwordController.text;
    double strength = 0.0;

    final hasLetters = RegExp(r'[A-Za-z]').hasMatch(password);
    final hasDigits = RegExp(r'[0-9]').hasMatch(password);
    final hasUpperAndLower =
        RegExp(r'[A-Z]').hasMatch(password) &&
        RegExp(r'[a-z]').hasMatch(password);
    final hasSpecial = RegExp(r'[!@#$%^&*(),.?":{}|<>]').hasMatch(password);

    if (password.isEmpty) {
      strength = 0.0;
    } else if (password.length < 8 || !hasLetters || !hasDigits) {
      strength = 0.33; // Lemah (belum memenuhi kebijakan backend >= 8 & huruf+angka)
    } else if (hasUpperAndLower && (hasSpecial || password.length >= 10)) {
      strength = 1.0; // Kuat
    } else {
      strength = 0.66; // Sedang
    }

    if (!mounted) return;
    setState(() {
      _passwordStrength = strength;
      if (strength == 0.0) {
        _passwordStrengthText = '';
        _passwordStrengthColor = Colors.transparent;
      } else if (strength == 0.33) {
        _passwordStrengthText = 'Lemah';
        _passwordStrengthColor = Colors.red;
      } else if (strength == 0.66) {
        _passwordStrengthText = 'Sedang';
        _passwordStrengthColor = Colors.orange;
      } else {
        _passwordStrengthText = 'Kuat';
        _passwordStrengthColor = Colors.green;
      }
    });
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_passwordStrength < 0.66) {
      AppSnackBar.show(
        context,
        'Kata sandi minimal 8 karakter dan wajib mengandung huruf serta angka.',
        isError: true,
      );
      return;
    }

    final name = _namaController.text.trim();
    final nisn = _nisnController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final konfirmasi = _konfirmasiController.text;

    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);

    try {
      // 1. Daftarkan akun siswa ke POST /api/auth/mobile/register
      await AuthService.instance.register(
        name: name,
        nisn: nisn,
        email: email,
        password: password,
        passwordConfirmation: konfirmasi,
      );

      // 2. Login otomatis agar token tersedia untuk langkah pendaftaran wajah (POST /api/face/enroll)
      try {
        await AuthService.instance.login(identifier: nisn, password: password);
      } catch (_) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        AppSnackBar.show(
          context,
          'Registrasi berhasil, silakan masuk untuk melanjutkan pendaftaran wajah.',
        );
        await Future.delayed(const Duration(milliseconds: 700));
        if (mounted) Navigator.pop(context);
        return;
      }

      if (!mounted) return;
      setState(() => _isLoading = false);

      // 3. Lanjutkan ke Langkah 2: Pendaftaran Wajah (US-10)
      final faceStepCompleted = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => const FaceRegistrationScreen()),
      );
      if (!mounted) return;

      if (faceStepCompleted == true) {
        AppSnackBar.show(
          context,
          'Registrasi siswa & pendaftaran wajah berhasil! Silakan masuk.',
        );
      } else {
        AppSnackBar.show(
          context,
          'Registrasi siswa berhasil. Silakan masuk menggunakan akun Anda.',
        );
      }

      await Future.delayed(const Duration(milliseconds: 700));
      if (mounted) Navigator.pop(context);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppSnackBar.show(context, error.message, isError: true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppSnackBar.show(
        context,
        'Pendaftaran gagal: $error',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color bgColor = Color(0xFFC8E6C9);

    return Scaffold(
      backgroundColor: bgColor,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new,
            color: AppColors.primary,
            size: 20,
          ),
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 6, 20, 20),
                child: AuthBrandHeader(
                  title: 'Buat Akun M-Class',
                  description:
                      'Langkah 1 dari 2: lengkapi data untuk foto wajah.',
                ),
              ),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: SlideTransition(
                position: _slideAnimation,
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        AppColors.buttonGradientStart,
                        AppColors.buttonGradientEnd,
                      ],
                    ),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(36),
                      topRight: Radius.circular(36),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 20,
                        offset: Offset(0, -5),
                      ),
                    ],
                  ),
                  child: Container(
                    margin: const EdgeInsets.only(
                      top: 2,
                      left: 1.5,
                      right: 1.5,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(34),
                        topRight: Radius.circular(34),
                      ),
                    ),
                    child: Form(
                      key: _formKey,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          24,
                          26,
                          24,
                          MediaQuery.of(context).padding.bottom + 28,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                          _buildLabel('Nama Lengkap'),
                          const SizedBox(height: 8),
                          _buildTextField(
                            controller: _namaController,
                            hint: 'Contoh: Yasmine Shavira',
                            icon: Icons.person_outline,
                            validator: (value) =>
                                (value == null || value.trim().isEmpty)
                                ? 'Wajib di isi'
                                : null,
                          ),
                          const SizedBox(height: 16),

                          _buildLabel('NISN'),
                          const SizedBox(height: 8),
                          _buildTextField(
                            controller: _nisnController,
                            hint: 'Masukkan 10 Digit NISN',
                            icon: Icons.badge_outlined,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(10),
                            ],
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Wajib di isi';
                              }
                              if (!RegExp(r'^\d{10}$').hasMatch(value.trim())) {
                                return 'NISN harus 10 digit';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),

                          _buildLabel('Email'),
                          const SizedBox(height: 8),
                          _buildTextField(
                            controller: _emailController,
                            hint: 'akukeren@student.mts.id',
                            icon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Wajib di isi';
                              }
                              if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                  .hasMatch(value.trim())) {
                                return 'Format email tidak valid';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),

                          _buildLabel('Password Baru'),
                          const SizedBox(height: 8),
                          _buildTextField(
                            controller: _passwordController,
                            hint: 'Min. 8 karakter (huruf & angka)',
                            icon: Icons.lock_outline,
                            obscure: _obscurePassword,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: Colors.grey,
                                size: 20,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Wajib di isi';
                              }
                              if (value.length < 8) {
                                return 'Kata sandi minimal 8 karakter.';
                              }
                              if (!RegExp(r'[A-Za-z]').hasMatch(value) ||
                                  !RegExp(r'[0-9]').hasMatch(value)) {
                                return 'Wajib mengandung huruf dan angka.';
                              }
                              return null;
                            },
                          ),

                          if (_passwordController.text.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: _passwordStrength,
                                      backgroundColor: Colors.grey.shade200,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        _passwordStrengthColor,
                                      ),
                                      minHeight: 6,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  _passwordStrengthText,
                                  style: TextStyle(
                                    fontFamily: 'PlusJakartaSans',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _passwordStrengthColor,
                                  ),
                                ),
                              ],
                            ),
                          ],

                          const SizedBox(height: 16),

                          _buildLabel('Konfirmasi Password'),
                          const SizedBox(height: 8),
                          _buildTextField(
                            controller: _konfirmasiController,
                            hint: 'Masukkan Ulang Kata Sandi',
                            icon: Icons.lock_outline,
                            obscure: _obscureKonfirmasi,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureKonfirmasi
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: Colors.grey,
                                size: 20,
                              ),
                              onPressed: () => setState(
                                () => _obscureKonfirmasi = !_obscureKonfirmasi,
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Wajib di isi';
                              }
                              if (value != _passwordController.text) {
                                return 'Password tidak cocok';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 30),

                          SizedBox(
                            height: 52,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _handleRegister,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                elevation: 0,
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                              Colors.white,
                                            ),
                                      ),
                                    )
                                  : const Text(
                                      'Daftar Sekarang',
                                      style: TextStyle(
                                        fontFamily: 'PlusJakartaSans',
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 20),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                "Sudah punya akun? ",
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              GestureDetector(
                                onTap: () => Navigator.pop(context),
                                child: const Text(
                                  'Login',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                            const SizedBox(height: 10),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return RichText(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
        children: const [
          TextSpan(
            text: ' *',
            style: TextStyle(color: Colors.red),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscure = false,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    Widget? suffixIcon,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      style: const TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          color: Colors.grey,
          fontSize: 13,
        ),
        filled: true,
        fillColor: const Color(0xFFF5F7F6),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        prefixIcon: Icon(icon, color: AppColors.textSecondary, size: 20),
        suffixIcon: suffixIcon,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.red, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.red, width: 1.5),
        ),
        errorStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.red,
        ),
      ),
    );
  }
}
