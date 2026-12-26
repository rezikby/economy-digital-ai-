import 'package:flutter/foundation.dart';

import '../../../auth/auth_service.dart';

class SuperAdminLoginController extends ChangeNotifier {
  SuperAdminLoginController({required this.authService});

  final AuthService authService;

  bool isPasswordVisible = false;
  bool isSubmitting = false;
  bool hasAttemptedLogin = false;
  String? authError;
  String? recoveryMessage;
  bool recoverySucceeded = false;
  bool _disposed = false;

  void markLoginAttempted() {
    if (hasAttemptedLogin) return;
    hasAttemptedLogin = true;
    _notify();
  }

  void togglePasswordVisibility() {
    isPasswordVisible = !isPasswordVisible;
    _notify();
  }

  void clearServerMessages() {
    if (authError == null && recoveryMessage == null) return;
    authError = null;
    recoveryMessage = null;
    _notify();
  }

  Future<AuthIdentity?> signIn({
    required String email,
    required String password,
  }) async {
    if (isSubmitting) return null;
    isSubmitting = true;
    authError = null;
    recoveryMessage = null;
    _notify();
    try {
      final identity = await authService.signIn(
        email: email.trim(),
        password: password,
        asAdmin: true,
      );
      if (!identity.isAdmin) {
        await authService.signOut();
        authError = 'Akun ini tidak memiliki akses Super Admin.';
        return null;
      }
      return identity;
    } on AuthServiceException catch (error) {
      authError = _safeAuthError(error);
      return null;
    } finally {
      isSubmitting = false;
      _notify();
    }
  }

  Future<void> requestPasswordReset(String email) async {
    if (isSubmitting) return;
    isSubmitting = true;
    authError = null;
    recoveryMessage = null;
    _notify();
    try {
      await authService.requestPasswordReset(email.trim());
      recoverySucceeded = true;
      recoveryMessage =
          'Jika email dapat menerima pemulihan, tautan akan dikirim.';
    } on AuthServiceException {
      recoverySucceeded = false;
      recoveryMessage =
          'Permintaan pemulihan belum dapat diproses. Coba lagi nanti.';
    } finally {
      isSubmitting = false;
      _notify();
    }
  }

  String _safeAuthError(AuthServiceException error) {
    final message = error.message.toLowerCase();
    if (message.contains('email atau password salah') ||
        message.contains('invalid login credentials')) {
      return 'Email atau password salah. Periksa kembali kredensial Anda.';
    }
    if (message.contains('tidak memiliki akses super admin') ||
        message.contains('role superadmin')) {
      return 'Akun ini tidak memiliki akses Super Admin.';
    }
    if (message.contains('verifikasi email')) {
      return 'Verifikasi email akun Anda sebelum login.';
    }
    if (message.contains('backend tidak dapat dihubungi')) {
      return 'Layanan verifikasi tidak dapat dihubungi. Coba lagi nanti.';
    }
    if (message.contains('melewati batas waktu')) {
      return 'Proses login melewati batas waktu. Silakan coba lagi.';
    }
    return 'Login belum dapat diproses. Periksa koneksi lalu coba lagi.';
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
