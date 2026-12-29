import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

class PembeliApiException implements Exception {
  const PembeliApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class BuyerIncomingOffer {
  const BuyerIncomingOffer({
    required this.id,
    required this.requestId,
    required this.sellerId,
    required this.offeredPrice,
    required this.offeredQuantity,
    required this.message,
    required this.status,
    this.productId,
    this.requestProductName,
    this.requestLocation,
    this.requestBudget,
    this.expiresAt,
    this.createdAt,
  });

  final String id;
  final String requestId;
  final String sellerId;
  final String? productId;
  final int offeredPrice;
  final int offeredQuantity;
  final String message;
  final String status;
  final String? requestProductName;
  final String? requestLocation;
  final int? requestBudget;
  final DateTime? expiresAt;
  final DateTime? createdAt;

  bool get isPending => status.toUpperCase() == 'PENDING';

  Duration remainingTime(DateTime now) {
    if (expiresAt == null) return Duration.zero;
    final diff = expiresAt!.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  bool isExpiredAt(DateTime now) {
    if (status.toUpperCase() == 'EXPIRED') return true;
    if (expiresAt == null) return false;
    return !expiresAt!.isAfter(now);
  }

  factory BuyerIncomingOffer.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(Object? raw) {
      if (raw is! String || raw.isEmpty) return null;
      return DateTime.tryParse(raw)?.toLocal();
    }

    int parseInt(Object? raw, [int fallback = 0]) {
      if (raw is num) return raw.toInt();
      if (raw is String) return num.tryParse(raw)?.toInt() ?? fallback;
      return fallback;
    }

    return BuyerIncomingOffer(
      id: '${json['id'] ?? ''}',
      requestId: '${json['request_id'] ?? ''}',
      sellerId: '${json['seller_id'] ?? ''}',
      productId: json['product_id'] == null ? null : '${json['product_id']}',
      offeredPrice: parseInt(json['offered_price']),
      offeredQuantity: parseInt(json['offered_quantity'], 1),
      message: '${json['message'] ?? ''}',
      status: '${json['status'] ?? 'PENDING'}'.toUpperCase(),
      requestProductName: json['request_product_name']?.toString(),
      requestLocation: json['request_location']?.toString(),
      requestBudget: json['request_budget'] == null
          ? null
          : parseInt(json['request_budget']),
      expiresAt: parseDate(json['expires_at']),
      createdAt: parseDate(json['created_at']),
    );
  }
}

class BuyerOrderItem {
  const BuyerOrderItem({
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.subtotal,
    this.productId,
    this.imageUrl,
  });

  final String productName;
  final int quantity;
  final int unitPrice;
  final int subtotal;
  final String? productId;
  final String? imageUrl;

  factory BuyerOrderItem.fromJson(Map<String, dynamic> json) {
    int parseInt(Object? raw, [int fallback = 0]) {
      if (raw is num) return raw.toInt();
      if (raw is String) return num.tryParse(raw)?.toInt() ?? fallback;
      return fallback;
    }

    final qty = parseInt(json['quantity'], 1);
    final unit = parseInt(json['unit_price']);
    final img = (json['image_url'] ?? '').toString().trim();
    final pid = (json['product_id'] ?? '').toString().trim();
    return BuyerOrderItem(
      productName: '${json['product_name'] ?? 'Produk'}',
      quantity: qty,
      unitPrice: unit,
      subtotal: parseInt(json['subtotal'], unit * qty),
      productId: pid.isEmpty ? null : pid,
      imageUrl: img.isEmpty ? null : img,
    );
  }
}

class BuyerOrder {
  const BuyerOrder({
    required this.id,
    required this.status,
    required this.total,
    required this.items,
    this.rawStatus = '',
    this.shippingAddress,
    this.shippingLatitude,
    this.shippingLongitude,
    this.shippingLocationUpdatedAt,
    this.notes,
    this.courier,
    this.trackingNumber,
    this.cancelReason,
    this.createdAt,
  });

  final String id;
  final String status;
  final String rawStatus;
  final int total;
  final List<BuyerOrderItem> items;

  bool get isPaid => rawStatus.toUpperCase() == 'PAID';
  final String? shippingAddress;
  final double? shippingLatitude;
  final double? shippingLongitude;
  final DateTime? shippingLocationUpdatedAt;
  final String? notes;
  final String? courier;
  final String? trackingNumber;
  final String? cancelReason;
  final DateTime? createdAt;

  factory BuyerOrder.fromJson(Map<String, dynamic> json) {
    int parseInt(Object? raw, [int fallback = 0]) {
      if (raw is num) return raw.toInt();
      if (raw is String) return num.tryParse(raw)?.toInt() ?? fallback;
      return fallback;
    }

    double? parseDouble(Object? raw) {
      if (raw is num) return raw.toDouble();
      if (raw is String) return double.tryParse(raw);
      return null;
    }

    final rawItems = json['items'];
    final items = rawItems is List<dynamic>
        ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(BuyerOrderItem.fromJson)
              .toList(growable: false)
        : const <BuyerOrderItem>[];

    return BuyerOrder(
      id: '${json['id'] ?? ''}',
      status: '${json['status'] ?? 'pending'}'.toLowerCase(),
      rawStatus: '${json['raw_status'] ?? ''}'.toUpperCase(),
      total: parseInt(json['total'] ?? json['total_amount']),
      items: items,
      shippingAddress: json['shipping_address']?.toString(),
      shippingLatitude: parseDouble(json['shipping_latitude']),
      shippingLongitude: parseDouble(json['shipping_longitude']),
      shippingLocationUpdatedAt: json['shipping_location_updated_at'] is String
          ? DateTime.tryParse(
              json['shipping_location_updated_at'] as String,
            )?.toLocal()
          : null,
      notes: json['notes']?.toString(),
      courier: json['courier']?.toString(),
      trackingNumber: json['tracking_number']?.toString(),
      cancelReason: json['cancel_reason']?.toString(),
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)?.toLocal()
          : null,
    );
  }
}

class PembeliRepository {
  PembeliRepository({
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

  Future<List<BuyerIncomingOffer>> fetchOffers({String status = 'all'}) async {
    final uri = Uri.parse(_backendApiUrl)
        .resolve('/api/v1/pembeli/offers')
        .replace(queryParameters: {'status': status});
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Penawaran masuk gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! List<dynamic>) {
      throw const FormatException('Format daftar penawaran tidak valid.');
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(BuyerIncomingOffer.fromJson)
        .toList(growable: false);
  }

  Future<void> acceptOffer({
    required String offerId,
    required String shippingAddress,
    double? shippingLatitude,
    double? shippingLongitude,
    DateTime? shippingLocationUpdatedAt,
    String notes = '',
  }) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/offers/$offerId/accept');
    final response = await _send(
      'POST',
      uri,
      body: {
        'shipping_address': shippingAddress.trim(),
        if (shippingLatitude != null && shippingLongitude != null) ...{
          'shipping_latitude': shippingLatitude,
          'shipping_longitude': shippingLongitude,
          if (shippingLocationUpdatedAt != null)
            'shipping_location_updated_at': shippingLocationUpdatedAt
                .toUtc()
                .toIso8601String(),
        },
        'notes': notes.trim(),
      },
    );
    _throwForFailure(response, 'Penawaran gagal diterima');
  }

  Future<void> rejectOffer(String offerId) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/offers/$offerId/reject');
    final response = await _send('POST', uri);
    _throwForFailure(response, 'Penawaran gagal ditolak');
  }

  Future<Map<String, dynamic>> fetchSellerBankAccount(String sellerId) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/sellers/$sellerId/bank-account');
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Info rekening penjual gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format rekening penjual tidak valid.');
    }
    return decoded;
  }

  Future<void> createDirectOrder({
    required String productId,
    required int quantity,
    required String shippingAddress,
    double? shippingLatitude,
    double? shippingLongitude,
    DateTime? shippingLocationUpdatedAt,
    String phone = '',
    String notes = '',
  }) async {
    final uri = Uri.parse(_backendApiUrl).resolve('/api/v1/pembeli/orders');
    final response = await _send(
      'POST',
      uri,
      body: {
        'product_id': productId,
        'quantity': quantity,
        'shipping_address': shippingAddress.trim(),
        if (shippingLatitude != null && shippingLongitude != null) ...{
          'shipping_latitude': shippingLatitude,
          'shipping_longitude': shippingLongitude,
          if (shippingLocationUpdatedAt != null)
            'shipping_location_updated_at': shippingLocationUpdatedAt
                .toUtc()
                .toIso8601String(),
        },
        'phone': phone.trim(),
        'notes': notes.trim(),
      },
    );
    _throwForFailure(response, 'Pesanan gagal dibuat');
  }

  Future<List<BuyerOrder>> fetchOrders({String status = 'all'}) async {
    final uri = Uri.parse(_backendApiUrl)
        .resolve('/api/v1/pembeli/orders')
        .replace(queryParameters: {'status': status});
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Daftar pesanan gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! List<dynamic>) {
      throw const FormatException('Format daftar pesanan tidak valid.');
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(BuyerOrder.fromJson)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> fetchOrderPaymentInfo(String orderId) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/orders/$orderId/payment-info');
    final response = await _send('GET', uri);
    _throwForFailure(response, 'Info rekening pembayaran gagal dimuat');
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format info pembayaran tidak valid.');
    }
    return decoded;
  }

  Future<String> uploadPaymentProof({
    required String orderId,
    required Uint8List bytes,
    required String fileName,
    required String contentType,
  }) async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) {
      throw const PembeliApiException(
        'Sesi login tidak ditemukan. Silakan login ulang.',
        statusCode: 401,
      );
    }
    final extension = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : 'jpg';
    final path =
        '$userId/payment_proof_${orderId}_${DateTime.now().millisecondsSinceEpoch}.$extension';
    try {
      await client.storage
          .from('product-images')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType),
          );
    } on StorageException catch (error) {
      throw PembeliApiException('Bukti pembayaran gagal diunggah: ${error.message}');
    }
    return client.storage.from('product-images').getPublicUrl(path);
  }

  Future<void> payOrder(String orderId, {String proofUrl = ''}) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/orders/$orderId/pay');
    final response = await _send(
      'POST',
      uri,
      body: {
        if (proofUrl.trim().isNotEmpty) 'proof_url': proofUrl.trim(),
      },
    );
    _throwForFailure(response, 'Pembayaran gagal diproses');
  }

  Future<void> confirmOrder(String orderId) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/orders/$orderId/confirm');
    final response = await _send('POST', uri);
    _throwForFailure(response, 'Konfirmasi penerimaan gagal');
  }

  Future<void> cancelOrder(String orderId, {String reason = ''}) async {
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/pembeli/orders/$orderId/cancel');
    final response = await _send(
      'POST',
      uri,
      body: {'reason': reason.trim()},
    );
    _throwForFailure(response, 'Pesanan gagal dibatalkan');
  }

  Future<http.Response> _send(
    String method,
    Uri uri, {
    Map<String, Object?>? body,
  }) async {
    final accessToken = _resolveAccessToken();
    if (accessToken == null || accessToken.isEmpty) {
      throw const PembeliApiException(
        'Sesi login tidak ditemukan. Silakan login ulang.',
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
      throw const PembeliApiException(
        'Permintaan ke server melewati batas waktu.',
      );
    } on http.ClientException {
      throw const PembeliApiException(
        'Backend tidak dapat dihubungi. Periksa koneksi dan server.',
      );
    }
  }

  void _throwForFailure(http.Response response, String fallbackMessage) {
    if (response.statusCode == 401) {
      throw const PembeliApiException(
        'Sesi berakhir atau tidak valid. Silakan login ulang.',
        statusCode: 401,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw PembeliApiException(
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
