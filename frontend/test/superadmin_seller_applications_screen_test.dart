import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/seller_applications_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_seller_applications_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('silently refreshes every five seconds without a button', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeSellerApplicationsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminSellerApplicationsScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.requestedOffsets, [0]);
    expect(find.text('Muat ulang'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();

    expect(repository.requestedOffsets, [0, 0]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('loads applications, shows details, and paginates', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeSellerApplicationsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminSellerApplicationsScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.requestedOffsets, [0]);
    expect(find.text('Ayu Pemohon'), findsOneWidget);
    expect(find.text('Kedai Ikan'), findsOneWidget);
    expect(find.text('Pemohon'), findsOneWidget);
    expect(find.text('Perikanan'), findsOneWidget);
    expect(find.text('PENDING'), findsOneWidget);
    expect(find.text('https://example.test/ktp.pdf'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    final submittedAt = DateTime.parse('2026-12-19T10:00:00Z').toLocal();
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    expect(
      find.text(
        '${twoDigits(submittedAt.day)}/${twoDigits(submittedAt.month)}/'
        '${submittedAt.year} ${twoDigits(submittedAt.hour)}:'
        '${twoDigits(submittedAt.minute)}',
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byTooltip('Lihat detail pengajuan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Lihat detail pengajuan'));
    await tester.pumpAndSettle();
    expect(find.text('Usaha ikan segar'), findsOneWidget);
    expect(find.text('Created At'), findsOneWidget);
    expect(find.text('2026-12-19T10:00:00Z'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('https://example.test/ktp.pdf'),
      ),
      findsNothing,
    );
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Halaman berikutnya'));
    await tester.pumpAndSettle();
    expect(repository.requestedOffsets, [0, 15]);
    expect(find.text('Toko berikutnya'), findsOneWidget);
  });

  testWidgets('accepts and rejects pending seller applications', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeSellerApplicationsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminSellerApplicationsScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byTooltip('Terima pengajuan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Terima pengajuan'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Terima'));
    await tester.pumpAndSettle();
    expect(repository.reviewedDecisions, ['approve']);
    expect(find.text('APPROVED'), findsOneWidget);
    expect(find.byTooltip('Terima pengajuan'), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Halaman berikutnya'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Tolak pengajuan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tolak pengajuan'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Tolak'));
    await tester.pumpAndSettle();
    expect(repository.reviewedDecisions, ['approve', 'reject']);
    expect(find.text('REJECTED'), findsOneWidget);
  });

  testWidgets('deletes a single seller application after confirmation', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeSellerApplicationsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminSellerApplicationsScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byTooltip('Hapus pengajuan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hapus pengajuan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('file Storage tidak dihapus'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus pengajuan'));
    await tester.pumpAndSettle();

    expect(repository.deletedIds, ['application-0']);
    expect(find.text('Kedai Ikan'), findsNothing);
  });

  testWidgets('bulk deletes selected seller applications', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeSellerApplicationsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminSellerApplicationsScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Pilih semua di halaman ini'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus pilihan'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus 1 pengajuan'));
    await tester.pumpAndSettle();

    expect(repository.bulkDeletedIds, [
      ['application-0'],
    ]);
    expect(find.text('Kedai Ikan'), findsNothing);
  });
}

class _FakeSellerApplicationsRepository extends SellerApplicationsRepository {
  _FakeSellerApplicationsRepository()
    : super(
        backendApiUrl: 'http://localhost:8000',
        accessTokenProvider: () => 'admin-token',
      );

  final requestedOffsets = <int>[];
  final reviewedDecisions = <String>[];
  final deletedIds = <String>[];
  final bulkDeletedIds = <List<String>>[];
  final _reviewedStatuses = <String, String>{};

  @override
  Future<SellerApplicationsPage> fetch({
    required int offset,
    int limit = 15,
  }) async {
    requestedOffsets.add(offset);
    final application = SellerApplication(
      id: 'application-$offset',
      userId: 'seller-$offset',
      applicantName: 'Ayu Pemohon',
      businessName: offset == 0 ? 'Kedai Ikan' : 'Toko berikutnya',
      businessCategory: 'Perikanan',
      address: 'Jl. Pantai',
      phone: '08123456789',
      description: 'Usaha ikan segar',
      photoUrl: 'https://example.test/photo.png',
      documentUrls: const ['https://example.test/ktp.pdf'],
      status: _reviewedStatuses['application-$offset'] ?? 'PENDING',
      fields: {
        'id': 'application-$offset',
        'user_id': 'seller-$offset',
        'applicant_name': 'Ayu Pemohon',
        'business_name': offset == 0 ? 'Kedai Ikan' : 'Toko berikutnya',
        'business_category': 'Perikanan',
        'address': 'Jl. Pantai',
        'phone': '08123456789',
        'description': 'Usaha ikan segar',
        'photo_url': 'https://example.test/photo.png',
        'document_urls': ['https://example.test/ktp.pdf'],
        'status': _reviewedStatuses['application-$offset'] ?? 'PENDING',
        'created_at': '2026-12-19T10:00:00Z',
      },
    );
    return SellerApplicationsPage(
      items: deletedIds.contains(application.id) ? [] : [application],
      total: 16 - deletedIds.length,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<void> review({
    required String applicationId,
    required String decision,
  }) async {
    reviewedDecisions.add(decision);
    _reviewedStatuses[applicationId] = decision == 'approve'
        ? 'APPROVED'
        : 'REJECTED';
  }

  @override
  Future<void> deleteOne(String applicationId) async {
    deletedIds.add(applicationId);
  }

  @override
  Future<SellerApplicationsDeleteResult> deleteMany(
    List<String> applicationIds,
  ) async {
    bulkDeletedIds.add(applicationIds);
    deletedIds.addAll(applicationIds);
    return SellerApplicationsDeleteResult(deletedIds: applicationIds);
  }
}
