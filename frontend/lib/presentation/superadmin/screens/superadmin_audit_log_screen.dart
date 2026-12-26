import 'package:flutter/material.dart';

import '../controllers/admin_audit_logs_controller.dart';
import '../repositories/admin_audit_logs_repository.dart';
import '../views/superadmin_audit_log_view.dart';

class SuperAdminAuditLogScreen extends StatefulWidget {
  const SuperAdminAuditLogScreen({
    super.key,
    required this.backendApiUrl,
    required this.accessTokenProvider,
    this.repository,
  });

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final AdminAuditLogsRepository? repository;

  @override
  State<SuperAdminAuditLogScreen> createState() =>
      _SuperAdminAuditLogScreenState();
}

class _SuperAdminAuditLogScreenState extends State<SuperAdminAuditLogScreen> {
  late final AdminAuditLogsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AdminAuditLogsController(
      repository:
          widget.repository ??
          AdminAuditLogsRepository(
            backendApiUrl: widget.backendApiUrl,
            accessTokenProvider: widget.accessTokenProvider,
          ),
    )..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => SuperAdminAuditLogView(controller: _controller),
  );
}
