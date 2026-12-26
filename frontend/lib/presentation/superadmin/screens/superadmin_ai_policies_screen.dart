import 'package:flutter/material.dart';

import '../controllers/admin_ai_policies_controller.dart';
import '../repositories/admin_ai_policy_repository.dart';
import '../views/superadmin_ai_policies_view.dart';

class SuperAdminAiPoliciesScreen extends StatefulWidget {
  const SuperAdminAiPoliciesScreen({
    super.key,
    required this.backendApiUrl,
    required this.accessTokenProvider,
    this.repository,
  });

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final AdminAiPolicyRepository? repository;

  @override
  State<SuperAdminAiPoliciesScreen> createState() =>
      _SuperAdminAiPoliciesScreenState();
}

class _SuperAdminAiPoliciesScreenState
    extends State<SuperAdminAiPoliciesScreen> {
  late final AdminAiPoliciesController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AdminAiPoliciesController(
      repository:
          widget.repository ??
          AdminAiPolicyRepository(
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
  Widget build(BuildContext context) =>
      SuperAdminAiPoliciesView(controller: _controller);
}
