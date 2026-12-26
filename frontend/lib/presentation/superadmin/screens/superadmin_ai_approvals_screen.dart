import 'package:flutter/material.dart';

import '../controllers/admin_ai_approvals_controller.dart';
import '../repositories/admin_ai_approvals_repository.dart';
import '../views/superadmin_ai_approvals_view.dart';

class SuperAdminAiApprovalsScreen extends StatefulWidget {
  const SuperAdminAiApprovalsScreen({
    super.key,
    required this.backendApiUrl,
    required this.accessTokenProvider,
    this.repository,
  });

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final AdminAiApprovalsRepository? repository;

  @override
  State<SuperAdminAiApprovalsScreen> createState() =>
      _SuperAdminAiApprovalsScreenState();
}

class _SuperAdminAiApprovalsScreenState
    extends State<SuperAdminAiApprovalsScreen> {
  late final AdminAiApprovalsController _controller;

  @override
  void initState() {
    super.initState();
    final repository =
        widget.repository ??
        AdminAiApprovalsRepository(
          backendApiUrl: widget.backendApiUrl,
          accessTokenProvider: widget.accessTokenProvider,
        );
    _controller = AdminAiApprovalsController(repository: repository)
      ..initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => SuperAdminAiApprovalsView(controller: _controller),
  );
}
