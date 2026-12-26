import 'package:flutter/foundation.dart';

import '../repositories/admin_ai_monitoring_repository.dart';

class AdminAiMonitoringController extends ChangeNotifier {
  AdminAiMonitoringController({required this.repository});

  final AdminAiMonitoringRepository repository;

  AdminAiMonitoringSnapshot? snapshot;
  Object? error;
  bool isLoading = true;
  bool _disposed = false;
  int _requestId = 0;

  void initialize() {
    load();
  }

  Future<void> load() async {
    final requestId = ++_requestId;
    isLoading = true;
    error = null;
    _notify();
    try {
      final result = await repository.fetch();
      if (_disposed || requestId != _requestId) return;
      snapshot = result;
    } on Object catch (exception) {
      if (!_disposed && requestId == _requestId) error = exception;
    } finally {
      if (!_disposed && requestId == _requestId) {
        isLoading = false;
        _notify();
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
