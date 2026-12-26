import 'package:flutter/material.dart';

import '../../../auth/auth_service.dart';
import '../controllers/superadmin_login_controller.dart';

part '../components/login/superadmin_login_components.dart';

const _navy = Color(0xFF003399);
const _surface = Color(0xFFF2F6FF);
const _border = Color(0xFFE5EAF3);
const _textPrimary = Color(0xFF172033);
const _textSecondary = Color(0xFF64748B);
final _noHoverOverlay = WidgetStateProperty.resolveWith<Color?>(
  (states) => states.contains(WidgetState.hovered) ? Colors.transparent : null,
);

class SuperAdminLoginView extends StatefulWidget {
  const SuperAdminLoginView({
    super.key,
    required this.controller,
    required this.onLoginSuccess,
  });

  final SuperAdminLoginController controller;
  final ValueChanged<AuthIdentity> onLoginSuccess;

  @override
  State<SuperAdminLoginView> createState() => _SuperAdminLoginViewState();
}

class _SuperAdminLoginViewState extends State<SuperAdminLoginView> {
  final _formKey = GlobalKey<FormState>();
  final _emailFieldKey = GlobalKey<FormFieldState<String>>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  SuperAdminLoginController get _controller => widget.controller;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_controller.isSubmitting) return;
    _controller.markLoginAttempted();
    if (!_formKey.currentState!.validate()) return;

    final identity = await _controller.signIn(
      email: _emailController.text,
      password: _passwordController.text,
    );
    if (!mounted || identity == null) return;
    widget.onLoginSuccess(identity);
  }

  Future<void> _requestPasswordReset() async {
    if (_controller.isSubmitting) return;
    final emailError = _validateEmail(_emailController.text);
    if (emailError != null) {
      _controller.clearServerMessages();
      _emailFieldKey.currentState?.validate();
      return;
    }

    await _controller.requestPasswordReset(_emailController.text);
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
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => _buildLogin(context),
  );

  Widget _buildLogin(BuildContext context) {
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
                    autovalidateMode: _controller.hasAttemptedLogin
                        ? AutovalidateMode.onUserInteraction
                        : AutovalidateMode.disabled,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 4),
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
                          obscureText: !_controller.isPasswordVisible,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          validator: _validatePassword,
                          onChanged: _onEmailChanged,
                          onFieldSubmitted: (_) => _submit(),
                          decoration: _decoration(hint: 'Masukkan password')
                              .copyWith(
                                errorText: _controller.authError,
                                suffixIcon: IconButton(
                                  style: ButtonStyle(
                                    overlayColor: _noHoverOverlay,
                                  ),
                                  tooltip: _controller.isPasswordVisible
                                      ? 'Sembunyikan password'
                                      : 'Tampilkan password',
                                  onPressed:
                                      _controller.togglePasswordVisibility,
                                  icon: Icon(
                                    _controller.isPasswordVisible
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                  ),
                                ),
                              ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _controller.isSubmitting
                                ? null
                                : _requestPasswordReset,
                            style: ButtonStyle(overlayColor: _noHoverOverlay),
                            child: const Text('Lupa password?'),
                          ),
                        ),
                        if (_controller.recoveryMessage != null) ...[
                          _InlineMessage(
                            key: const Key('recovery-message'),
                            message: _controller.recoveryMessage!,
                            isSuccess: _controller.recoverySucceeded,
                          ),
                          const SizedBox(height: 8),
                        ],
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 48,
                          child: FilledButton(
                            onPressed: _controller.isSubmitting
                                ? null
                                : _submit,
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
                            child: _controller.isSubmitting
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
                              onPressed: _controller.isSubmitting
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

  void _onEmailChanged(String _) {
    _controller.clearServerMessages();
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
