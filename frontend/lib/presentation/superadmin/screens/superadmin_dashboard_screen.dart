import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../auth/auth_service.dart';
import '../../../data/repositories/complaint_repository.dart';
import '../../../data/repositories/notification_repository.dart';
import '../../shared/complaint_widgets.dart';
import '../../shared/notification_bell_button.dart';
import '../../shared/user_profile_view.dart';
import '../components/superadmin_ai_chat_popup.dart';
import '../components/superadmin_module_placeholder.dart';
import '../controllers/admin_dashboard_controller.dart';
import '../repositories/admin_dashboard_repository.dart';
import '../repositories/admin_users_repository.dart';
import '../repositories/seller_applications_repository.dart';
import 'superadmin_ai_approvals_screen.dart';
import 'superadmin_ai_monitoring_screen.dart';
import 'superadmin_ai_policies_screen.dart';
import 'superadmin_audit_log_screen.dart';
import 'superadmin_complaints_screen.dart';
import 'superadmin_seller_applications_screen.dart';
import 'superadmin_system_health_screen.dart';
import 'superadmin_transactions_screen.dart';
import 'superadmin_users_screen.dart';

part '../components/dashboard/superadmin_dashboard_components.dart';
part '../views/superadmin_dashboard_view.dart';

const _navy = Color(0xFF003399);
const _blue = Color(0xFF2563EB);
const _background = Color(0xFFFFFFFF);
const _surface = Color(0xFFF2F6FF);
const _border = Color(0xFFE5EAF3);
const _textPrimary = Color(0xFF172033);
const _textSecondary = Color(0xFF64748B);
const _dangerRed = Color(0xFFB42318);

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({
    super.key,
    required this.identity,
    required this.authService,
    required this.backendApiUrl,
    this.repository,
    this.usersRepository,
    this.sellerApplicationsRepository,
  });

  final AuthIdentity identity;
  final AuthService authService;
  final String backendApiUrl;
  final DashboardRepository? repository;
  final AdminUsersRepository? usersRepository;
  final SellerApplicationsRepository? sellerApplicationsRepository;

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  late final AdminDashboardController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AdminDashboardController(
      repository:
          widget.repository ??
          DashboardRepository(
            backendApiUrl: widget.backendApiUrl,
            accessTokenProvider: () => widget.authService.currentAccessToken,
          ),
      authService: widget.authService,
    )..initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => _AdminDashboardView(
      identity: widget.identity,
      authService: widget.authService,
      backendApiUrl: widget.backendApiUrl,
      controller: _controller,
      usersRepository: widget.usersRepository,
      sellerApplicationsRepository: widget.sellerApplicationsRepository,
    ),
  );
}
