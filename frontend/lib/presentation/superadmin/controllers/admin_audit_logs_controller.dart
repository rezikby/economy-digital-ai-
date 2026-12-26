import 'package:flutter/foundation.dart';

import '../repositories/admin_audit_logs_repository.dart';

class AdminAuditLogsController extends ChangeNotifier {
  AdminAuditLogsController({required this.repository});

  static const pageSize = 20;

  final AdminAuditLogsRepository repository;

  AdminAuditLogsPage? page;
  Object? error;
  int offset = 0;
  bool isLoading = true;
  bool _disposed = false;
  int _requestId = 0;

  Future<void> load({int? nextOffset}) async {
    final requestedOffset = nextOffset ?? offset;
    final requestId = ++_requestId;
    isLoading = true;
    error = null;
    _notify();
    try {
      final result = await repository.fetch(
        limit: pageSize,
        offset: requestedOffset,
      );
      if (_disposed || requestId != _requestId) return;
      page = result;
      offset = result.offset;
    } on AdminAuditLogsApiException catch (exception) {
      if (!_disposed && requestId == _requestId) error = exception;
    } on FormatException catch (exception) {
      if (!_disposed && requestId == _requestId) {
        error = FormatException('Respons audit log tidak valid: $exception');
      }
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
    _requestId++;
    super.dispose();
  }
}
