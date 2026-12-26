import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class AdminComplaintsApiException implements Exception {
  const AdminComplaintsApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AdminComplaintsPage {
  const AdminComplaintsPage({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  final List<AdminComplaint> items;
  final int total;
  final int limit;
  final int offset;

  factory AdminComplaintsPage.fromJson(Map<String, dynamic> json) {
    final rows = json['items'];
    final total = json['total'];
    final limit = json['limit'];
    final offset = json['offset'];
    if (rows is! List<dynamic> ||
        !rows.every((row) => row is Map<String, dynamic>) ||
        total is! num ||
        limit is! num ||
        offset is! num) {
      throw const FormatException('Format daftar komplain tidak valid.');
    }
    return AdminComplaintsPage(
      items: rows
          .cast<Map<String, dynamic>>()
          .map(AdminComplaint.fromJson)
          .toList(),
      total: total.toInt(),
      limit: limit.toInt(),
      offset: offset.toInt(),
    );
  }
}

class AdminComplaint {
  const AdminComplaint({
    required this.data,
    required this.messages,
    required this.events,
    required this.attachments,
  });

  final Map<String, dynamic> data;
  final List<Map<String, dynamic>> messages;
  final List<Map<String, dynamic>> events;
  final List<Map<String, dynamic>> attachments;

  String get id => data['id'] as String;
  String get ticketNumber => data['ticket_number'] as String? ?? id;
  String get title => data['title'] as String? ?? 'Komplain tanpa judul';
  String get status => data['status'] as String? ?? 'OPEN';
  String get category => data['category'] as String? ?? 'OTHER';
  String get description => data['description'] as String? ?? '';
  String? get slaDueAt => data['sla_due_at'] as String?;
  String? get createdAt => data['created_at'] as String?;
  Map<String, dynamic>? get buyer => _readMap(data['buyer']);
  Map<String, dynamic>? get seller => _readMap(data['seller']);
  Map<String, dynamic>? get order => _readMap(data['order']);

  factory AdminComplaint.fromJson(
    Map<String, dynamic> json, {
    bool includeDetail = false,
  }) {
    if (json['id'] is! String || json['status'] is! String) {
      throw const FormatException('Format data komplain tidak valid.');
    }
    return AdminComplaint(
      data: json,
      messages: includeDetail
          ? _readRows(json['messages'], 'pesan komplain')
          : const [],
      events: includeDetail
          ? _readRows(json['events'], 'riwayat komplain')
          : const [],
      attachments: includeDetail
          ? _readRows(json['attachments'], 'lampiran komplain')
          : const [],
    );
  }

  static List<Map<String, dynamic>> _readRows(Object? value, String label) {
    if (value is! List<dynamic> ||
        !value.every((row) => row is Map<String, dynamic>)) {
      throw FormatException('Format $label tidak valid.');
    }
    return value.cast<Map<String, dynamic>>();
  }

  static Map<String, dynamic>? _readMap(Object? value) =>
      value is Map<String, dynamic> ? value : null;
}

class AdminComplaintsRepository {
  AdminComplaintsRepository({
    required this.backendApiUrl,
    required this.accessTokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final http.Client _client;

  Future<AdminComplaintsPage> fetch({
    String status = 'OPEN',
    String? search,
    int limit = 20,
    int offset = 0,
  }) async {
    final decoded = await _request(
      'GET',
      '/api/v1/admin/complaints',
      query: {
        'status': status,
        'limit': '$limit',
        'offset': '$offset',
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Respons daftar komplain tidak valid.');
    }
    return AdminComplaintsPage.fromJson(decoded);
  }

  Future<AdminComplaint> detail(String complaintId) async {
    final decoded = await _request(
      'GET',
      '/api/v1/admin/complaints/$complaintId',
    );
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Respons detail komplain tidak valid.');
    }
    return AdminComplaint.fromJson(decoded, includeDetail: true);
  }

  Future<Map<String, dynamic>> startReview(String complaintId) =>
      _post('/api/v1/admin/complaints/$complaintId/review');

  Future<Map<String, dynamic>> setStatus({
    required String complaintId,
    required String status,
    String? note,
  }) async {
    final decoded = await _request(
      'PATCH',
      '/api/v1/admin/complaints/$complaintId/status',
      body: {'status': status, 'note': note},
    );
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'Respons perubahan status komplain tidak valid.',
      );
    }
    return decoded;
  }

  Future<Map<String, dynamic>> addMessage({
    required String complaintId,
    required String body,
    required bool isInternal,
  }) => _post(
    '/api/v1/admin/complaints/$complaintId/messages',
    body: {'body': body, 'is_internal': isInternal},
  );

  Future<Map<String, dynamic>> decide({
    required String complaintId,
    required String resolutionType,
    required String note,
  }) => _post(
    '/api/v1/admin/complaints/$complaintId/decision',
    body: {'resolution_type': resolutionType, 'note': note},
  );

  Future<Map<String, dynamic>> close({
    required String complaintId,
    String? note,
  }) => _post(
    '/api/v1/admin/complaints/$complaintId/close',
    body: {'note': note},
  );

  Future<Uint8List> downloadAttachment({
    required String complaintId,
    required String attachmentId,
  }) async {
    final decoded = await _request(
      'GET',
      '/api/v1/admin/complaints/$complaintId/attachments/$attachmentId/signed-url',
    );
    if (decoded is! Map<String, dynamic> || decoded['url'] is! String) {
      throw const FormatException('Tautan bukti komplain tidak valid.');
    }
    final response = await _client.get(Uri.parse(decoded['url'] as String));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AdminComplaintsApiException(
        'Bukti komplain gagal diunduh (${response.statusCode}).',
      );
    }
    return response.bodyBytes;
  }

  Future<Map<String, dynamic>> _post(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final decoded = await _request('POST', path, body: body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Respons perubahan komplain tidak valid.');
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
      throw const AdminComplaintsApiException('Sesi admin sudah berakhir.');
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
      'PATCH' => await _client.patch(
        uri,
        headers: headers,
        body: jsonEncode(body),
      ),
      _ => throw ArgumentError.value(method, 'method'),
    };
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Permintaan komplain gagal (${response.statusCode}).';
      try {
        final payload = jsonDecode(response.body);
        if (payload is Map<String, dynamic> && payload['detail'] is String) {
          message = payload['detail'] as String;
        }
      } on FormatException {
        // Keep the explicit HTTP status message for a non-JSON error body.
      }
      throw AdminComplaintsApiException(message);
    }
    return response.body.isEmpty ? null : jsonDecode(response.body);
  }
}
