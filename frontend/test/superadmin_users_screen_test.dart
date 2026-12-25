import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_users_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/models/admin_user.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_users_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('keeps the users toolbar usable on a narrow screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(720, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminUsersScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: _FakeAdminUsersRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Ekspor CSV'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('silently refreshes users every five seconds without a button', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeAdminUsersRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminUsersScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.fetchCalls, 1);
    expect(find.byTooltip('Muat ulang pengguna'), findsNothing);
    expect(find.byIcon(Icons.refresh), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(repository.fetchCalls, 2);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('loads Buyer and Seller profiles and filters by Seller', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeAdminUsersRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminUsersScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Buyer Sample'), findsOneWidget);
    expect(find.text('Seller Sample'), findsOneWidget);
    expect(find.text('Buyer'), findsWidgets);
    expect(find.text('BS'), findsOneWidget);
    expect(find.text('7 hari'), findsNothing);
    expect(repository.requestedCreatedAfter.last, isNull);

    await tester.tap(find.byTooltip('Ekspor data'));
    await tester.pumpAndSettle();
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('DOCX'), findsOneWidget);
    expect(find.text('CSV'), findsOneWidget);
    await tester.tapAt(const Offset(1500, 1000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Seller').first);
    await tester.pumpAndSettle();

    expect(repository.requestedRoles, ['all', 'seller']);
    expect(find.text('Buyer Sample'), findsNothing);
    expect(find.text('Seller Sample'), findsOneWidget);
  });

  testWidgets('paginates users in batches of fifteen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeAdminUsersRepository()..totalOverride = 31;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminUsersScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.requestedLimits, [15]);
    expect(find.text('31'), findsOneWidget);
    expect(find.text('Menampilkan 1–2 dari 31'), findsOneWidget);
    await tester.tap(find.text('Berikutnya'));
    await tester.pumpAndSettle();

    expect(repository.requestedOffsets, [0, 15]);
    expect(repository.requestedLimits, [15, 15]);
  });

  testWidgets('shows account creation date and initials without a photo', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeAdminUsersRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminUsersScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('02/01/2025'), findsOneWidget);
    expect(find.text('BS'), findsWidgets);
  });

  testWidgets('shows seller profile with business and product details', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeAdminUsersRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminUsersScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Detail akun').last);
    await tester.pumpAndSettle();

    expect(repository.requestedDetailIds, ['seller-id']);
    expect(find.text('Informasi akun (profiles)'), findsOneWidget);
    expect(find.text('Seller Sample'), findsWidgets);
    expect(find.text('Bisnis (1)'), findsOneWidget);
    expect(find.text('Produk (1)'), findsOneWidget);
    expect(find.text('Toko Seller Sample'), findsNWidgets(2));
    expect(find.text('Beras Premium'), findsOneWidget);
    await tester.tap(find.text('Beras Premium'));
    await tester.pumpAndSettle();
    expect(find.text('Area distribusi'), findsOneWidget);
    expect(find.text('Kota A, Kota B'), findsOneWidget);
  });

  testWidgets('changes a seller role to buyer from the edit form', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeAdminUsersRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminUsersScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Edit akun').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buyer').last);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Produk dan pesanan yang ada tidak dihapus.'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
    await tester.pumpAndSettle();

    expect(repository.updatedUserIds, ['seller-id']);
    expect(repository.updatedRoles, ['buyer']);
  });

  testWidgets('searches and deletes only selected page users', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeAdminUsersRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminUsersScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'Cari nama atau email...',
      ),
      'buyer@',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(repository.requestedSearches.last, 'buyer@');
    expect(repository.requestedCreatedAfter.last, isNull);

    await tester.tap(find.byTooltip('Pilih semua akun pada halaman ini'));
    await tester.pumpAndSettle();
    expect(find.text('2 akun dipilih pada halaman ini'), findsOneWidget);

    await tester.tap(find.text('Hapus pilihan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus permanen'));
    await tester.pumpAndSettle();

    expect(repository.deletedIds, ['buyer-id', 'seller-id']);
  });
}

class _FakeAdminUsersRepository extends AdminUsersRepository {
  _FakeAdminUsersRepository()
    : super(
        backendApiUrl: 'http://localhost:8000',
        accessTokenProvider: () => 'admin-token',
      );

  final requestedRoles = <String>[];
  final requestedSearches = <String>[];
  final requestedCreatedAfter = <DateTime?>[];
  final requestedLimits = <int>[];
  final requestedOffsets = <int>[];
  final requestedDetailIds = <String>[];
  final deletedIds = <String>[];
  final updatedUserIds = <String>[];
  final updatedRoles = <String>[];
  int fetchCalls = 0;
  int? totalOverride;

  @override
  Future<AdminUsersPageData> fetch({
    required String role,
    required int offset,
    int limit = 15,
    String search = '',
    DateTime? createdAfter,
  }) async {
    fetchCalls++;
    requestedRoles.add(role);
    requestedSearches.add(search);
    requestedCreatedAfter.add(createdAfter);
    requestedLimits.add(limit);
    requestedOffsets.add(offset);
    final users = role == 'seller' ? [_seller] : [_buyer, _seller];
    return AdminUsersPageData(
      items: users,
      total: totalOverride ?? users.length,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<AdminUserDetails> fetchDetails(String userId) async {
    requestedDetailIds.add(userId);
    return AdminUserDetails.fromJson({
      'profile': {
        'id': userId,
        'full_name': 'Seller Sample',
        'name': 'Seller Sample',
        'email': 'seller@example.com',
        'phone': '08123456789',
        'avatar_url': null,
        'account_status': 'ACTIVE',
        'is_buyer': false,
        'is_seller': true,
        'is_superadmin': false,
        'role': 'penjual',
        'created_at': '2025-01-02T00:00:00Z',
        'updated_at': '2025-01-02T00:00:00Z',
      },
      'businesses': [
        {
          'id': 'business-id',
          'owner_id': userId,
          'name': 'Toko Seller Sample',
          'business_category': 'Pertanian',
          'address': 'Kota A',
          'phone': '08123456789',
          'description': 'Toko pertanian',
          'photo_url': null,
          'status': 'ACTIVE',
          'created_at': '2025-01-02T00:00:00Z',
          'updated_at': '2025-01-02T00:00:00Z',
        },
      ],
      'seller_applications': [
        {
          'id': 'application-id',
          'user_id': userId,
          'business_name': 'Toko Seller Sample',
          'business_category': 'Pertanian',
          'status': 'APPROVED',
        },
      ],
      'products': {
        'items': [
          {
            'id': 'product-id',
            'business_id': 'business-id',
            'seller_id': userId,
            'name': 'Beras Premium',
            'description': 'Beras kualitas premium',
            'quality': 'Premium',
            'unit': 'kg',
            'price': 12000,
            'min_price': 10000,
            'location': 'Kota A',
            'distribution_area': ['Kota A', 'Kota B'],
            'photo_urls': [],
            'status': 'ACTIVE',
            'created_at': '2025-01-02T00:00:00Z',
            'updated_at': '2025-01-02T00:00:00Z',
            'category': 'Beras',
            'stock': 25,
            'is_active': true,
            'image_url': null,
          },
        ],
        'total': 1,
        'limit': 10,
        'offset': 0,
      },
      'orders': {
        'items': [
          {
            'id': 'order-id',
            'order_number': 'ORD-001',
            'product_name': 'Beras Premium',
            'status': 'completed',
            'total_amount': 24000,
          },
        ],
        'total': 1,
        'limit': 10,
        'offset': 0,
      },
    });
  }

  @override
  Future<void> delete(String userId) async {
    deletedIds.add(userId);
  }

  @override
  Future<void> update({
    required String userId,
    required String fullName,
    required String? phone,
    required String role,
  }) async {
    updatedUserIds.add(userId);
    updatedRoles.add(role);
  }

  @override
  Future<AdminBulkDeleteResult> deleteMany(List<String> userIds) async {
    deletedIds.addAll(userIds);
    return AdminBulkDeleteResult(deletedIds: userIds);
  }

  static final _buyer = AdminUser(
    id: 'buyer-id',
    fullName: 'Buyer Sample',
    email: 'buyer@example.com',
    phone: null,
    accountStatus: 'ACTIVE',
    isBuyer: true,
    isSeller: false,
    createdAt: DateTime(2025, 1, 2),
    avatarUrl: null,
  );

  static const _seller = AdminUser(
    id: 'seller-id',
    fullName: 'Seller Sample',
    email: 'seller@example.com',
    phone: null,
    accountStatus: 'ACTIVE',
    isBuyer: false,
    isSeller: true,
    createdAt: null,
    avatarUrl: null,
  );
}
