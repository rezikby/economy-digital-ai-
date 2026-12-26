import 'dart:convert';

import 'package:http/http.dart' as http;

class AdminAiApprovalsApiException implements Exception {
  const AdminAiApprovalsApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AdminAiApprovalsPage {
  const AdminAiApprovalsPage({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  final List<AdminAiApproval> items;
  final int total;
  final int limit;
  final int offset;

  factory AdminAiApprovalsPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final total = json['total'];
    final limit = json['limit'];
    final offset = json['offset'];
    if (rawItems is! List<dynamic> ||
        !rawItems.every((item) => item is Map<String, dynamic>) ||
        total is! num ||
        limit is! num ||
        offset is! num) {
      throw const FormatException('Format daftar persetujuan AI tidak valid.');
    }
    return AdminAiApprovalsPage(
      items: rawItems
          .cast<Map<String, dynamic>>()
          .map(AdminAiApproval.fromJson)
          .toList(),
      total: total.toInt(),
      limit: limit.toInt(),
      offset: offset.toInt(),
    );
  }
}

class AdminAiApproval {
  const AdminAiApproval({
    required this.id,
    required this.taskId,
    required this.approverId,
    required this.action,
    required this.riskLevel,
    required this.payload,
    required this.status,
    required this.decisionNote,
    required this.decidedBy,
    required this.decidedAt,
    required this.createdAt,
    required this.canDecide,
    required this.task,
  });

  final String id;
  final String taskId;
  final String? approverId;
  final String action;
  final String riskLevel;
  final Object? payload;
  final String status;
  final String? decisionNote;
  final String? decidedBy;
  final String? decidedAt;
  final String createdAt;
  final bool canDecide;
  final Map<String, dynamic> task;

  factory AdminAiApproval.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final taskId = json['task_id'];
    final approverId = json['approver_id'];
    final action = json['action'];
    final riskLevel = json['risk_level'];
    final status = json['status'];
    final decisionNote = json['decision_note'];
    final decidedBy = json['decided_by'];
    final decidedAt = json['decided_at'];
    final createdAt = json['created_at'];
    final canDecide = json['can_decide'];
    final task = json['task'];
    if (id is! String ||
        taskId is! String ||
        (approverId != null && approverId is! String) ||
        action is! String ||
        riskLevel is! String ||
        status is! String ||
        (decisionNote != null && decisionNote is! String) ||
        (decidedBy != null && decidedBy is! String) ||
        (decidedAt != null && decidedAt is! String) ||
        createdAt is! String ||
        canDecide is! bool ||
        task is! Map<String, dynamic>) {
      throw const FormatException('Format detail persetujuan AI tidak valid.');
    }
    return AdminAiApproval(
      id: id,
      taskId: taskId,
      approverId: approverId as String?,
      action: action,
      riskLevel: riskLevel,
      payload: json['payload'],
      status: status,
      decisionNote: decisionNote as String?,
      decidedBy: decidedBy as String?,
      decidedAt: decidedAt as String?,
      createdAt: createdAt,
      canDecide: canDecide,
      task: task,
    );
  }
}

class AdminAiApprovalsRepository {
  AdminAiApprovalsRepository({
    required this.backendApiUrl,
    required this.accessTokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final http.Client _client;

  Future<AdminAiApprovalsPage> fetch({
    String status = 'PENDING',
    int limit = 20,
    int offset = 0,
  }) async {
    final decoded = await _request(
      'GET',
      '/api/v1/admin/ai-approvals',
      query: {'status': status, 'limit': '$limit', 'offset': '$offset'},
    );
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Respons daftar persetujuan AI tidak valid.');
    }
    return AdminAiApprovalsPage.fromJson(decoded);
  }

  Future<Map<String, dynamic>> decide({
    required String approvalId,
    required String decision,
    String? decisionNote,
  }) async {
    final decoded = await _request(
      'POST',
      '/api/v1/admin/ai-approvals/$approvalId/decision',
      body: {'decision': decision, 'decision_note': decisionNote},
    );
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'Respons keputusan persetujuan AI tidak valid.',
      );
    }
    return decoded;
  }

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final token = accessTokenProvider();
    if (token == null || token.isEmpty) {
      throw const AdminAiApprovalsApiException('Sesi admin sudah berakhir.');
    }
    var uri = Uri.parse(backendApiUrl).resolve(path);
    if (query != null) uri = uri.replace(queryParameters: query);
    final headers = <String, String>{'Authorization': 'Bearer $token'};
    if (body != null) headers['Content-Type'] = 'application/json';
    final response = switch (method) {
      'GET' => await _client.get(uri, headers: headers),
      'POST' => await _client.post(
        uri,
        headers: headers,
        body: jsonEncode(body),
      ),
      _ => throw ArgumentError.value(method, 'method'),
    };
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Permintaan persetujuan AI gagal (${response.statusCode}).';
      try {
        final payload = jsonDecode(response.body);
        if (payload is Map<String, dynamic> && payload['detail'] is String) {
          message = payload['detail'] as String;
        }
      } on FormatException {
        // Keep the explicit HTTP status message for a non-JSON error body.
      }
      throw AdminAiApprovalsApiException(message);
    }
    return response.body.isEmpty ? null : jsonDecode(response.body);
  }
}
