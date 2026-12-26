import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../pembeli/screens/dashboard_pembeli_screen.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  static const _primary = Color(0xFF2563EB);
  static const _navy = Color(0xFF0F2D6B);
  static const _softBg = Color(0xFFF4F7FC);
  static const _border = Color(0xFFDDE5F4);
  static const _ink = Color(0xFF1E293B);
  static const _muted = Color(0xFF64748B);

  final _formKey = GlobalKey<FormState>();
  final _otpFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _otpController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _loading = false;
  bool _isOtpStep = false;
  bool _resendingOtp = false;
  OtpType _otpType = OtpType.signup;
  int _resendCooldown = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _startCooldown([int seconds = 60]) {
    _cooldownTimer?.cancel();
    setState(() => _resendCooldown = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown -= 1);
      }
    });
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? const Color(0xFFDC2626) : null,
        ),
      );
  }

  Future<void> _submitRegister() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    try {
      final email = _emailController.text.trim();
      final name = _usernameController.text.trim();
      final res = await Supabase.instance.client.auth.signUp(
        email: email,
        password: _passwordController.text,
        data: {
          'username': name,
          'full_name': name,
        },
      );

      if (!mounted) return;

      if (res.session == null) {
        // Supabase meminta konfirmasi email signup (mengirim kode OTP signup)
        setState(() {
          _otpType = OtpType.signup;
          _isOtpStep = true;
        });
      } else {
        // Jika auto-confirm aktif di Supabase, tetap kirim kode OTP login ke email
        await Supabase.instance.client.auth.signOut();
        await Supabase.instance.client.auth.signInWithOtp(
          email: email,
          shouldCreateUser: false,
        );
        if (!mounted) return;
        setState(() {
          _otpType = OtpType.email;
          _isOtpStep = true;
        });
      }
      _startCooldown(60);
      _showSnack(
        'Kode verifikasi telah dikirim ke $email. Cek kotak masuk atau folder spam.',
      );
    } on AuthException catch (e) {
      _showSnack(e.message, isError: true);
    } catch (_) {
      _showSnack('Terjadi kesalahan saat mendaftar. Coba lagi.', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyOtp() async {
    if (!_otpFormKey.currentState!.validate()) return;

    setState(() => _loading = true);
    try {
      final email = _emailController.text.trim();
      final code = _otpController.text.trim();
      final verifyRes = await Supabase.instance.client.auth.verifyOTP(
        email: email,
        token: code,
        type: _otpType,
      );

      if (!mounted) return;
      if (verifyRes.session != null) {
        _showSnack('Verifikasi berhasil! Selamat datang di Nusaniaga.');
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const DashboardPembeliScreen()),
          (route) => false,
        );
      } else {
        _showSnack('Email berhasil diverifikasi! Silakan masuk.');
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
        );
      }
    } on AuthException catch (e) {
      _showSnack('Verifikasi OTP gagal: ${e.message}', isError: true);
    } catch (_) {
      _showSnack('Kode OTP tidak valid atau sudah kedaluwarsa.', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resendOtp() async {
    if (_resendingOtp || _resendCooldown > 0) return;

    setState(() => _resendingOtp = true);
    try {
      final email = _emailController.text.trim();
      if (_otpType == OtpType.signup) {
        await Supabase.instance.client.auth.resend(
          type: OtpType.signup,
          email: email,
        );
      } else {
        await Supabase.instance.client.auth.signInWithOtp(
          email: email,
          shouldCreateUser: false,
        );
      }
      if (!mounted) return;
      _startCooldown(60);
      _showSnack('Kode OTP baru telah dikirim ulang ke email Anda.');
    } on AuthException catch (e) {
      _showSnack('Gagal kirim ulang OTP: ${e.message}', isError: true);
    } catch (_) {
      _showSnack('Gagal mengirim ulang OTP. Coba lagi.', isError: true);
    } finally {
      if (mounted) setState(() => _resendingOtp = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.sizeOf(context).width >= 600;

    return Scaffold(
      backgroundColor: _softBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: isTablet ? 36 : 20,
              vertical: 20,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        if (_isOtpStep) {
                          setState(() => _isOtpStep = false);
                        } else {
                          Navigator.of(context).maybePop();
                        }
                      },
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 16,
                        color: _navy,
                      ),
                      label: Text(
                        _isOtpStep ? 'Ubah Email' : 'Kembali',
                        style: const TextStyle(
                          color: _navy,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Image.asset(
                      'assets/images/logo_nusaniaga.png',
                      height: isTablet ? 80 : 68,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: EdgeInsets.all(isTablet ? 28 : 22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: _border),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0D0F2D6B),
                          blurRadius: 24,
                          offset: Offset(0, 10),
                        ),
                      ],
                    ),
                    child: _isOtpStep ? _buildOtpStep() : _buildRegisterForm(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRegisterForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Buat Akun Baru',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _navy,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Daftar untuk mulai berbelanja atau berjualan di Nusaniaga.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, fontSize: 13),
          ),
          const SizedBox(height: 22),
          _buildLabel('Nama Lengkap'),
          _buildField(
            controller: _usernameController,
            hint: 'Contoh: Budi Santoso',
            prefixIcon: Icons.person_outline_rounded,
            validator: (v) {
              if ((v ?? '').trim().length < 3) {
                return 'Nama minimal 3 karakter.';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          _buildLabel('Email'),
          _buildField(
            controller: _emailController,
            hint: 'nama@email.com',
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              final email = v?.trim() ?? '';
              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                return 'Masukkan alamat email yang valid.';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          _buildLabel('Kata Sandi'),
          _buildField(
            controller: _passwordController,
            hint: 'Minimal 6 karakter',
            prefixIcon: Icons.lock_outline_rounded,
            obscureText: _obscurePassword,
            validator: (v) {
              if ((v ?? '').length < 6) {
                return 'Kata sandi minimal 6 karakter.';
              }
              return null;
            },
            suffix: IconButton(
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: _muted,
                size: 20,
              ),
            ),
          ),
          const SizedBox(height: 14),
          _buildLabel('Konfirmasi Kata Sandi'),
          _buildField(
            controller: _confirmPasswordController,
            hint: 'Ulangi kata sandi',
            prefixIcon: Icons.lock_reset_outlined,
            obscureText: _obscureConfirmPassword,
            validator: (v) {
              if ((v ?? '').isEmpty) {
                return 'Konfirmasi kata sandi wajib diisi.';
              }
              if (v != _passwordController.text) {
                return 'Konfirmasi kata sandi tidak cocok.';
              }
              return null;
            },
            suffix: IconButton(
              onPressed: () => setState(
                () => _obscureConfirmPassword = !_obscureConfirmPassword,
              ),
              icon: Icon(
                _obscureConfirmPassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: _muted,
                size: 20,
              ),
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: _loading ? null : _submitRegister,
              style: FilledButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Daftar'),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'Sudah punya akun? ',
                style: TextStyle(color: _ink, fontSize: 13),
              ),
              GestureDetector(
                onTap: () {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  );
                },
                child: const Text(
                  'Masuk',
                  style: TextStyle(
                    color: _primary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOtpStep() {
    final email = _emailController.text.trim();
    return Form(
      key: _otpFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: Color(0xFFEFF6FF),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mark_email_read_outlined,
                color: _primary,
                size: 28,
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Verifikasi Kode OTP Email',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _navy,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Masukkan kode OTP 6 digit yang telah dikirim ke\n$email',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, fontSize: 13, height: 1.45),
          ),
          const SizedBox(height: 22),
          _buildLabel('Kode OTP (6 Digit)'),
          TextFormField(
            controller: _otpController,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(
              color: _navy,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: 10,
            ),
            validator: (v) {
              if ((v ?? '').trim().length < 6) {
                return 'Masukkan 6 digit kode OTP dari email.';
              }
              return null;
            },
            decoration: InputDecoration(
              counterText: '',
              hintText: '••••••',
              hintStyle: const TextStyle(
                color: Color(0xFFCBD5E1),
                letterSpacing: 10,
              ),
              filled: true,
              fillColor: _softBg,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _primary, width: 1.6),
              ),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: _loading ? null : _verifyOtp,
              style: FilledButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Verifikasi & Masuk'),
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: TextButton(
              onPressed: (_resendingOtp || _resendCooldown > 0)
                  ? null
                  : _resendOtp,
              child: Text(
                _resendCooldown > 0
                    ? 'Kirim ulang OTP dalam ${_resendCooldown}s'
                    : _resendingOtp
                        ? 'Mengirim ulang...'
                        : 'Kirim Ulang Kode OTP',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const Divider(height: 20),
          TextButton(
            onPressed: () {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
            child: const Text(
              'Sudah verifikasi lewat tautan email? Masuk sekarang',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: _muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabel(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: const TextStyle(
            color: _ink,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Widget _buildField({
    required TextEditingController controller,
    required String hint,
    required IconData prefixIcon,
    TextInputType? keyboardType,
    bool obscureText = false,
    Widget? suffix,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      validator: validator,
      style: const TextStyle(color: _ink, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
        prefixIcon: Icon(prefixIcon, size: 20, color: _muted),
        suffixIcon: suffix,
        filled: true,
        fillColor: _softBg,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFDC2626)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.5),
        ),
      ),
    );
  }
}
