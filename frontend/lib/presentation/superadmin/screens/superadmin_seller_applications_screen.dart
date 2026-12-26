import 'dart:convert';

import 'package:flutter/material.dart';

import '../admin_ui_theme.dart';
import '../controllers/seller_applications_controller.dart';
import '../models/admin_search_index.dart';
import '../repositories/seller_applications_repository.dart';

part '../views/superadmin_seller_applications_view.dart';

const _sellerApplicationsPrimary = SuperAdminUiTheme.primary;
const _sellerApplicationsPrimaryLight = SuperAdminUiTheme.primarySoft;
const _sellerApplicationsText = SuperAdminUiTheme.textPrimary;
const _sellerApplicationsSecondary = SuperAdminUiTheme.textSecondary;
const _sellerApplicationsSurface = SuperAdminUiTheme.page;
const _sellerApplicationsBorder = SuperAdminUiTheme.border;
const _sellerApplicationsDanger = SuperAdminUiTheme.danger;
const _sellerApplicationsDangerLight = SuperAdminUiTheme.dangerSoft;

class SuperAdminSellerApplicationsScreen extends StatefulWidget {
  const SuperAdminSellerApplicationsScreen({
    super.key,
    required this.backendApiUrl,
    required this.accessTokenProvider,
    this.repository,
  });

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final SellerApplicationsRepository? repository;

  @override
  State<SuperAdminSellerApplicationsScreen> createState() =>
      _SuperAdminSellerApplicationsScreenState();
}

class _SuperAdminSellerApplicationsScreenState
    extends State<SuperAdminSellerApplicationsScreen> {
  late final SellerApplicationsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = SellerApplicationsController(
      repository:
          widget.repository ??
          SellerApplicationsRepository(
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
    builder: (context, _) =>
        _SuperAdminSellerApplicationsView(controller: _controller),
  );
}
