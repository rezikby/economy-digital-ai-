import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../auth/auth_service.dart';
import '../../../auth/supabase_auth_service.dart';
import '../controllers/superadmin_login_controller.dart';
import '../views/superadmin_login_view.dart';
import 'superadmin_dashboard_screen.dart';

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
    defaultValue: 'https://nusaniaga-api.vercel.app',
  );

  late final AuthService _authService;
  late final String _backendApiUrl;
  late final SuperAdminLoginController _controller;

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
    _controller = SuperAdminLoginController(authService: _authService);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SuperAdminLoginView(
    controller: _controller,
    onLoginSuccess: (identity) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => AdminDashboardPage(
            identity: identity,
            authService: _authService,
            backendApiUrl: _backendApiUrl,
          ),
        ),
      );
    },
  );
}
