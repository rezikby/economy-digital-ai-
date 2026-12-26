import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../admin_ui_theme.dart';
import '../controllers/admin_users_controller.dart';
import '../models/admin_search_index.dart';
import '../models/admin_user.dart';
import '../repositories/admin_users_repository.dart';

part '../views/superadmin_users_view.dart';

const _usersPrimary = SuperAdminUiTheme.primary;
const _usersPrimaryLight = SuperAdminUiTheme.primarySoft;
const _usersSurface = SuperAdminUiTheme.page;
const _usersCard = SuperAdminUiTheme.surface;
const _usersBorder = SuperAdminUiTheme.border;
const _usersText = SuperAdminUiTheme.textPrimary;
const _usersSecondary = SuperAdminUiTheme.textSecondary;
const _usersDanger = SuperAdminUiTheme.danger;
const _usersDangerLight = SuperAdminUiTheme.dangerSoft;
const _usersSuccess = SuperAdminUiTheme.success;

class SuperAdminUsersScreen extends StatefulWidget {
  const SuperAdminUsersScreen({
    super.key,
    required this.backendApiUrl,
    required this.accessTokenProvider,
    this.repository,
  });

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final AdminUsersRepository? repository;

  @override
  State<SuperAdminUsersScreen> createState() => _SuperAdminUsersScreenState();
}

class _SuperAdminUsersScreenState extends State<SuperAdminUsersScreen> {
  late final AdminUsersController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AdminUsersController(
      repository:
          widget.repository ??
          AdminUsersRepository(
            backendApiUrl: widget.backendApiUrl,
            accessTokenProvider: widget.accessTokenProvider,
          ),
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
    builder: (context, _) => _SuperAdminUsersView(controller: _controller),
  );
}
