import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class DashboardApiException implements Exception {
  const DashboardApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DashboardRepository {
  DashboardRepository({
    required this.backendApiUrl,
    required this.accessTokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final http.Client _client;

  Future<AdminDashboardData> fetch() async {
    final accessToken = accessTokenProvider();
    if (accessToken == null || accessToken.isEmpty) {
      throw const DashboardApiException('Sesi admin tidak ditemukan.');
    }

    final uri = Uri.parse(backendApiUrl).resolve('/api/v1/admin/dashboard');
    late final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'Authorization': 'Bearer $accessToken'})
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const DashboardApiException(
        'Memuat dashboard melewati batas waktu.',
      );
    } on http.ClientException {
      throw const DashboardApiException(
        'Backend tidak dapat dihubungi. Periksa server dan URL backend.',
      );
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw DashboardApiException(
        _responseDetail(response.body) ??
            'Sesi tidak valid atau akun tidak memiliki akses Super Admin.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DashboardApiException(
        _responseDetail(response.body) ??
            'Dashboard gagal dimuat (HTTP ${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format respons dashboard tidak valid.');
    }
    return AdminDashboardData.fromJson(decoded);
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

class AdminDashboardData {
  const AdminDashboardData({
    required this.metrics,
    required this.trend,
    required this.system,
    required this.unavailable,
  });

  final Map<String, int> metrics;
  final List<DashboardTrendPoint> trend;
  final DashboardSystemStatus system;
  final List<String> unavailable;

  factory AdminDashboardData.fromJson(Map<String, dynamic> json) {
    final metricsValue = json['metrics'];
    final trendValue = json['trend'];
    final systemValue = json['system'];
    final unavailableValue = json['unavailable'];
    if (metricsValue is! Map<String, dynamic> ||
        trendValue is! List<dynamic> ||
        (trendValue.isNotEmpty && trendValue.length != 7) ||
        systemValue is! Map<String, dynamic> ||
        unavailableValue is! List<dynamic>) {
      throw const FormatException('Data dashboard tidak lengkap.');
    }

    final metrics = <String, int>{};
    for (final entry in metricsValue.entries) {
      if (entry.value is! num) {
        throw FormatException('Nilai dashboard "${entry.key}" tidak valid.');
      }
      metrics[entry.key] = (entry.value as num).toInt();
    }

    return AdminDashboardData(
      metrics: metrics,
      trend: trendValue
          .map((point) {
            if (point is! Map<String, dynamic>) {
              throw const FormatException('Data grafik tidak valid.');
            }
            return DashboardTrendPoint.fromJson(point);
          })
          .toList(growable: false),
      system: DashboardSystemStatus.fromJson(systemValue),
      unavailable: unavailableValue
          .map((item) {
            if (item is! String) {
              throw const FormatException(
                'Status modul dashboard tidak valid.',
              );
            }
            return item;
          })
          .toList(growable: false),
    );
  }
}

class DashboardTrendPoint {
  const DashboardTrendPoint({
    required this.date,
    required this.users,
    required this.products,
    required this.orders,
  });

  final DateTime date;
  final int users;
  final int products;
  final int orders;

  factory DashboardTrendPoint.fromJson(Map<String, dynamic> json) {
    final dateValue = json['date'];
    final usersValue = json['users'];
    final productsValue = json['products'];
    final ordersValue = json['orders'];
    if (dateValue is! String ||
        usersValue is! num ||
        productsValue is! num ||
        ordersValue is! num) {
      throw const FormatException('Titik grafik dashboard tidak valid.');
    }

    return DashboardTrendPoint(
      date: DateTime.parse(dateValue),
      users: usersValue.toInt(),
      products: productsValue.toInt(),
      orders: ordersValue.toInt(),
    );
  }
}

class DashboardSystemStatus {
  const DashboardSystemStatus({
    required this.api,
    required this.supabaseAuth,
    required this.databaseStatus,
    required this.databaseEngine,
    required this.aiProvider,
    required this.aiStatus,
    required this.aiModel,
  });

  final String api;
  final String supabaseAuth;
  final String databaseStatus;
  final String databaseEngine;
  final String aiProvider;
  final String aiStatus;
  final String aiModel;

  factory DashboardSystemStatus.fromJson(Map<String, dynamic> json) {
    final databaseValue = json['database'];
    final aiValue = json['ai'];
    if (json['api'] is! String ||
        json['supabase_auth'] is! String ||
        databaseValue is! Map<String, dynamic> ||
        databaseValue['status'] is! String ||
        databaseValue['engine'] is! String ||
        aiValue is! Map<String, dynamic> ||
        aiValue['provider'] is! String ||
        aiValue['status'] is! String ||
        aiValue['model'] is! String) {
      throw const FormatException('Status sistem dashboard tidak valid.');
    }
    return DashboardSystemStatus(
      api: json['api'] as String,
      supabaseAuth: json['supabase_auth'] as String,
      databaseStatus: databaseValue['status'] as String,
      databaseEngine: databaseValue['engine'] as String,
      aiProvider: aiValue['provider'] as String,
      aiStatus: aiValue['status'] as String,
      aiModel: aiValue['model'] as String,
    );
  }
}
