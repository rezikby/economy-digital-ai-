import 'package:aplikasi_economy_digital_ai/presentation/penjual/models/penjual_models.dart';
import 'package:aplikasi_economy_digital_ai/presentation/penjual/penjual_routes.dart';
import 'package:aplikasi_economy_digital_ai/presentation/penjual/repositories/penjual_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/penjual/screens/dashboard_penjual_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/penjual/screens/kelola_produk_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/penjual/screens/penawaran_aktif_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/penjual/screens/pesanan_masuk_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/penjual/screens/statistik_toko_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePenjualRepository extends PenjualRepository {
  _FakePenjualRepository({
    this.products = const [],
    this.orders = const [],
    this.offersBundle,
    this.throwError = false,
  }) : super(
          backendApiUrl: 'http://localhost:8000',
          accessTokenProvider: () => 'seller-token',
        );

  List<SellerProduct> products;
  List<SellerOrder> orders;
  SellerOffersBundle? offersBundle;
  bool throwError;

  final List<String> actions = [];

  @override
  Future<List<SellerProduct>> fetchProducts({String? search}) async {
    if (throwError) throw const PenjualApiException('Gagal memuat produk.');
    return products;
  }

  @override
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
    actions.add('createProduct:$name');
    final created = SellerProduct(
      id: 'prod-${products.length + 100}',
      sellerId: 'seller-1',
      name: name,
      description: description,
      price: price,
      stock: stock,
      category: category,
      location: location, unit: unit, minPrice: minPrice, quality: quality, distributionArea: distributionArea,
      isActive: isActive,
    );
    products = [created, ...products];
    return created;
  }

  @override
  Future<void> deleteProduct(String productId) async {
    actions.add('deleteProduct:$productId');
    products = products.where((p) => p.id != productId).toList();
  }

  @override
  Future<List<SellerOrder>> fetchOrders({
    String status = 'all',
    String? search,
  }) async {
    if (throwError) throw const PenjualApiException('Gagal memuat pesanan.');
    if (status == 'all') return orders;
    return orders.where((o) => o.status == status).toList();
  }

  @override
  Future<SellerOrder> updateOrderStatus({
    required String orderId,
    required String status,
    String? courier,
    String? trackingNumber,
    String? cancelReason,
  }) async {
    actions.add('updateOrderStatus:$orderId:$status:$trackingNumber');
    orders = orders
        .map(
          (o) => o.id == orderId
              ? SellerOrder(
                  id: o.id,
                  buyerId: o.buyerId,
                  sellerId: o.sellerId,
                  buyerName: o.buyerName,
                  status: status,
                  total: o.total,
                  items: o.items,
                  courier: courier ?? o.courier,
                  trackingNumber: trackingNumber ?? o.trackingNumber,
                )
              : o,
        )
        .toList();
    return orders.firstWhere((o) => o.id == orderId);
  }

  @override
  Future<SellerOffersBundle> fetchOffers({String status = 'all'}) async {
    if (throwError) throw const PenjualApiException('Gagal memuat penawaran.');
    return offersBundle ?? const SellerOffersBundle(requests: [], offers: []);
  }

  @override
  Future<SellerOffer> createOffer({
    required String requestId,
    required int offeredPrice,
    required int offeredQuantity,
    String? productId,
    String message = '',
    int validMinutes = 5,
  }) async {
    actions.add('createOffer:$requestId:$offeredPrice');
    final offer = SellerOffer(
      id: 'offer-new',
      requestId: requestId,
      sellerId: 'seller-1',
      productId: productId,
      offeredPrice: offeredPrice,
      offeredQuantity: offeredQuantity,
      message: message,
      status: 'PENDING',
      requestProductName: 'Beras Merah',
    );
    offersBundle = SellerOffersBundle(
      requests: offersBundle?.requests ?? const [],
      offers: [offer, ...(offersBundle?.offers ?? const [])],
    );
    return offer;
  }

  @override
  Future<SellerOffer> updateOffer({
    required String offerId,
    int? offeredPrice,
    int? offeredQuantity,
    String? message,
    String? status,
  }) async {
    actions.add('updateOffer:$offerId:$status');
    final updatedOffers = (offersBundle?.offers ?? const [])
        .map(
          (o) => o.id == offerId
              ? SellerOffer(
                  id: o.id,
                  requestId: o.requestId,
                  sellerId: o.sellerId,
                  offeredPrice: offeredPrice ?? o.offeredPrice,
                  offeredQuantity: offeredQuantity ?? o.offeredQuantity,
                  message: message ?? o.message,
                  status: status ?? o.status,
                  requestProductName: o.requestProductName,
                )
              : o,
        )
        .toList();
    offersBundle = SellerOffersBundle(
      requests: offersBundle?.requests ?? const [],
      offers: updatedOffers,
    );
    return updatedOffers.firstWhere((o) => o.id == offerId);
  }

  @override
  Future<SellerStoreStats> fetchStatistics({int days = 30}) async {
    if (throwError) throw const PenjualApiException('Gagal memuat statistik.');
    return SellerStoreStats(
          periodDays: days,
          totalProducts: products.length,
          activeProducts: products.where((p) => p.isActive).length,
          outOfStockProducts: 0,
          lowStockProducts: 1,
          totalOrders: orders.length,
          ordersPending: 1,
          ordersProcessing: 0,
          ordersShipped: 0,
          ordersCompleted: 1,
          ordersCancelled: 0,
          totalRevenue: 150000,
          pendingRevenue: 50000,
          periodRevenue: 150000,
          completionRate: 50.0,
          activeOffersCount: 1,
          topProducts: const [
            TopProductStat(
              productId: '1',
              productName: 'Kopi Bangka',
              unitsSold: 3,
              revenue: 150000,
            ),
          ],
          dailySales: const [
            DailySalesPoint(
              date: '2026-12-21',
              ordersCount: 1,
              revenue: 150000,
            ),
          ],
        );
  }
}

void main() {
  testWidgets('navigates from all four dashboard cards via named routes', (
    WidgetTester tester,
  ) async {
    final repo = _FakePenjualRepository();

    Future<void> pumpDashboard() async {
      await tester.pumpWidget(
        MaterialApp(
          routes: PenjualRoutes.buildRoutes(repository: repo),
          home: DashboardPenjualScreen(
            repository: repo,
            profileLoader: () async => {
              'full_name': 'test20',
              'account_status': 'ACTIVE',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpDashboard();
    expect(find.text('Halo, test20'), findsOneWidget);
    expect(find.text('1 Pesanan Menunggu Konfirmasi'), findsOneWidget);

    await tester.tap(find.text('Kelola Produk'));
    await tester.pumpAndSettle();
    expect(find.byType(KelolaProdukScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pesanan Masuk'));
    await tester.pumpAndSettle();
    expect(find.byType(PesananMasukScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Penawaran Aktif'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Penawaran Aktif'));
    await tester.pumpAndSettle();
    expect(find.byType(PenawaranAktifScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Statistik Toko'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Statistik Toko'));
    await tester.pumpAndSettle();
    expect(find.byType(StatistikTokoScreen), findsOneWidget);
  });

  testWidgets('KelolaProdukScreen handles error retry, empty, and create', (
    WidgetTester tester,
  ) async {
    final repo = _FakePenjualRepository(throwError: true);

    await tester.pumpWidget(
      MaterialApp(home: KelolaProdukScreen(repository: repo)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gagal Memuat Data'), findsOneWidget);
    expect(find.text('Gagal memuat produk.'), findsOneWidget);

    repo.throwError = false;
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Belum Ada Produk'), findsOneWidget);

    await tester.tap(find.text('Tambah Produk').first);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Produk'),
      'Lada Putih',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Harga (Rp)'),
      '65000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Stok'),
      '10',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Tambah'));
    await tester.pumpAndSettle();

    expect(repo.actions, contains('createProduct:Lada Putih'));
    expect(find.text('Lada Putih'), findsOneWidget);
    expect(find.textContaining('berhasil ditambahkan'), findsOneWidget);
  });

  testWidgets('PesananMasukScreen processes and ships orders with resi', (
    WidgetTester tester,
  ) async {
    final repo = _FakePenjualRepository(
      orders: const [
        SellerOrder(
          id: '201',
          buyerId: 'buyer-1',
          sellerId: 'seller-1',
          buyerName: 'Siti',
          status: 'pending',
          total: 75000,
          shippingAddress: 'Pangkalpinang',
          items: [
            SellerOrderItem(
              id: '1',
              orderId: '201',
              productName: 'Kerupuk Ikan',
              unitPrice: 25000,
              quantity: 3,
              subtotal: 75000,
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: PesananMasukScreen(repository: repo)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pesanan #201'), findsOneWidget);
    expect(find.text('Pembeli: Siti'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Proses'));
    await tester.pumpAndSettle();
    expect(
      repo.actions,
      contains('updateOrderStatus:201:processing:null'),
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Kirim'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nomor Resi'),
      'JNE998877',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Kirim Pesanan'));
    await tester.pumpAndSettle();

    expect(
      repo.actions,
      contains('updateOrderStatus:201:shipped:JNE998877'),
    );
    expect(find.text('Resi: JNE998877'), findsOneWidget);
  });

  testWidgets('PenawaranAktifScreen submits and withdraws buyer negotiation', (
    WidgetTester tester,
  ) async {
    final repo = _FakePenjualRepository(
      offersBundle: const SellerOffersBundle(
        requests: [
          BuyerRequestItem(
            id: 'req-10',
            buyerId: 'buyer-2',
            productName: 'Beras Merah',
            category: 'Pertanian',
            quantity: 5,
            location: 'Bangka Tengah',
            budget: 80000,
            status: 'OPEN',
          ),
        ],
        offers: [],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: PenawaranAktifScreen(repository: repo)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Beras Merah'), findsOneWidget);
    await tester.tap(find.text('Ajukan Penawaran'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Kirim Penawaran'));
    await tester.pumpAndSettle();

    expect(repo.actions, contains('createOffer:req-10:80000'));
    expect(find.text('Penawaran Saya (1)'), findsOneWidget);

    await tester.tap(find.text('Tarik'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Tarik Penawaran'));
    await tester.pumpAndSettle();

    expect(repo.actions, contains('updateOffer:offer-new:WITHDRAWN'));
  });

  testWidgets('StatistikTokoScreen displays aggregated store metrics', (
    WidgetTester tester,
  ) async {
    final repo = _FakePenjualRepository(
      products: const [
        SellerProduct(
          id: '1',
          sellerId: 'seller-1',
          name: 'Kopi Bangka',
          price: 50000,
          stock: 10,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: StatistikTokoScreen(repository: repo)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pendapatan Total'), findsOneWidget);
    expect(find.text('Rp 150.000'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Kopi Bangka'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Kopi Bangka'), findsOneWidget);
    expect(find.text('3 unit terjual'), findsOneWidget);
  });
}
