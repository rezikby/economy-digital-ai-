import 'dart:async';

import 'package:flutter/foundation.dart';

import '../repositories/seller_applications_repository.dart';

class SellerApplicationsController extends ChangeNotifier {
  SellerApplicationsController({required this.repository});

  static const pageSize = 15;

  final SellerApplicationsRepository repository;
  final selectedApplicationIds = <String>{};

  SellerApplicationsPage? page;
  String? errorMessage;
  int offset = 0;
  int _requestId = 0;
  bool _isAutoRefreshing = false;
  bool isLoading = true;
  bool isReviewing = false;
  bool isDeleting = false;
  bool _disposed = false;
  Timer? _autoRefreshTimer;

  void initialize() {
    loadApplications();
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!isLoading &&
          !isDeleting &&
          !isReviewing &&
          !_isAutoRefreshing) {
        loadApplications(silent: true);
      }
    });
  }

  Future<void> loadApplications({int? nextOffset, bool silent = false}) async {
    if (nextOffset != null && nextOffset != offset) {
      selectedApplicationIds.clear();
      offset = nextOffset;
    }
    final requestId = ++_requestId;
    if (silent) {
      _isAutoRefreshing = true;
    } else {
      isLoading = true;
      errorMessage = null;
      _notify();
    }
    try {
      final result = await repository.fetch(offset: offset, limit: pageSize);
      if (_disposed || requestId != _requestId) return;
      page = result;
      errorMessage = null;
      if (silent) {
        final visibleIds = result.items
            .map((application) => application.id)
            .toSet();
        selectedApplicationIds.removeWhere((id) => !visibleIds.contains(id));
      }
      _notify();
    } on SellerApplicationsApiException catch (error) {
      if (!_disposed && requestId == _requestId) {
        errorMessage = error.message;
        _notify();
      }
    } on FormatException {
      if (!_disposed && requestId == _requestId) {
        errorMessage = 'Respons daftar pengajuan seller tidak valid.';
        _notify();
      }
    } finally {
      if (silent) _isAutoRefreshing = false;
      if (!_disposed && requestId == _requestId && !silent) {
        isLoading = false;
        _notify();
      }
    }
  }

  void toggleApplication(String applicationId, bool selected) {
    if (selected) {
      selectedApplicationIds.add(applicationId);
    } else {
      selectedApplicationIds.remove(applicationId);
    }
    _notify();
  }

  void togglePageSelection(
    List<SellerApplication> applications,
    bool selected,
  ) {
    if (selected) {
      selectedApplicationIds.addAll(
        applications.map((application) => application.id),
      );
    } else {
      selectedApplicationIds.removeAll(
        applications.map((application) => application.id),
      );
    }
    _notify();
  }

  Future<void> reviewApplication({
    required String applicationId,
    required String decision,
  }) async {
    isReviewing = true;
    _notify();
    try {
      await repository.review(applicationId: applicationId, decision: decision);
      await loadApplications();
    } finally {
      isReviewing = false;
      _notify();
    }
  }

  Future<void> deleteApplication(String applicationId) async {
    isDeleting = true;
    _notify();
    try {
      await repository.deleteOne(applicationId);
      selectedApplicationIds.remove(applicationId);
      await loadApplications();
    } finally {
      isDeleting = false;
      _notify();
    }
  }

  Future<SellerApplicationsDeleteResult> deleteSelectedApplications() async {
    final ids = selectedApplicationIds.toList(growable: false);
    if (ids.isEmpty) {
      return const SellerApplicationsDeleteResult(deletedIds: []);
    }
    isDeleting = true;
    _notify();
    try {
      final result = await repository.deleteMany(ids);
      selectedApplicationIds.removeAll(result.deletedIds);
      await loadApplications();
      return result;
    } finally {
      isDeleting = false;
      _notify();
    }
  }

  Future<void> loadPreviousPage() {
    return loadApplications(nextOffset: (offset - pageSize).clamp(0, offset));
  }

  Future<void> loadNextPage() async {
    final currentPage = page;
    if (currentPage == null ||
        offset + currentPage.items.length >= currentPage.total) {
      return;
    }
    await loadApplications(nextOffset: offset + pageSize);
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
