import 'dart:convert';

import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_dashboard_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'fetches live dashboard metrics, seven-day trend and service status',
    () async {
      late http.Request capturedRequest;
      final repository = DashboardRepository(
        backendApiUrl: 'https://api.example.com',
        accessTokenProvider: () => 'admin-token',
        client: MockClient((request) async {
          capturedRequest = request;
          return http.Response(jsonEncode(_dashboardPayload()), 200);
        }),
      );

      final dashboard = await repository.fetch();

      expect(capturedRequest.url.path, '/api/v1/admin/dashboard');
      expect(capturedRequest.headers['Authorization'], 'Bearer admin-token');
      expect(dashboard.metrics['products_in_stock'], 4);
      expect(dashboard.metrics['products_out_of_stock'], 2);
      expect(dashboard.trend, hasLength(7));
      expect(dashboard.trend.first.users, 3);
      expect(dashboard.system.aiProvider, 'Gemini');
      expect(dashboard.system.aiStatus, 'configured');
      expect(dashboard.system.aiModel, 'gemini-3.5-flash-lite');
    },
  );

  test(
    'accepts legacy dashboard data without stock metrics or a trend',
    () async {
      final payload = _dashboardPayload()
        ..['trend'] = []
        ..['unavailable'] = ['dashboard_metrics_migration'];
      (payload['metrics'] as Map<String, dynamic>)
        ..remove('products_in_stock')
        ..remove('products_out_of_stock');
      final repository = DashboardRepository(
        backendApiUrl: 'https://api.example.com',
        accessTokenProvider: () => 'admin-token',
        client: MockClient(
          (_) async => http.Response(jsonEncode(payload), 200),
        ),
      );

      final dashboard = await repository.fetch();

      expect(dashboard.trend, isEmpty);
      expect(dashboard.metrics.containsKey('products_in_stock'), isFalse);
      expect(dashboard.unavailable, ['dashboard_metrics_migration']);
    },
  );
}

Map<String, dynamic> _dashboardPayload() => {
  'metrics': {
    'users_total': 10,
    'buyers_total': 7,
    'sellers_total': 3,
    'products_total': 6,
    'products_in_stock': 4,
    'products_out_of_stock': 2,
    'orders_total': 12,
    'orders_today': 2,
    'orders_pending': 3,
    'orders_completed': 8,
    'orders_cancelled': 1,
  },
  'trend': [
    for (var day = 19; day <= 25; day++)
      {
        'date': '2026-12-${day.toString().padLeft(2, '0')}',
        'users': day == 19 ? 3 : 0,
        'products': day == 20 ? 2 : 0,
        'orders': day == 21 ? 4 : 0,
      },
  ],
  'system': {
    'api': 'healthy',
    'supabase_auth': 'healthy',
    'database': {'status': 'healthy', 'engine': 'postgresql'},
    'ai': {
      'provider': 'Gemini',
      'status': 'configured',
      'model': 'gemini-3.5-flash-lite',
    },
  },
  'unavailable': <String>[],
};
