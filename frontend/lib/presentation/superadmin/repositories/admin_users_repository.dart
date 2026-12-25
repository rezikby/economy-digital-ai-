import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/admin_user.dart';

class AdminUsersApiException implements Exception {
  const AdminUsersApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AdminBulkDeleteResult {
  const AdminBulkDeleteResult({required this.deletedIds, this.errorMessage});

  final List<String> deletedIds;
  final String? errorMessage;
}

class AdminUsersRepository {
  AdminUsersRepository({
    required this.backendApiUrl,
    required this.accessTokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final http.Client _client;

  Future<AdminUsersPageData> fetch({
    required String role,
    required int offset,
    int limit = 15,
    String search = '',
    DateTime? createdAfter,
  }) async {
    final uri = Uri.parse(backendApiUrl)
        .resolve('/api/v1/admin/users')
        .replace(
          queryParameters: {
            'role': role,
            'limit': '$limit',
            'offset': '$offset',
            if (search.trim().isNotEmpty) 'search': search.trim(),
            if (createdAfter != null)
              'created_after': createdAfter.toUtc().toIso8601String(),
          },
        );
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Daftar pengguna gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format daftar pengguna tidak valid.');
    }
    return AdminUsersPageData.fromJson(decoded);
  }

  Future<AdminUserDetails> fetchDetails(String userId) async {
    final uri = Uri.parse(
      backendApiUrl,
    ).resolve('/api/v1/admin/users/$userId/details');
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Detail pengguna gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format detail pengguna tidak valid.');
    }
    return AdminUserDetails.fromJson(decoded);
  }

  Future<Uint8List> exportUsers({
    required String role,
    required String fileFormat,
    String search = '',
    DateTime? createdAfter,
  }) async {
    final uri = Uri.parse(backendApiUrl)
        .resolve('/api/v1/admin/users/export')
        .replace(
          queryParameters: {
            'role': role,
            'format': fileFormat,
            if (search.trim().isNotEmpty) 'search': search.trim(),
            if (createdAfter != null)
              'created_after': createdAfter.toUtc().toIso8601String(),
          },
        );
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Ekspor daftar pengguna gagal');
    if (response.bodyBytes.isEmpty) {
      throw const FormatException('File ekspor yang diterima kosong.');
    }
    return response.bodyBytes;
  }

  Future<void> update({
    required String userId,
    required String fullName,
    required String? phone,
    required String role,
  }) async {
    final uri = _userUri(userId);
    final response = await _send(
      'PATCH',
      uri,
      body: {
        'full_name': fullName.trim(),
        'phone': phone?.trim(),
        'role': role,
      },
    );
    _throwForFailure(response, 'Perubahan akun gagal disimpan');
  }

  Future<void> delete(String userId) async {
    final response = await _send('DELETE', _userUri(userId));
    _throwForFailure(response, 'Akun gagal dihapus');
  }

  Future<AdminBulkDeleteResult> deleteMany(List<String> userIds) async {
    final response = await _send(
      'POST',
      Uri.parse(backendApiUrl).resolve('/api/v1/admin/users/bulk-delete'),
      body: {'user_ids': userIds},
    );
    if (response.statusCode == 207) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic> &&
          decoded['detail'] is Map<String, dynamic>) {
        final detail = decoded['detail'] as Map<String, dynamic>;
        final deletedIds = detail['deleted_ids'];
        if (deletedIds is List<dynamic> &&
            deletedIds.every((id) => id is String)) {
          return AdminBulkDeleteResult(
            deletedIds: deletedIds.cast<String>(),
            errorMessage: detail['message'] as String?,
          );
        }
      }
      throw const FormatException('Respons penghapusan massal tidak valid.');
    }
    _throwForFailure(response, 'Akun gagal dihapus');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> ||
        decoded['deleted_ids'] is! List<dynamic>) {
      throw const FormatException('Respons penghapusan massal tidak valid.');
    }
    final deletedIds = decoded['deleted_ids'] as List<dynamic>;
    if (!deletedIds.every((id) => id is String)) {
      throw const FormatException('Respons penghapusan massal tidak valid.');
    }
    return AdminBulkDeleteResult(deletedIds: deletedIds.cast<String>());
  }

  Uri _userUri(String userId) =>
      Uri.parse(backendApiUrl).resolve('/api/v1/admin/users/$userId');

  Future<http.Response> _send(
    String method,
    Uri uri, {
    Map<String, Object?>? body,
  }) async {
    final accessToken = accessTokenProvider();
    if (accessToken == null || accessToken.isEmpty) {
      throw const AdminUsersApiException('Sesi Super Admin tidak ditemukan.');
    }
    try {
      final request = http.Request(method, uri)
        ..headers.addAll({
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/json',
        });
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      return await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const AdminUsersApiException('Permintaan melewati batas waktu.');
    } on http.ClientException {
      throw const AdminUsersApiException(
        'Backend tidak dapat dihubungi. Periksa server dan URL backend.',
      );
    }
  }

  void _throwForFailure(http.Response response, String message) {
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const AdminUsersApiException(
        'Sesi tidak valid atau akun tidak memiliki akses Super Admin.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AdminUsersApiException(
        _responseDetail(response.body) ??
            '$message (HTTP ${response.statusCode}).',
      );
    }
  }

  String? _responseDetail(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (detail is String) return detail;
        if (detail is Map<String, dynamic> && detail['message'] is String) {
          return detail['message'] as String;
        }
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}
