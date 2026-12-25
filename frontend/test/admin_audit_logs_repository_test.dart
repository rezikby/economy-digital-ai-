import 'dart:convert';

import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_audit_logs_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('requests the audit log page with the admin token', () async {
    late http.Request capturedRequest;
    final repository = AdminAuditLogsRepository(
      backendApiUrl: 'https://api.example.com',
      accessTokenProvider: () => 'admin-token',
      client: MockClient((request) async {
        capturedRequest = request;
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'log-id',
                'seller_id': 'seller-id',
                'actor_id': 'actor-id',
                'action': 'product_created',
                'entity_type': 'product',
                'entity_id': 'product-id',
                'metadata': {'name': 'Beras'},
                'created_at': '2026-12-25T12:00:00Z',
              },
            ],
            'columns': [
              'id',
              'seller_id',
              'actor_id',
              'action',
              'entity_type',
              'entity_id',
              'metadata',
              'created_at',
            ],
            'total': 24,
            'limit': 20,
            'offset': 20,
          }),
          200,
        );
      }),
    );

    final page = await repository.fetch(offset: 20);

    expect(capturedRequest.url.path, '/api/v1/admin/audit-logs');
    expect(capturedRequest.url.queryParameters, {
      'limit': '20',
      'offset': '20',
    });
    expect(capturedRequest.headers['Authorization'], 'Bearer admin-token');
    expect(page.total, 24);
    expect(page.items.single['metadata'], {'name': 'Beras'});
    expect(page.columns, contains('seller_id'));
    expect(page.columns, contains('created_at'));
  });
}
