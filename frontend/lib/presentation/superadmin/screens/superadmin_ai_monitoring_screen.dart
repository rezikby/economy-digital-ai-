import 'package:flutter/material.dart';

import '../controllers/admin_ai_monitoring_controller.dart';
import '../repositories/admin_ai_monitoring_repository.dart';
import '../views/superadmin_ai_monitoring_view.dart';

class SuperAdminAiMonitoringScreen extends StatefulWidget {
  const SuperAdminAiMonitoringScreen({
    super.key,
    required this.backendApiUrl,
    required this.accessTokenProvider,
    this.repository,
  });

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final AdminAiMonitoringRepository? repository;

  @override
  State<SuperAdminAiMonitoringScreen> createState() =>
      _SuperAdminAiMonitoringScreenState();
}

class _SuperAdminAiMonitoringScreenState
    extends State<SuperAdminAiMonitoringScreen> {
  late final AdminAiMonitoringController _controller;

  @override
  void initState() {
    super.initState();
    final repository =
        widget.repository ??
        AdminAiMonitoringRepository(
          backendApiUrl: widget.backendApiUrl,
          accessTokenProvider: widget.accessTokenProvider,
        );
    _controller = AdminAiMonitoringController(repository: repository)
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
    builder: (context, _) =>
        SuperAdminAiMonitoringView(controller: _controller),
  );
}
