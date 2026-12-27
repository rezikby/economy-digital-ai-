import 'package:aplikasi_economy_digital_ai/presentation/pembeli/repositories/pembeli_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/pembeli/screens/cari_produk_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePembeliRepository extends PembeliRepository {
  _FakePembeliRepository()
      : super(
          backendApiUrl: 'http://localhost:8000',
          accessTokenProvider: () => 'buyer-token',
        );

  bool orderCreated = false;
  int? lastQuantity;
  String? lastAddress;
  String? lastPhone;

  @override
  Future<Map<String, dynamic>> fetchSellerBankAccount(String sellerId) async {
    return {
      'bank_name': 'BCA',
      'account_number': '1234567890',
      'account_holder': 'Toko Berkah',
    };
  }

  @override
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
    await Future<void>.delayed(const Duration(milliseconds: 20));
    orderCreated = true;
    lastQuantity = quantity;
    lastAddress = shippingAddress;
    lastPhone = phone;
  }

  @override
  Future<List<BuyerOrder>> fetchOrders({String status = 'all'}) async {
    return [
      BuyerOrder(
        id: 'order-1',
        status: 'pending',
        rawStatus: 'PENDING_PAYMENT',
        total: 50000,
        shippingAddress: lastAddress,
        items: const [
          BuyerOrderItem(
            productName: 'Beras Organik',
            quantity: 2,
            unitPrice: 25000,
            subtotal: 50000,
          ),
        ],
      ),
    ];
  }
}

void main() {
  testWidgets('submit direct order navigates cleanly to PesananSayaScreen', (
    tester,
  ) async {
    final fakeRepo = _FakePembeliRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: CariProdukScreen(
          repository: fakeRepo,
          productsLoader: () async => [
            {
              'id': 'prod-1',
              'seller_id': 'seller-1',
              'name': 'Beras Organik',
              'location': 'Pangkalpinang',
              'unit': 'kg',
              'price': 25000,
              'stock': 10,
              'category': 'Pertanian',
              'is_active': true,
            },
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Beras Organik'));
    await tester.pumpAndSettle();

    // Tapping a product now opens DetailProdukScreen; tap "Pesan Sekarang" to open checkout sheet
    final orderBtn = find.text('Pesan Sekarang');
    if (orderBtn.evaluate().isNotEmpty) {
      await tester.tap(orderBtn);
      await tester.pumpAndSettle();
    }

    // Sheet fields: qty(0), address(1), phone(2), notes(3)
    final sheetFields = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Gunakan Lokasi Saat Ini'),
      ),
      findsOneWidget,
    );
    await tester.enterText(sheetFields.at(0), '2');
    await tester.enterText(sheetFields.at(1), 'Jl. Merdeka No. 1');
    await tester.enterText(sheetFields.at(2), '08123456789');

    await tester.ensureVisible(find.text('Buat Pesanan'));
    await tester.tap(find.text('Buat Pesanan'));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpAndSettle();

    expect(fakeRepo.orderCreated, isTrue);
    expect(fakeRepo.lastQuantity, 2);
    expect(fakeRepo.lastAddress, 'Jl. Merdeka No. 1');
    expect(fakeRepo.lastPhone, '08123456789');
    expect(find.text('Pesanan Saya'), findsOneWidget);
    expect(find.text('Beras Organik'), findsOneWidget);
  });
}
