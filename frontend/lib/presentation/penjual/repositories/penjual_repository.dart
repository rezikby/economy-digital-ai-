import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/penjual_models.dart';

class PenjualApiException implements Exception {
  const PenjualApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class PenjualRepository {
  PenjualRepository({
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

  String? _resolveAccessToken() {
    if (_accessTokenProvider != null) {
      return _accessTokenProvider();
    }
    return Supabase.instance.client.auth.currentSession?.accessToken;
  }

  Future<List<SellerProduct>> fetchProducts({String? search}) async {
    final uri = Uri.parse(_backendApiUrl)
        .resolve('/api/v1/penjual/products')
        .replace(
          queryParameters: {
            if (search != null && search.trim().isNotEmpty)
              'search': search.trim(),
          },
        );
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Daftar produk gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! List<dynamic>) {
      throw const FormatException('Format daftar produk tidak valid.');
    }
    return decoded
        .map((item) => SellerProduct.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<SellerProduct> createProduct({
    required String name,
    required int price,
    required int stock,
    String? description,
    String? category,
    String? location, String? unit, int? minPrice, String? quality, String? distributionArea,
    String? imageUrl,
    bool isActive = true,
  }) async {
    final uri = Uri.parse(_backendApiUrl).resolve('/api/v1/penjual/products');
    final response = await _send(
      'POST',
      uri,
      body: {
        'name': name.trim(),
        'description': _nullableTrim(description),
        'price': price,
        'stock': stock,
        'category': _nullableTrim(category),
        'location': _nullableTrim(location), if (_nullableTrim(unit) != null) 'unit': unit!.trim(), if (minPrice != null) 'min_price': minPrice, if (_nullableTrim(quality) != null) 'quality': quality!.trim(), if (_nullableTrim(distributionArea) != null) 'distribution_area': distributionArea!.trim(),
        'image_url': _nullableTrim(imageUrl),
        'is_active': isActive,
      },
    );
    _throwForFailure(response, 'Produk gagal ditambahkan');
    return SellerProduct.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<SellerProduct> updateProduct({
    required String productId,
    String? name,
    String? description,
    int? price,
    int? stock,
    String? category,
    String? location, String? unit, int? minPrice, String? quality, String? distributionArea,
    String? imageUrl,
    bool? isActive,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/penjual/products/$productId');
    final payload = <String, Object?>{};
    if (name != null) payload['name'] = name.trim();
    if (description != null) payload['description'] = _nullableTrim(description);
    if (price != null) payload['price'] = price;
    if (stock != null) payload['stock'] = stock;
    if (category != null) payload['category'] = _nullableTrim(category);
    if (location != null) payload['location'] = _nullableTrim(location); if (unit != null && unit.trim().isNotEmpty) payload['unit'] = unit.trim(); if (minPrice != null) payload['min_price'] = minPrice; if (quality != null) payload['quality'] = _nullableTrim(quality); if (distributionArea != null) payload['distribution_area'] = _nullableTrim(distributionArea);
    if (imageUrl != null) payload['image_url'] = imageUrl;
    if (isActive != null) payload['is_active'] = isActive;

    final response = await _send('PATCH', uri, body: payload);
    _throwForFailure(response, 'Produk gagal diperbarui');
    return SellerProduct.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<void> deleteProduct(String productId) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/penjual/products/$productId');
    final response = await _send('DELETE', uri);
    _throwForFailure(response, 'Produk gagal dihapus');
  }

  Future<List<SellerOrder>> fetchOrders({
    String status = 'all',
    String? search,
  }) async {
    final uri = Uri.parse(_backendApiUrl)
        .resolve('/api/v1/penjual/orders')
        .replace(
          queryParameters: {
            'status': status,
            if (search != null && search.trim().isNotEmpty)
              'search': search.trim(),
          },
        );
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Daftar pesanan gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! List<dynamic>) {
      throw const FormatException('Format daftar pesanan tidak valid.');
    }
    return decoded
        .map((item) => SellerOrder.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<SellerOrder> updateOrderStatus({
    required String orderId,
    required String status,
    String? courier,
    String? trackingNumber,
    String? cancelReason,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/penjual/orders/$orderId/status');
    final response = await _send(
      'PATCH',
      uri,
      body: {
        'status': status,
        if (_nullableTrim(courier) != null) 'courier': courier!.trim(),
        if (_nullableTrim(trackingNumber) != null)
          'tracking_number': trackingNumber!.trim(),
        if (_nullableTrim(cancelReason) != null)
          'cancel_reason': cancelReason!.trim(),
      },
    );
    _throwForFailure(response, 'Status pesanan gagal diperbarui');
    return SellerOrder.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<SellerOffersBundle> fetchOffers({String status = 'all'}) async {
    final uri = Uri.parse(_backendApiUrl)
        .resolve('/api/v1/penjual/offers')
        .replace(queryParameters: {'status': status});
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Penawaran aktif gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format penawaran aktif tidak valid.');
    }
    return SellerOffersBundle.fromJson(decoded);
  }

  Future<SellerOffer> createOffer({
    required String requestId,
    required int offeredPrice,
    required int offeredQuantity,
    String? productId,
    String message = '',
    int validMinutes = 5,
  }) async {
    final uri = Uri.parse(_backendApiUrl).resolve('/api/v1/penjual/offers');
    final response = await _send(
      'POST',
      uri,
      body: {
        'request_id': requestId,
        'product_id': productId,
        'offered_price': offeredPrice,
        'offered_quantity': offeredQuantity,
        'message': message.trim(),
        'valid_minutes': validMinutes,
      },
    );
    _throwForFailure(response, 'Penawaran gagal dikirim');
    return SellerOffer.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<SellerOffer> updateOffer({
    required String offerId,
    int? offeredPrice,
    int? offeredQuantity,
    String? message,
    String? status,
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/penjual/offers/$offerId');
    final payload = <String, Object?>{};
    if (offeredPrice != null) payload['offered_price'] = offeredPrice;
    if (offeredQuantity != null) payload['offered_quantity'] = offeredQuantity;
    if (message != null) payload['message'] = message.trim();
    if (status != null) payload['status'] = status;

    final response = await _send('PATCH', uri, body: payload);
    _throwForFailure(response, 'Penawaran gagal diperbarui');
    return SellerOffer.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<SellerStoreStats> fetchStatistics({int days = 30}) async {
    final uri = Uri.parse(_backendApiUrl)
        .resolve('/api/v1/penjual/statistics')
        .replace(queryParameters: {'days': '$days'});
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Statistik toko gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format statistik toko tidak valid.');
    }
    return SellerStoreStats.fromJson(decoded);
  }

  Future<Map<String, dynamic>> fetchBankAccount() async {
    final uri = Uri.parse(_backendApiUrl).resolve('/api/v1/penjual/bank-account');
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Data rekening gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format data rekening tidak valid.');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> saveBankAccount({
    required String bankName,
    required String accountNumber,
    required String accountHolder,
  }) async {
    final uri = Uri.parse(_backendApiUrl).resolve('/api/v1/penjual/bank-account');
    final response = await _send(
      'PUT',
      uri,
      body: {
        'bank_name': bankName.trim(),
        'account_number': accountNumber.trim(),
        'account_holder': accountHolder.trim(),
      },
    );
    _throwForFailure(response, 'Rekening pembayaran gagal disimpan');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format data rekening tidak valid.');
    }
    return decoded;
  }

  Future<List<SellerAuditLog>> fetchAuditLogs({int limit = 20}) async {
    final uri = Uri.parse(_backendApiUrl)
        .resolve('/api/v1/penjual/audit-logs')
        .replace(queryParameters: {'limit': '$limit'});
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Riwayat aktivitas toko gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! List<dynamic>) {
      throw const FormatException('Format audit log tidak valid.');
    }
    return decoded
        .map((item) => SellerAuditLog.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<String> uploadProductImage({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
  }) async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) {
      throw const PenjualApiException(
        'Sesi penjual tidak ditemukan. Silakan login ulang.',
        statusCode: 401,
      );
    }
    final extension = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : 'jpg';
    final path = '$userId/${DateTime.now().millisecondsSinceEpoch}.$extension';
    try {
      await client.storage
          .from('product-images')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType),
          );
    } on StorageException catch (error) {
      throw PenjualApiException('Foto gagal diunggah: ${error.message}');
    }
    return client.storage.from('product-images').getPublicUrl(path);
  }

  String? _nullableTrim(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<http.Response> _send(
    String method,
    Uri uri, {
    Map<String, Object?>? body,
  }) async {
    final accessToken = _resolveAccessToken();
    if (accessToken == null || accessToken.isEmpty) {
      throw const PenjualApiException(
        'Sesi penjual tidak ditemukan. Silakan login ulang.',
        statusCode: 401,
      );
    }

    try {
      final request = http.Request(method, uri)
        ..headers.addAll({
          'Authorization': 'Bearer $accessToken',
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
      throw const PenjualApiException(
        'Permintaan ke server melewati batas waktu.',
      );
    } on http.ClientException {
      throw const PenjualApiException(
        'Backend tidak dapat dihubungi. Periksa koneksi dan server.',
      );
    }
  }

  void _throwForFailure(http.Response response, String fallbackMessage) {
    if (response.statusCode == 401) {
      throw const PenjualApiException(
        'Sesi berakhir atau tidak valid. Silakan login ulang.',
        statusCode: 401,
      );
    }
    if (response.statusCode == 403) {
      throw PenjualApiException(
        _responseDetail(response.body) ??
            'Akun Anda tidak memiliki akses penjual aktif.',
        statusCode: 403,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw PenjualApiException(
        _responseDetail(response.body) ??
            '$fallbackMessage (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
  }

  String? _responseDetail(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (detail is String && detail.isNotEmpty) return detail;
        if (detail is List<dynamic> && detail.isNotEmpty) {
          final first = detail.first;
          if (first is Map<String, dynamic> && first['msg'] is String) {
            return first['msg'] as String;
          }
        }
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}
