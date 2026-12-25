import 'dart:convert';

import 'package:flutter/material.dart';

import '../controllers/seller_applications_controller.dart';
import '../repositories/seller_applications_repository.dart';

part '../views/superadmin_seller_applications_view.dart';

const _sellerApplicationsPrimary = Color(0xFF003399);
const _sellerApplicationsPrimaryLight = Color(0xFFEFF4FF);
const _sellerApplicationsText = Color(0xFF172033);
const _sellerApplicationsSecondary = Color(0xFF64748B);
const _sellerApplicationsSurface = Color(0xFFF2F6FF);
const _sellerApplicationsBorder = Color(0xFFE5EAF3);
const _sellerApplicationsDanger = Color(0xFFCE3434);
const _sellerApplicationsDangerLight = Color(0xFFFEF3F2);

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
