import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';

import '../repositories/admin_complaints_repository.dart';

class AdminComplaintsController extends ChangeNotifier {
  AdminComplaintsController({required this.repository});

  static const pageSize = 20;
  static const statusFilters = [
    ('OPEN', 'Baru'),
    ('ALL', 'Semua'),
    ('WAITING_SELLER', 'Menunggu Seller'),
    ('WAITING_BUYER', 'Menunggu Pembeli'),
    ('UNDER_REVIEW', 'Sedang ditinjau'),
    ('RESOLVED', 'Selesai'),
    ('REJECTED', 'Ditolak'),
    ('CLOSED', 'Ditutup'),
  ];

  final AdminComplaintsRepository repository;

  AdminComplaintsPage? page;
  Object? error;
  String status = 'OPEN';
  String search = '';
  int offset = 0;
  bool isLoading = true;

  AdminComplaint? detailComplaint;
  String? detailComplaintId;
  Object? detailError;
  bool isDetailLoading = false;
  bool isDetailBusy = false;

  bool _disposed = false;
  int _requestId = 0;
  int _detailRequestId = 0;

  void initialize() {
    load();
  }

  Future<void> load({
    int? nextOffset,
    String? nextStatus,
    String? searchQuery,
    String? nextSearch,
  }) async {
    if (searchQuery != null) search = searchQuery;
    if (nextStatus != null) {
      status = nextStatus;
      offset = 0;
    }
    if (nextSearch != null) {
      search = nextSearch;
      offset = 0;
    }
    if (nextOffset != null) offset = nextOffset;

    final requestId = ++_requestId;
    isLoading = true;
    error = null;
    _notify();
    try {
      final result = await repository.fetch(
        status: status,
        search: search,
        limit: pageSize,
        offset: offset,
      );
      if (_disposed || requestId != _requestId) return;
      page = result;
      offset = result.offset;
    } on Object catch (exception) {
      if (!_disposed && requestId == _requestId) error = exception;
    } finally {
      if (!_disposed && requestId == _requestId) {
        isLoading = false;
        _notify();
      }
    }
  }

  Future<void> loadDetail(String complaintId) async {
    final requestId = ++_detailRequestId;
    if (detailComplaintId != complaintId) detailComplaint = null;
    detailComplaintId = complaintId;
    isDetailLoading = true;
    detailError = null;
    _notify();
    try {
      final result = await repository.detail(complaintId);
      if (_disposed || requestId != _detailRequestId) return;
      detailComplaint = result;
    } on Object catch (exception) {
      if (!_disposed && requestId == _detailRequestId) {
        detailError = exception;
      }
    } finally {
      if (!_disposed && requestId == _detailRequestId) {
        isDetailLoading = false;
        _notify();
      }
    }
  }

  Future<bool> sendMessage({
    required String complaintId,
    required String body,
    required bool isInternal,
  }) async {
    final trimmedBody = body.trim();
    if (trimmedBody.isEmpty) return false;
    return _runDetailAction(complaintId, () async {
      await repository.addMessage(
        complaintId: complaintId,
        body: trimmedBody,
        isInternal: isInternal,
      );
    });
  }

  Future<bool> setStatus({
    required String complaintId,
    required String status,
    required String note,
  }) => _runDetailAction(complaintId, () async {
    await repository.setStatus(
      complaintId: complaintId,
      status: status,
      note: note,
    );
  });

  Future<bool> decide({
    required String complaintId,
    required String resolutionType,
    required String note,
  }) => _runDetailAction(complaintId, () async {
    await repository.decide(
      complaintId: complaintId,
      resolutionType: resolutionType,
      note: note,
    );
  });

  Future<bool> close({required String complaintId, required String? note}) =>
      _runDetailAction(complaintId, () async {
        await repository.close(complaintId: complaintId, note: note);
      });

  Future<bool> downloadAttachment({
    required String complaintId,
    required Map<String, dynamic> attachment,
  }) async {
    final attachmentId = attachment['id'];
    if (attachmentId is! String) {
      detailError = 'ID bukti komplain tidak valid.';
      _notify();
      return false;
    }

    isDetailBusy = true;
    detailError = null;
    _notify();
    try {
      final bytes = await repository.downloadAttachment(
        complaintId: complaintId,
        attachmentId: attachmentId,
      );
      final fileName = attachment['file_name'] as String? ?? 'bukti-komplain';
      final dotIndex = fileName.lastIndexOf('.');
      final extension = dotIndex > 0 && dotIndex < fileName.length - 1
          ? fileName.substring(dotIndex + 1)
          : 'bin';
      final contentType = attachment['content_type'] as String?;
      var mimeType = MimeType.other;
      for (final candidate in MimeType.values) {
        if (candidate.type == contentType) {
          mimeType = candidate;
          break;
        }
      }
      final customMimeType = mimeType == MimeType.other ? contentType : null;
      if (customMimeType != null && customMimeType.isNotEmpty) {
        mimeType = MimeType.custom;
      }
      await FileSaver.instance.saveFile(
        name: dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName,
        bytes: bytes,
        fileExtension: extension,
        mimeType: mimeType,
        customMimeType: customMimeType,
      );
      return true;
    } on Object catch (exception) {
      if (!_disposed) detailError = exception;
      return false;
    } finally {
      if (!_disposed) {
        isDetailBusy = false;
        _notify();
      }
    }
  }

  Future<bool> _runDetailAction(
    String complaintId,
    Future<void> Function() action,
  ) async {
    isDetailBusy = true;
    detailError = null;
    _notify();
    try {
      await action();
      if (_disposed) return false;
      isDetailBusy = false;
      await loadDetail(complaintId);
      await load();
      return true;
    } on Object catch (exception) {
      if (!_disposed) {
        detailError = exception;
        isDetailBusy = false;
        _notify();
      }
      return false;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _requestId++;
    _detailRequestId++;
    super.dispose();
  }
}
