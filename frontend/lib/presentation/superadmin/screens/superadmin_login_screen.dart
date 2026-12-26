import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../auth/auth_service.dart';
import '../../../auth/supabase_auth_service.dart';
import 'superadmin_dashboard_screen.dart';

part '../components/login/superadmin_login_components.dart';

const _navy = Color(0xFF003399);
const _surface = Color(0xFFF2F6FF);
const _border = Color(0xFFE5EAF3);
const _textPrimary = Color(0xFF172033);
const _textSecondary = Color(0xFF64748B);
final _noHoverOverlay = WidgetStateProperty.resolveWith<Color?>(
  (states) => states.contains(WidgetState.hovered) ? Colors.transparent : null,
);

class SuperAdminLoginScreen extends StatefulWidget {
  const SuperAdminLoginScreen({
    super.key,
    this.authService,
    this.backendApiUrl,
  });

  final AuthService? authService;
  final String? backendApiUrl;

  @override
  State<SuperAdminLoginScreen> createState() => _SuperAdminLoginScreenState();
}

class _SuperAdminLoginScreenState extends State<SuperAdminLoginScreen> {
  static const _defaultBackendApiUrl = String.fromEnvironment(
    'BACKEND_API_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  final _formKey = GlobalKey<FormState>();
  final _emailFieldKey = GlobalKey<FormFieldState<String>>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  late final AuthService _authService;
  late final String _backendApiUrl;
  bool _isPasswordVisible = false;
  bool _isSubmitting = false;
  bool _hasAttemptedLogin = false;
  String? _authError;
  String? _recoveryMessage;
  bool _recoverySucceeded = false;

  @override
  void initState() {
    super.initState();
    _backendApiUrl = widget.backendApiUrl ?? _defaultBackendApiUrl;
    _authService =
        widget.authService ??
        SupabaseAuthService(
          client: Supabase.instance.client,
          backendApiUrl: _backendApiUrl,
        );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_hasAttemptedLogin) {
      setState(() => _hasAttemptedLogin = true);
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
      _authError = null;
      _recoveryMessage = null;
    });

    try {
      final identity = await _authService.signIn(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        asAdmin: true,
      );
      if (!mounted) return;

      if (!identity.isAdmin) {
        await _authService.signOut();
        if (!mounted) return;
        setState(() {
          _authError = 'Akun ini tidak memiliki akses Super Admin.';
        });
        return;
      }

      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => AdminDashboardPage(
            identity: identity,
            authService: _authService,
            backendApiUrl: _backendApiUrl,
          ),
        ),
      );
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _authError = _safeAuthError(error));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _requestPasswordReset() async {
    if (_isSubmitting) return;
    final emailError = _validateEmail(_emailController.text);
    if (emailError != null) {
      setState(() {
        _authError = null;
        _recoveryMessage = null;
        _recoverySucceeded = false;
      });
      _emailFieldKey.currentState?.validate();
      return;
    }

    setState(() {
      _isSubmitting = true;
      _authError = null;
      _recoveryMessage = null;
    });

    try {
      await _authService.requestPasswordReset(_emailController.text.trim());
      if (!mounted) return;
      setState(() {
        _recoverySucceeded = true;
        _recoveryMessage =
            'Jika email dapat menerima pemulihan, tautan akan dikirim.';
      });
    } on AuthServiceException {
      if (!mounted) return;
      setState(() {
        _recoverySucceeded = false;
        _recoveryMessage =
            'Permintaan pemulihan belum dapat diproses. Coba lagi nanti.';
      });
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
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

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Email wajib diisi.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Masukkan email akun Super Admin yang valid.';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Password wajib diisi.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                color: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  side: const BorderSide(color: _border),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Form(
                    key: _formKey,
                    autovalidateMode: _hasAttemptedLogin
                        ? AutovalidateMode.onUserInteraction
                        : AutovalidateMode.disabled,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 4),
                        Center(
                          child: Image.asset(
                            'assets/images/logo_nusaniaga.png',
                            height: 60,
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Masuk Super Admin',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _textPrimary,
                            fontSize: 23,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Gunakan akun Super Admin yang telah diaktifkan.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _textSecondary, fontSize: 13),
                        ),
                        const SizedBox(height: 28),
                        const Text(
                          'Email',
                          style: TextStyle(
                            color: _textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          key: _emailFieldKey,
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          validator: _validateEmail,
                          onChanged: _onEmailChanged,
                          decoration: _decoration(
                            hint: 'Masukkan email akun Super Admin',
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Password',
                          style: TextStyle(
                            color: _textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          key: const Key('superadmin-password'),
                          controller: _passwordController,
                          obscureText: !_isPasswordVisible,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          validator: _validatePassword,
                          onChanged: _onEmailChanged,
                          onFieldSubmitted: (_) => _submit(),
                          decoration: _decoration(hint: 'Masukkan password')
                              .copyWith(
                                errorText: _authError,
                                suffixIcon: IconButton(
                                  style: ButtonStyle(
                                    overlayColor: _noHoverOverlay,
                                  ),
                                  tooltip: _isPasswordVisible
                                      ? 'Sembunyikan password'
                                      : 'Tampilkan password',
                                  onPressed: () => setState(() {
                                    _isPasswordVisible = !_isPasswordVisible;
                                  }),
                                  icon: Icon(
                                    _isPasswordVisible
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                  ),
                                ),
                              ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _isSubmitting
                                ? null
                                : _requestPasswordReset,
                            style: ButtonStyle(overlayColor: _noHoverOverlay),
                            child: const Text('Lupa password?'),
                          ),
                        ),
                        if (_recoveryMessage != null) ...[
                          _InlineMessage(
                            key: const Key('recovery-message'),
                            message: _recoveryMessage!,
                            isSuccess: _recoverySucceeded,
                          ),
                          const SizedBox(height: 8),
                        ],
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 48,
                          child: FilledButton(
                            onPressed: _isSubmitting ? null : _submit,
                            style: ButtonStyle(
                              backgroundColor: const WidgetStatePropertyAll(
                                _navy,
                              ),
                              foregroundColor: const WidgetStatePropertyAll(
                                Colors.white,
                              ),
                              overlayColor: _noHoverOverlay,
                              shape: const WidgetStatePropertyAll(
                                RoundedRectangleBorder(
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(5),
                                  ),
                                ),
                              ),
                            ),
                            child: _isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Login'),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              'Belum punya akun platform? ',
                              style: TextStyle(
                                color: _textSecondary,
                                fontSize: 13,
                              ),
                            ),
                            TextButton(
                              onPressed: _isSubmitting
                                  ? null
                                  : () => Navigator.of(
                                      context,
                                    ).pushNamed('/register'),
                              style: ButtonStyle(overlayColor: _noHoverOverlay),
                              child: const Text('Daftar sebagai pengguna'),
                            ),
                          ],
                        ),
                        const Text(
                          'Akun Super Admin tidak dapat dibuat melalui pendaftaran publik.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _clearServerMessages() {
    if (_authError == null && _recoveryMessage == null) return;
    setState(() {
      _authError = null;
      _recoveryMessage = null;
    });
  }

  void _onEmailChanged(String _) {
    _clearServerMessages();
    final field = _emailFieldKey.currentState;
    if (field?.hasError == true) field!.validate();
  }

  InputDecoration _decoration({required String hint}) {
    return InputDecoration(
      hintText: hint,
      border: const UnderlineInputBorder(),
      enabledBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: Colors.black),
      ),
      focusedBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: Colors.black, width: 1.5),
      ),
      errorBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: Color(0xFFB54747)),
      ),
      focusedErrorBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: Color(0xFFB54747), width: 1.5),
      ),
    );
  }
}
