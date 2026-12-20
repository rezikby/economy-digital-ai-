import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class SellerApplicationsApiException implements Exception {
  const SellerApplicationsApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SellerApplication {
  const SellerApplication({
    required this.id,
    required this.userId,
    required this.applicantName,
    required this.businessName,
    required this.businessCategory,
    required this.address,
    required this.status,
    required this.fields,
    this.phone,
    this.description,
    this.photoUrl,
    this.documentUrls = const [],
  });

  final String id;
  final String userId;
  final String applicantName;
  final String businessName;
  final String businessCategory;
  final String address;
  final String status;
  final Map<String, dynamic> fields;
  final String? phone;
  final String? description;
  final String? photoUrl;
  final List<String> documentUrls;

  factory SellerApplication.fromJson(Map<String, dynamic> json) {
    String requiredString(String key) {
      final value = json[key];
      if (value is! String) {
        throw FormatException('Field pengajuan "$key" tidak valid.');
      }
      return value;
    }

    String? optionalString(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! String) {
        throw FormatException('Field pengajuan "$key" tidak valid.');
      }
      return value;
    }

    List<String> optionalStringList(String key) {
      final value = json[key];
      if (value == null) return const [];
      if (value is! List<dynamic> || !value.every((item) => item is String)) {
        throw FormatException('Field pengajuan "$key" tidak valid.');
      }
      return value.cast<String>().toList(growable: false);
    }

    return SellerApplication(
      id: requiredString('id'),
      userId: requiredString('user_id'),
      applicantName: requiredString('applicant_name'),
      businessName: requiredString('business_name'),
      businessCategory: requiredString('business_category'),
      address: requiredString('address'),
      status: requiredString('status'),
      fields: Map<String, dynamic>.unmodifiable(json),
      phone: optionalString('phone'),
      description: optionalString('description'),
      photoUrl: optionalString('photo_url'),
      documentUrls: optionalStringList('document_urls'),
    );
  }
}

class SellerApplicationsPage {
  const SellerApplicationsPage({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
  });

  final List<SellerApplication> items;
  final int total;
  final int limit;
  final int offset;

  factory SellerApplicationsPage.fromJson(Map<String, dynamic> json) {
    final itemsValue = json['items'];
    final totalValue = json['total'];
    final limitValue = json['limit'];
    final offsetValue = json['offset'];
    if (itemsValue is! List<dynamic> ||
        totalValue is! num ||
        limitValue is! num ||
        offsetValue is! num) {
      throw const FormatException(
        'Format daftar pengajuan seller tidak valid.',
      );
    }
    return SellerApplicationsPage(
      items: itemsValue
          .map((item) {
            if (item is! Map<String, dynamic>) {
              throw const FormatException('Data pengajuan seller tidak valid.');
            }
            return SellerApplication.fromJson(item);
          })
          .toList(growable: false),
      total: totalValue.toInt(),
      limit: limitValue.toInt(),
      offset: offsetValue.toInt(),
    );
  }
}

class SellerApplicationsDeleteResult {
  const SellerApplicationsDeleteResult({
    required this.deletedIds,
    this.message,
  });

  final List<String> deletedIds;
  final String? message;
}

class SellerApplicationsRepository {
  SellerApplicationsRepository({
    required this.backendApiUrl,
    required this.accessTokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final http.Client _client;

  Future<SellerApplicationsPage> fetch({
    required int offset,
    int limit = 15,
  }) async {
    final accessToken = accessTokenProvider();
    if (accessToken == null || accessToken.isEmpty) {
      throw const SellerApplicationsApiException(
        'Sesi Super Admin tidak ditemukan.',
      );
    }

    final uri = Uri.parse(backendApiUrl)
        .resolve('/api/v1/admin/seller-applications')
        .replace(queryParameters: {'limit': '$limit', 'offset': '$offset'});
    late final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'Authorization': 'Bearer $accessToken'})
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const SellerApplicationsApiException(
        'Memuat pengajuan seller melewati batas waktu.',
      );
    } on http.ClientException {
      throw const SellerApplicationsApiException(
        'Backend tidak dapat dihubungi. Periksa server dan URL backend.',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SellerApplicationsApiException(
        'Sesi tidak valid atau akun tidak memiliki akses Super Admin.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SellerApplicationsApiException(
        _responseDetail(response.body) ??
            'Pengajuan seller gagal dimuat (HTTP ${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'Format daftar pengajuan seller tidak valid.',
      );
    }
    return SellerApplicationsPage.fromJson(decoded);
  }

  Future<void> review({
    required String applicationId,
    required String decision,
  }) async {
    final accessToken = accessTokenProvider();
    if (accessToken == null || accessToken.isEmpty) {
      throw const SellerApplicationsApiException(
        'Sesi Super Admin tidak ditemukan.',
      );
    }
    final uri = Uri.parse(
      backendApiUrl,
    ).resolve('/api/v1/admin/seller-applications/$applicationId/review');
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $accessToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'decision': decision}),
          )
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const SellerApplicationsApiException(
        'Memproses pengajuan seller melewati batas waktu.',
      );
    } on http.ClientException {
      throw const SellerApplicationsApiException(
        'Backend tidak dapat dihubungi. Periksa server dan URL backend.',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SellerApplicationsApiException(
        'Sesi tidak valid atau akun tidak memiliki akses Super Admin.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SellerApplicationsApiException(
        _responseDetail(response.body) ??
            'Pengajuan seller gagal diproses (HTTP ${response.statusCode}).',
      );
    }
  }

  Future<void> deleteOne(String applicationId) async {
    final accessToken = accessTokenProvider();
    if (accessToken == null || accessToken.isEmpty) {
      throw const SellerApplicationsApiException(
        'Sesi Super Admin tidak ditemukan.',
      );
    }

    final uri = Uri.parse(
      backendApiUrl,
    ).resolve('/api/v1/admin/seller-applications/$applicationId');
    late final http.Response response;
    try {
      response = await _client
          .delete(uri, headers: {'Authorization': 'Bearer $accessToken'})
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const SellerApplicationsApiException(
        'Menghapus pengajuan seller melewati batas waktu.',
      );
    } on http.ClientException {
      throw const SellerApplicationsApiException(
        'Backend tidak dapat dihubungi. Periksa server dan URL backend.',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SellerApplicationsApiException(
        'Sesi tidak valid atau akun tidak memiliki akses Super Admin.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SellerApplicationsApiException(
        _responseDetail(response.body) ??
            'Pengajuan seller gagal dihapus (HTTP ${response.statusCode}).',
      );
    }
  }

  Future<SellerApplicationsDeleteResult> deleteMany(
    List<String> applicationIds,
  ) async {
    final accessToken = accessTokenProvider();
    if (accessToken == null || accessToken.isEmpty) {
      throw const SellerApplicationsApiException(
        'Sesi Super Admin tidak ditemukan.',
      );
    }

    final uri = Uri.parse(
      backendApiUrl,
    ).resolve('/api/v1/admin/seller-applications/bulk-delete');
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $accessToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'application_ids': applicationIds}),
          )
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const SellerApplicationsApiException(
        'Menghapus pengajuan seller melewati batas waktu.',
      );
    } on http.ClientException {
      throw const SellerApplicationsApiException(
        'Backend tidak dapat dihubungi. Periksa server dan URL backend.',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const SellerApplicationsApiException(
        'Sesi tidak valid atau akun tidak memiliki akses Super Admin.',
      );
    }
    if (response.statusCode != 207 &&
        (response.statusCode < 200 || response.statusCode >= 300)) {
      throw SellerApplicationsApiException(
        _responseDetail(response.body) ??
            'Pengajuan seller gagal dihapus (HTTP ${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'Respons penghapusan pengajuan seller tidak valid.',
      );
    }
    final result = decoded['detail'] is Map<String, dynamic>
        ? decoded['detail'] as Map<String, dynamic>
        : decoded;
    final ids = result['deleted_ids'];
    if (ids is! List<dynamic> || !ids.every((id) => id is String)) {
      throw const FormatException(
        'Respons penghapusan pengajuan seller tidak valid.',
      );
    }
    return SellerApplicationsDeleteResult(
      deletedIds: ids.cast<String>(),
      message: result['message'] is String ? result['message'] as String : null,
    );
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
