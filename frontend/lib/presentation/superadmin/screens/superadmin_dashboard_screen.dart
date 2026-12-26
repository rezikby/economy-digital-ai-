import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../auth/auth_service.dart';
import '../../../data/repositories/complaint_repository.dart';
import '../../../data/repositories/notification_repository.dart';
import '../../shared/complaint_widgets.dart';
import '../../shared/notification_bell_button.dart';
import '../../shared/user_profile_view.dart';
import '../components/superadmin_ai_chat_popup.dart';
import '../components/superadmin_module_placeholder.dart';
import '../controllers/admin_dashboard_controller.dart';
import '../admin_ui_theme.dart';
import '../models/admin_search_index.dart';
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
import 'superadmin_users_screen.dart';

part '../components/dashboard/superadmin_dashboard_components.dart';
part '../views/superadmin_dashboard_view.dart';

const _navy = SuperAdminUiTheme.sidebar;
const _blue = SuperAdminUiTheme.chartBase;
const _background = SuperAdminUiTheme.page;
const _bgSurface = SuperAdminUiTheme.surface;
const _accent = SuperAdminUiTheme.primary;
const _border = SuperAdminUiTheme.border;
const _textPrimary = SuperAdminUiTheme.textPrimary;
const _textSecondary = SuperAdminUiTheme.textSecondary;
const _sidebarText = Color(0xFFE5E7EB);
const _sidebarMuted = Color(0xFF8B8FA3);
const _dangerRed = SuperAdminUiTheme.danger;
const _warning = SuperAdminUiTheme.warning;
const _success = SuperAdminUiTheme.success;
const _dangerBg = SuperAdminUiTheme.dangerSoft;
const _dangerBorder = Color(0xFFF0C7C4);
const _warningBg = Color(0xFFFFF8E1);
const _warningBorder = Color(0xFFE8D7A5);
const _chartSurface = Color(0xFFFFFFFF);
const _chartGrid = Color(0xFFE8ECF2);
const _chartUsers = SuperAdminUiTheme.chartTop;
const _chartProducts = _blue;
const _chartTransactions = _success;

enum _DashboardTrendPreset { today, yesterday, sevenDays }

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
