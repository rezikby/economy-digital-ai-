import 'dart:convert';

import 'package:http/http.dart' as http;

class AdminAiMonitoringApiException implements Exception {
  const AdminAiMonitoringApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AdminAiMonitoringSnapshot {
  const AdminAiMonitoringSnapshot({
    required this.summary,
    required this.agents,
    required this.recentTasks,
    required this.recentToolLogs,
    required this.recentAuditLogs,
  });

  final Map<String, int> summary;
  final List<Map<String, dynamic>> agents;
  final List<Map<String, dynamic>> recentTasks;
  final List<Map<String, dynamic>> recentToolLogs;
  final List<Map<String, dynamic>> recentAuditLogs;

  factory AdminAiMonitoringSnapshot.fromJson(Map<String, dynamic> json) {
    final rawSummary = json['summary'];
    if (rawSummary is! Map<String, dynamic>) {
      throw const FormatException('Ringkasan monitoring AI tidak valid.');
    }
    final summary = <String, int>{};
    for (final entry in rawSummary.entries) {
      if (entry.value is! num) {
        throw const FormatException(
          'Angka ringkasan monitoring AI tidak valid.',
        );
      }
      summary[entry.key] = (entry.value as num).toInt();
    }
    return AdminAiMonitoringSnapshot(
      summary: summary,
      agents: _parseRows(json['agents'], 'daftar agent AI'),
      recentTasks: _parseRows(json['recent_tasks'], 'daftar task AI'),
      recentToolLogs: _parseRows(json['recent_tool_logs'], 'riwayat tool AI'),
      recentAuditLogs: _parseRows(
        json['recent_audit_logs'],
        'riwayat audit AI',
      ),
    );
  }

  static List<Map<String, dynamic>> _parseRows(Object? value, String label) {
    if (value is! List<dynamic> ||
        !value.every((row) => row is Map<String, dynamic>)) {
      throw FormatException('Format $label tidak valid.');
    }
    return value.cast<Map<String, dynamic>>();
  }
}

class AdminAiMonitoringRepository {
  AdminAiMonitoringRepository({
    required this.backendApiUrl,
    required this.accessTokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final http.Client _client;

  Future<AdminAiMonitoringSnapshot> fetch() async {
    final token = accessTokenProvider();
    if (token == null || token.isEmpty) {
      throw const AdminAiMonitoringApiException('Sesi admin sudah berakhir.');
    }
    final uri = Uri.parse(backendApiUrl).resolve('/api/v1/admin/ai-monitoring');
    final response = await _client.get(
      uri,
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Monitoring AI gagal dimuat (${response.statusCode}).';
      try {
        final payload = jsonDecode(response.body);
        if (payload is Map<String, dynamic> && payload['detail'] is String) {
          message = payload['detail'] as String;
        }
      } on FormatException {
        // Keep the explicit HTTP status message for a non-JSON error body.
      }
      throw AdminAiMonitoringApiException(message);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Respons monitoring AI tidak valid.');
    }
    return AdminAiMonitoringSnapshot.fromJson(decoded);
  }
}
