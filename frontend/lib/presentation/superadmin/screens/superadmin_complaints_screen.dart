import 'package:flutter/material.dart';

import '../controllers/admin_complaints_controller.dart';
import '../repositories/admin_complaints_repository.dart';
import '../views/superadmin_complaints_view.dart';

class SuperAdminComplaintsScreen extends StatefulWidget {
  const SuperAdminComplaintsScreen({
    super.key,
    required this.backendApiUrl,
    required this.accessTokenProvider,
    this.repository,
  });

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final AdminComplaintsRepository? repository;

  @override
  State<SuperAdminComplaintsScreen> createState() =>
      _SuperAdminComplaintsScreenState();
}

class _SuperAdminComplaintsScreenState
    extends State<SuperAdminComplaintsScreen> {
  late final AdminComplaintsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AdminComplaintsController(
      repository:
          widget.repository ??
          AdminComplaintsRepository(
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
    builder: (context, _) => SuperAdminComplaintsView(controller: _controller),
  );
}
