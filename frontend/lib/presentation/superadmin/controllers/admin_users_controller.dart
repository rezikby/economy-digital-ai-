import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/admin_user.dart';
import '../repositories/admin_users_repository.dart';

class AdminUsersController extends ChangeNotifier {
  AdminUsersController({required this.repository});

  static const pageSize = 15;

  final AdminUsersRepository repository;
  final selectedIds = <String>{};

  AdminUsersPageData? page;
  String role = 'all';
  String search = '';
  String? errorMessage;
  int offset = 0;
  bool isLoading = true;
  bool isMutating = false;
  bool isExporting = false;
  int _requestId = 0;
  bool _isAutoRefreshing = false;
  bool _disposed = false;
  Timer? _searchDebounce;
  Timer? _autoRefreshTimer;

  void initialize() {
    loadUsers();
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!isLoading && !isMutating && !isExporting && !_isAutoRefreshing) {
        loadUsers(silent: true);
      }
    });
  }

  void updateSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      final nextSearch = value.trim();
      if (search == nextSearch) return;
      search = nextSearch;
      loadUsers(resetOffset: true);
    });
  }

  Future<void> loadUsers({
    bool resetOffset = false,
    bool silent = false,
  }) async {
    if (resetOffset) offset = 0;
    final requestId = ++_requestId;
    if (silent) {
      _isAutoRefreshing = true;
    } else {
      isLoading = true;
      errorMessage = null;
      selectedIds.clear();
      _notify();
    }
    try {
      final result = await repository.fetch(
        role: role,
        offset: offset,
        limit: pageSize,
        search: search,
      );
      if (_disposed || requestId != _requestId) return;
      page = result;
      errorMessage = null;
      if (silent) {
        final visibleIds = result.items.map((user) => user.id).toSet();
        selectedIds.removeWhere((id) => !visibleIds.contains(id));
      }
      _notify();
    } on AdminUsersApiException catch (error) {
      if (!_disposed && requestId == _requestId) {
        errorMessage = error.message;
        _notify();
      }
    } on FormatException {
      if (!_disposed && requestId == _requestId) {
        errorMessage = 'Respons daftar pengguna tidak valid.';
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

  Future<AdminUserDetails> fetchUserDetails(String userId) {
    return repository.fetchDetails(userId);
  }

  void selectRole(String? value) {
    if (value == null || role == value) return;
    role = value;
    _notify();
    loadUsers(resetOffset: true);
  }

  void toggleUser(String userId, bool selected) {
    if (selected) {
      selectedIds.add(userId);
    } else {
      selectedIds.remove(userId);
    }
    _notify();
  }

  void togglePageSelection(List<AdminUser> users, bool selected) {
    if (selected) {
      selectedIds.addAll(users.map((user) => user.id));
    } else {
      selectedIds.removeAll(users.map((user) => user.id));
    }
    _notify();
  }

  Future<void> updateUser({
    required String userId,
    required String fullName,
    required String? phone,
    required String role,
  }) async {
    isMutating = true;
    _notify();
    try {
      await repository.update(
        userId: userId,
        fullName: fullName,
        phone: phone,
        role: role,
      );
      await loadUsers();
    } finally {
      isMutating = false;
      _notify();
    }
  }

  Future<void> deleteUser(String userId) async {
    isMutating = true;
    _notify();
    try {
      await repository.delete(userId);
      await loadUsers();
    } finally {
      isMutating = false;
      _notify();
    }
  }

  Future<AdminBulkDeleteResult> deleteSelectedUsers() async {
    final ids = selectedIds.toList(growable: false);
    if (ids.isEmpty) return const AdminBulkDeleteResult(deletedIds: []);
    isMutating = true;
    _notify();
    try {
      final result = await repository.deleteMany(ids);
      selectedIds.removeAll(result.deletedIds);
      await loadUsers();
      return result;
    } finally {
      isMutating = false;
      _notify();
    }
  }

  Future<Uint8List> exportUsers(String format) async {
    if (isExporting) {
      throw const AdminUsersApiException('Ekspor pengguna sedang berlangsung.');
    }
    isExporting = true;
    _notify();
    try {
      return await repository.exportUsers(
        role: role,
        search: search,
        fileFormat: format,
      );
    } finally {
      isExporting = false;
      _notify();
    }
  }

  Future<void> loadPreviousPage() async {
    offset = (offset - pageSize).clamp(0, offset);
    await loadUsers();
  }

  Future<void> loadNextPage() async {
    if (page == null || offset + pageSize >= page!.total) return;
    offset += pageSize;
    await loadUsers();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _searchDebounce?.cancel();
    _autoRefreshTimer?.cancel();
    super.dispose();
  }
}
