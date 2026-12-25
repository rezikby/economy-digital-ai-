import 'dart:convert';

import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_users_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('fetches and parses a user detail response', () async {
    late http.Request capturedRequest;
    final repository = AdminUsersRepository(
      backendApiUrl: 'https://api.example.com',
      accessTokenProvider: () => 'admin-token',
      client: MockClient((request) async {
        capturedRequest = request;
        return http.Response(
          jsonEncode({
            'profile': {'id': 'seller-id', 'full_name': 'Seller Example'},
            'businesses': [
              {'id': 'business-id', 'name': 'Example Store'},
            ],
            'seller_applications': <Map<String, dynamic>>[],
            'products': {
              'items': [
                {'id': 'product-id', 'name': 'Example Product'},
              ],
              'total': 4,
            },
            'orders': {
              'items': [
                {'id': 'order-id'},
              ],
              'total': 2,
            },
          }),
          200,
        );
      }),
    );

    final details = await repository.fetchDetails('seller-id');

    expect(capturedRequest.url.path, '/api/v1/admin/users/seller-id/details');
    expect(capturedRequest.headers['Authorization'], 'Bearer admin-token');
    expect(details.profile['full_name'], 'Seller Example');
    expect(details.businesses.single['name'], 'Example Store');
    expect(details.products.single['name'], 'Example Product');
    expect(details.totalProducts, 4);
    expect(details.orders.single['id'], 'order-id');
    expect(details.totalOrders, 2);
  });
}
