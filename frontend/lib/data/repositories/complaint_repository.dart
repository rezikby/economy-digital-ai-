import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/complaint_models.dart';

class ComplaintApiException implements Exception {
  const ComplaintApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ComplaintRepository {
  ComplaintRepository({
    String backendApiUrl = _defaultBackendUrl,
    String? Function()? accessTokenProvider,
    http.Client? client,
  }) : _backendApiUrl = backendApiUrl,
       _accessTokenProvider = accessTokenProvider,
       _client = client ?? http.Client();

  static const _defaultBackendUrl = String.fromEnvironment(
    'BACKEND_API_URL',
    defaultValue: 'https://nusaniaga-api.vercel.app',
  );

  final String _backendApiUrl;
  final String? Function()? _accessTokenProvider;
  final http.Client _client;

  String? _resolveToken() {
    if (_accessTokenProvider != null) {
      return _accessTokenProvider();
    }
    try {
      return Supabase.instance.client.auth.currentSession?.accessToken;
    } catch (_) {
      return null;
    }
  }

  // ===========================================================================
  // PEMBELI
  // ===========================================================================
  Future<List<ComplaintItem>> fetchBuyerComplaints({
    String? status,
    String? orderId,
  }) async {
    final uri = Uri.parse(_backendApiUrl)
        .resolve('/api/v1/pembeli/complaints')
        .replace(
          queryParameters: {
            if (status != null && status.isNotEmpty && status != 'ALL')
              'status': status,
            if (orderId != null && orderId.isNotEmpty) 'order_id': orderId,
          },
        );
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Daftar komplain gagal dimuat');
    return _decodeList(response.body);
  }

  Future<ComplaintItem> createBuyerComplaint({
    required String orderId,
    required String category,
    required String title,
    required String description,
  }) async {
    final uri = Uri.parse(_backendApiUrl).resolve('/api/v1/pembeli/complaints');
    final response = await _send(
      'POST',
      uri,
      body: {
        'order_id': orderId,
        'category': category,
        'title': title.trim(),
        'description': description.trim(),
      },
    );
    _throwForFailure(response, 'Komplain gagal diajukan');
    return ComplaintItem.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintDetail> fetchBuyerComplaintDetail(String complaintId) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/complaints/$complaintId');
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Detail komplain gagal dimuat');
    return ComplaintDetail.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintMessage> replyAsBuyer({
    required String complaintId,
    required String body,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/complaints/$complaintId/messages');
    final response = await _send('POST', uri, body: {'body': body.trim()});
    _throwForFailure(response, 'Balasan komplain gagal dikirim');
    return ComplaintMessage.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintAttachment> uploadBuyerAttachment({
    required String complaintId,
    required Uint8List bytes,
    required String fileName,
    required String contentType,
  }) => _uploadAttachment(
    path: '/api/v1/pembeli/complaints/$complaintId/attachments',
    bytes: bytes,
    fileName: fileName,
    contentType: contentType,
  );

  Future<ComplaintItem> respondToProposal({
    required String complaintId,
    required String action,
    String note = '',
    bool escalateToAdmin = false,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/complaints/$complaintId/proposal-response');
    final response = await _send(
      'POST',
      uri,
      body: {
        'action': action,
        'note': note.trim(),
        'escalate_to_admin': escalateToAdmin,
      },
    );
    _throwForFailure(response, 'Respons proposal gagal dikirim');
    return ComplaintItem.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintItem> escalateComplaint({
    required String complaintId,
    required String reason,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/complaints/$complaintId/escalate');
    final response = await _send('POST', uri, body: {'reason': reason.trim()});
    _throwForFailure(response, 'Eskalasi komplain gagal dikirim');
    return ComplaintItem.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  // ===========================================================================
  // PENJUAL
  // ===========================================================================
  Future<List<ComplaintItem>> fetchSellerComplaints({String? status}) async {
    final uri = Uri.parse(_backendApiUrl)
        .resolve('/api/v1/penjual/complaints')
        .replace(
          queryParameters: {
            if (status != null && status.isNotEmpty && status != 'ALL')
              'status': status,
          },
        );
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Daftar komplain toko gagal dimuat');
    return _decodeList(response.body);
  }

  Future<ComplaintDetail> fetchSellerComplaintDetail(String complaintId) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/penjual/complaints/$complaintId');
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Detail komplain gagal dimuat');
    return ComplaintDetail.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintMessage> replyAsSeller({
    required String complaintId,
    required String body,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/penjual/complaints/$complaintId/messages');
    final response = await _send('POST', uri, body: {'body': body.trim()});
    _throwForFailure(response, 'Balasan komplain gagal dikirim');
    return ComplaintMessage.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintAttachment> uploadSellerAttachment({
    required String complaintId,
    required Uint8List bytes,
    required String fileName,
    required String contentType,
  }) => _uploadAttachment(
    path: '/api/v1/penjual/complaints/$complaintId/attachments',
    bytes: bytes,
    fileName: fileName,
    contentType: contentType,
  );

  Future<ComplaintItem> proposeResolution({
    required String complaintId,
    required String resolutionType,
    required String note,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/penjual/complaints/$complaintId/propose-resolution');
    final response = await _send(
      'POST',
      uri,
      body: {'resolution_type': resolutionType, 'note': note.trim()},
    );
    _throwForFailure(response, 'Proposal penyelesaian gagal dikirim');
    return ComplaintItem.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  // ===========================================================================
  // SUPERADMIN
  // ===========================================================================
  Future<AdminComplaintsPage> fetchAdminComplaints({
    String? status,
    String? category,
    String? search,
    int limit = 20,
    int offset = 0,
  }) async {
    final uri = Uri.parse(_backendApiUrl)
        .resolve('/api/v1/admin/complaints')
        .replace(
          queryParameters: {
            'limit': '$limit',
            'offset': '$offset',
            if (status != null && status.isNotEmpty && status != 'ALL')
              'status': status,
            if (category != null && category.isNotEmpty && category != 'ALL')
              'category': category,
            if (search != null && search.trim().isNotEmpty)
              'search': search.trim(),
          },
        );
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Daftar komplain superadmin gagal dimuat');
    return AdminComplaintsPage.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintDetail> fetchAdminComplaintDetail(String complaintId) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/admin/complaints/$complaintId');
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Detail komplain gagal dimuat');
    return ComplaintDetail.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintMessage> replyAsAdmin({
    required String complaintId,
    required String body,
    bool isInternal = false,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/admin/complaints/$complaintId/messages');
    final response = await _send(
      'POST',
      uri,
      body: {'body': body.trim(), 'is_internal': isInternal},
    );
    _throwForFailure(response, 'Pesan admin gagal dikirim');
    return ComplaintMessage.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintAttachment> uploadAdminAttachment({
    required String complaintId,
    required Uint8List bytes,
    required String fileName,
    required String contentType,
  }) => _uploadAttachment(
    path: '/api/v1/admin/complaints/$complaintId/attachments',
    bytes: bytes,
    fileName: fileName,
    contentType: contentType,
  );

  Future<ComplaintItem> updateComplaintStatus({
    required String complaintId,
    required String status,
    String note = '',
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/admin/complaints/$complaintId/status');
    final response = await _send(
      'PATCH',
      uri,
      body: {'status': status, 'note': note.trim()},
    );
    _throwForFailure(response, 'Status komplain gagal diperbarui');
    return ComplaintItem.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintItem> submitAdminDecision({
    required String complaintId,
    required String decisionStatus,
    required String resolutionType,
    required String decisionNote,
    bool closeImmediately = false,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/admin/complaints/$complaintId/decision');
    final response = await _send(
      'POST',
      uri,
      body: {
        'decision_status': decisionStatus,
        'resolution_type': resolutionType,
        'decision_note': decisionNote.trim(),
        'close_immediately': closeImmediately,
      },
    );
    _throwForFailure(response, 'Keputusan komplain gagal disimpan');
    return ComplaintItem.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintItem> closeComplaint({
    required String complaintId,
    String note = '',
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/admin/complaints/$complaintId/close');
    final response = await _send('POST', uri, body: {'note': note.trim()});
    _throwForFailure(response, 'Komplain gagal ditutup');
    return ComplaintItem.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintItem> reopenComplaint({
    required String complaintId,
    required String note,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/admin/complaints/$complaintId/reopen');
    final response = await _send('POST', uri, body: {'note': note.trim()});
    _throwForFailure(response, 'Komplain gagal dibuka kembali');
    return ComplaintItem.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<ComplaintAttachment> moderateAttachment({
    required String complaintId,
    required String attachmentId,
    required String moderationStatus,
    String note = '',
  }) async {
    final uri = Uri.parse(_backendApiUrl).resolve(
      '/api/v1/admin/complaints/$complaintId/attachments/$attachmentId/moderate',
    );
    final response = await _send(
      'PATCH',
      uri,
      body: {'moderation_status': moderationStatus, 'note': note.trim()},
    );
    _throwForFailure(response, 'Moderasi lampiran gagal');
    return ComplaintAttachment.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  // ===========================================================================
  // HELPERS
  // ===========================================================================
  List<ComplaintItem> _decodeList(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! List<dynamic>) {
      throw const FormatException('Format daftar komplain tidak valid.');
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(ComplaintItem.fromJson)
        .toList(growable: false);
  }

  Future<ComplaintAttachment> _uploadAttachment({
    required String path,
    required Uint8List bytes,
    required String fileName,
    required String contentType,
  }) async {
    final token = _resolveToken();
    if (token == null || token.isEmpty) {
      throw const ComplaintApiException(
        'Sesi login tidak ditemukan. Silakan login ulang.',
        statusCode: 401,
      );
    }

    final uri = Uri.parse(_backendApiUrl).resolve(path);
    final request = http.MultipartRequest('POST', uri)
      ..headers['Authorization'] = 'Bearer $token'
      ..files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: fileName),
      );

    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 25));
      final response = await http.Response.fromStream(streamed);
      _throwForFailure(response, 'Unggah lampiran gagal');
      return ComplaintAttachment.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    } on TimeoutException {
      throw const ComplaintApiException(
        'Unggah lampiran melewati batas waktu.',
      );
    } on http.ClientException {
      throw const ComplaintApiException(
        'Backend tidak dapat dihubungi. Periksa koneksi dan server.',
      );
    }
  }

  Future<http.Response> _send(
    String method,
    Uri uri, {
    Map<String, Object?>? body,
  }) async {
    final token = _resolveToken();
    if (token == null || token.isEmpty) {
      throw const ComplaintApiException(
        'Sesi login tidak ditemukan. Silakan login ulang.',
        statusCode: 401,
      );
    }

    try {
      final request = http.Request(method, uri)
        ..headers.addAll({
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        });
      if (body != null) {
        request.body = jsonEncode(body);
      }
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      return await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const ComplaintApiException(
        'Permintaan ke server melewati batas waktu.',
      );
    } on http.ClientException {
      throw const ComplaintApiException(
        'Backend tidak dapat dihubungi. Periksa koneksi dan server.',
      );
    }
  }

  Future<Map<String, dynamic>> createReshipOrder(String complaintId) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/penjual/complaints/$complaintId/reship-order');
    final response = await _send('POST', uri);
    _throwForFailure(response, 'Gagal membuat pesanan pengiriman ulang');
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    return const {'ok': true};
  }

  Future<Map<String, dynamic>> fetchRefundInfo(String complaintId) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/complaints/$complaintId/refund');
    final response = await _send('GET', uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return const {};
    }
    final decoded = jsonDecode(response.body);
    return decoded is Map<String, dynamic> ? decoded : const {};
  }

  Future<Map<String, dynamic>> submitBuyerRefundAccount({
    required String complaintId,
    required String bankName,
    required String accountNumber,
    required String accountHolder,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/complaints/$complaintId/refund-account');
    final response = await _send(
      'POST',
      uri,
      body: {
        'bank_name': bankName.trim(),
        'account_number': accountNumber.trim(),
        'account_holder': accountHolder.trim(),
      },
    );
    _throwForFailure(response, 'Gagal menyimpan rekening refund');
    final decoded = jsonDecode(response.body);
    return decoded is Map<String, dynamic> ? decoded : const {};
  }

  Future<Map<String, dynamic>> submitSellerRefundProof({
    required String complaintId,
    required int amount,
    required String proofUrl,
    String note = '',
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/penjual/complaints/$complaintId/refund-proof');
    final response = await _send(
      'POST',
      uri,
      body: {
        'amount': amount,
        'proof_url': proofUrl.trim(),
        'note': note.trim(),
      },
    );
    _throwForFailure(response, 'Gagal mengirim bukti transfer refund');
    final decoded = jsonDecode(response.body);
    return decoded is Map<String, dynamic> ? decoded : const {};
  }

  void _throwForFailure(http.Response response, String fallbackMessage) {
    if (response.statusCode == 401) {
      throw const ComplaintApiException(
        'Sesi berakhir atau tidak valid. Silakan login ulang.',
        statusCode: 401,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ComplaintApiException(
        _responseDetail(response.body) ??
            '$fallbackMessage (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
  }

  String? _responseDetail(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['detail'] is String) {
        return decoded['detail'] as String;
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}
