import 'dart:convert';

import 'package:http/http.dart' as http;

class AdminAuditLogsApiException implements Exception {
  const AdminAuditLogsApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AdminAuditLogsPage {
  const AdminAuditLogsPage({
    required this.items,
    required this.columns,
    required this.total,
    required this.limit,
    required this.offset,
  });

  final List<Map<String, dynamic>> items;
  final List<String> columns;
  final int total;
  final int limit;
  final int offset;

  factory AdminAuditLogsPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final rawColumns = json['columns'];
    final total = json['total'];
    final limit = json['limit'];
    final offset = json['offset'];
    if (rawItems is! List<dynamic> ||
        !rawItems.every((item) => item is Map<String, dynamic>) ||
        rawColumns is! List<dynamic> ||
        !rawColumns.every((column) => column is String) ||
        total is! num ||
        limit is! num ||
        offset is! num) {
      throw const FormatException('Format daftar audit log tidak valid.');
    }
    return AdminAuditLogsPage(
      items: rawItems.cast<Map<String, dynamic>>(),
      columns: rawColumns.cast<String>(),
      total: total.toInt(),
      limit: limit.toInt(),
      offset: offset.toInt(),
    );
  }
}

class AdminAuditLogsRepository {
  AdminAuditLogsRepository({
    required this.backendApiUrl,
    required this.accessTokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final http.Client _client;

  Future<AdminAuditLogsPage> fetch({int limit = 20, int offset = 0}) async {
    final token = accessTokenProvider();
    if (token == null || token.isEmpty) {
      throw const AdminAuditLogsApiException('Sesi admin sudah berakhir.');
    }
    final uri = Uri.parse(backendApiUrl)
        .resolve('/api/v1/admin/audit-logs')
        .replace(queryParameters: {'limit': '$limit', 'offset': '$offset'});
    final response = await _client.get(
      uri,
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Audit log gagal dimuat (${response.statusCode}).';
      try {
        final payload = jsonDecode(response.body);
        if (payload is Map<String, dynamic> && payload['detail'] is String) {
          message = payload['detail'] as String;
        }
      } on FormatException {
        // Keep the explicit HTTP status message for a non-JSON error body.
      }
      throw AdminAuditLogsApiException(message);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Respons audit log tidak valid.');
    }
    return AdminAuditLogsPage.fromJson(decoded);
  }
}
