import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../auth/auth_service.dart';
import '../repositories/admin_dashboard_repository.dart';

class AdminDashboardController extends ChangeNotifier {
  AdminDashboardController({
    required this.repository,
    required this.authService,
  });

  final DashboardRepository repository;
  final AuthService authService;

  AdminDashboardData? dashboard;
  String? errorMessage;
  bool isLoading = true;
  bool isSigningOut = false;
  bool _isDashboardRequestInProgress = false;
  bool _isDashboardVisible = true;
  bool _disposed = false;
  Timer? _autoRefreshTimer;

  void initialize() {
    loadDashboard();
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_isDashboardVisible &&
          !isSigningOut &&
          !_isDashboardRequestInProgress) {
        loadDashboard(silent: true);
      }
    });
  }

  void setDashboardVisible(bool visible) {
    _isDashboardVisible = visible;
  }

  Future<void> loadDashboard({bool silent = false}) async {
    if (_isDashboardRequestInProgress) return;
    _isDashboardRequestInProgress = true;
    if (!silent) {
      isLoading = dashboard == null;
      errorMessage = null;
      _notify();
    }
    try {
      dashboard = await repository.fetch();
      errorMessage = null;
      _notify();
    } on DashboardApiException catch (error) {
      errorMessage = error.message;
      _notify();
    } on FormatException catch (error) {
      errorMessage = 'Respons dashboard tidak valid: $error';
      _notify();
    } finally {
      if (!silent) isLoading = false;
      _isDashboardRequestInProgress = false;
      _notify();
    }
  }

  Future<bool> signOut() async {
    isSigningOut = true;
    errorMessage = null;
    _notify();
    var succeeded = false;
    try {
      await authService.signOut();
      succeeded = true;
    } on AuthServiceException catch (error) {
      errorMessage = error.message;
      _notify();
    } finally {
      isSigningOut = false;
      _notify();
    }
    return succeeded;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _autoRefreshTimer?.cancel();
    super.dispose();
  }
}
