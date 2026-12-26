import 'package:flutter/foundation.dart';

import '../repositories/admin_ai_approvals_repository.dart';

class AdminAiApprovalsController extends ChangeNotifier {
  AdminAiApprovalsController({required this.repository});

  static const pageSize = 20;

  final AdminAiApprovalsRepository repository;

  AdminAiApprovalsPage? page;
  Object? error;
  String status = 'PENDING';
  int offset = 0;
  bool isLoading = true;
  String? busyApprovalId;
  bool _disposed = false;
  int _requestId = 0;

  void initialize() {
    load();
  }

  Future<void> load({int? offset, String? status}) async {
    if (offset != null) this.offset = offset;
    if (status != null) {
      this.status = status;
      this.offset = 0;
    }
    final requestId = ++_requestId;
    isLoading = true;
    error = null;
    _notify();
    try {
      final result = await repository.fetch(
        status: this.status,
        limit: pageSize,
        offset: this.offset,
      );
      if (_disposed || requestId != _requestId) return;
      page = result;
      this.offset = result.offset;
    } on Object catch (exception) {
      if (!_disposed && requestId == _requestId) error = exception;
    } finally {
      if (!_disposed && requestId == _requestId) {
        isLoading = false;
        _notify();
      }
    }
  }

  Future<String?> decide(
    AdminAiApproval approval, {
    required bool approve,
    String? decisionNote,
  }) async {
    busyApprovalId = approval.id;
    error = null;
    _notify();
    try {
      await repository.decide(
        approvalId: approval.id,
        decision: approve ? 'approve' : 'reject',
        decisionNote: decisionNote,
      );
      if (_disposed) return null;
      busyApprovalId = null;
      _notify();
      await load();
      return approve
          ? 'Task disetujui dan masuk antrean. Eksekusi belum dikonfirmasi.'
          : 'Task AI berhasil ditolak.';
    } on Object catch (exception) {
      if (!_disposed) {
        busyApprovalId = null;
        error = exception;
        _notify();
      }
      return null;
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
