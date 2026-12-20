import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/admin_users_controller.dart';
import '../models/admin_user.dart';
import '../repositories/admin_users_repository.dart';

part '../views/superadmin_users_view.dart';

const _usersPrimary = Color(0xFF003399);
const _usersPrimaryLight = Color(0xFFEFF4FF);
const _usersSurface = Color(0xFFF2F6FF);
const _usersCard = Colors.white;
const _usersBorder = Color(0xFFE5EAF3);
const _usersText = Color(0xFF172033);
const _usersSecondary = Color(0xFF64748B);
const _usersDanger = Color(0xFFCE3434);
const _usersDangerLight = Color(0xFFFEF3F2);
const _usersSuccess = Color(0xFF067647);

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
