import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/auth_service.dart';
import '../pembeli/screens/dashboard_pembeli_screen.dart';
import '../penjual/screens/dashboard_penjual_screen.dart';
import '../superadmin/repositories/admin_dashboard_repository.dart';
import '../superadmin/repositories/admin_users_repository.dart';
import '../superadmin/repositories/seller_applications_repository.dart';
import '../superadmin/screens/superadmin_dashboard_screen.dart';
import 'onboarding_screen.dart';

class AppStartScreen extends StatefulWidget {
  const AppStartScreen({
    super.key,
    required this.authService,
    required this.backendApiUrl,
    this.unauthenticatedBuilder,
    this.dashboardRepository,
    this.usersRepository,
    this.sellerApplicationsRepository,
    this.profileLoader,
  });

  final AuthService authService;
  final String backendApiUrl;
  final WidgetBuilder? unauthenticatedBuilder;
  final DashboardRepository? dashboardRepository;
  final AdminUsersRepository? usersRepository;
  final SellerApplicationsRepository? sellerApplicationsRepository;
  final Future<Map<String, dynamic>?> Function(String userId)? profileLoader;

  @override
  State<AppStartScreen> createState() => _AppStartScreenState();
}

class _AppStartScreenState extends State<AppStartScreen> {
  late Future<Widget> _startup;

  @override
  void initState() {
    super.initState();
    _startup = _restoreSession();
  }

  Future<Widget> _restoreSession() async {
    final identity = widget.authService.currentIdentity;
    if (identity == null) {
      return _unauthenticatedScreen();
    }

    if (!identity.isAdmin) {
      // Pada route /admin/login, jangan alihkan akun non-admin secara otomatis.
      if (widget.unauthenticatedBuilder != null) {
        return _unauthenticatedScreen();
      }
      return _restoreUserSession(identity);
    }

    try {
      await widget.authService.verifyAdminSession();
      return AdminDashboardPage(
        identity: identity,
        authService: widget.authService,
        backendApiUrl: widget.backendApiUrl,
        repository: widget.dashboardRepository,
        usersRepository: widget.usersRepository,
        sellerApplicationsRepository: widget.sellerApplicationsRepository,
      );
    } on AuthServiceException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        try {
          await widget.authService.signOut();
          return _unauthenticatedScreen();
        } on AuthServiceException {
          return _restoreError(
            'Sesi tidak valid dan belum dapat dihapus. Coba lagi.',
          );
        }
      }
      return _restoreError(
        'Sesi tersimpan, tetapi belum dapat diverifikasi. Periksa koneksi '
        'backend lalu coba lagi.',
      );
    }
  }

  Future<Widget> _restoreUserSession(AuthIdentity identity) async {
    try {
      final loader = widget.profileLoader ?? _loadProfileFromSupabase;
      final profile = await loader(identity.id).timeout(
        const Duration(seconds: 10),
      );

      final isActive = profile != null && profile['account_status'] == 'ACTIVE';
      final isSuperadmin = profile?['is_superadmin'] == true;
      final isBuyer = profile?['is_buyer'] == true;
      final isSeller = profile?['is_seller'] == true;

      if (!isActive || isSuperadmin || (!isBuyer && !isSeller)) {
        try {
          await widget.authService.signOut();
        } on AuthServiceException {
          return _restoreError(
            'Sesi tidak valid dan belum dapat dihapus. Coba lagi.',
          );
        }
        return _unauthenticatedScreen();
      }

      return isSeller
          ? const DashboardPenjualScreen()
          : const DashboardPembeliScreen();
    } catch (_) {
      return _restoreError(
        'Sesi tersimpan, tetapi profil belum dapat dimuat. Periksa koneksi '
        'internet lalu coba lagi.',
      );
    }
  }

  Future<Map<String, dynamic>?> _loadProfileFromSupabase(String userId) {
    return Supabase.instance.client
        .from('profiles')
        .select('account_status, is_buyer, is_seller, is_superadmin')
        .eq('id', userId)
        .maybeSingle();
  }

  Widget _unauthenticatedScreen() {
    return widget.unauthenticatedBuilder?.call(context) ??
        const OnboardingScreen();
  }

  Widget _restoreError(String message) {
    return _SessionRestoreError(message: message, onRetry: _retryRestore);
  }

  void _retryRestore() {
    final retry = _restoreSession();
    setState(() {
      _startup = retry;
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget>(
      future: _startup,
      builder: (context, snapshot) {
        if (snapshot.hasData) return snapshot.data!;
        if (snapshot.hasError) {
          return _restoreError(
            'Sesi tersimpan belum dapat dipulihkan. Coba lagi.',
          );
        }
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      },
    );
  }
}

class _SessionRestoreError extends StatelessWidget {
  const _SessionRestoreError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 36),
                const SizedBox(height: 16),
                Text(message, textAlign: TextAlign.center),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: onRetry,
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
