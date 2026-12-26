import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_audit_logs_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_audit_log_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows all audit log fields and paginates through records', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeAuditLogsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminAuditLogScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Audit Log'), findsOneWidget);
    expect(find.text('Muat ulang'), findsNothing);
    expect(find.text('Total aktivitas'), findsOneWidget);
    expect(find.textContaining('24 aktivitas'), findsOneWidget);
    expect(find.text('Rezi menambahkan produk'), findsOneWidget);
    expect(find.text('Product Created'), findsNothing);
    expect(find.textContaining('ID: product-id'), findsOneWidget);
    expect(find.textContaining('Beras Premium'), findsNothing);

    await tester.tap(find.text('Rezi menambahkan produk'));
    await tester.pumpAndSettle();

    expect(find.text('Seller Id'), findsOneWidget);
    expect(find.text('Actor Id'), findsOneWidget);
    expect(find.text('Entity Id'), findsOneWidget);
    expect(find.text('Metadata'), findsOneWidget);
    expect(find.text('Nama aktor'), findsOneWidget);
    expect(find.text('product_created'), findsOneWidget);
    expect(find.text('Rezi'), findsOneWidget);
    expect(find.text('Ayu Seller'), findsOneWidget);
    expect(find.text('actor-id'), findsOneWidget);
    expect(find.textContaining('"name": "Beras Premium"'), findsOneWidget);
    expect(find.text('2026-12-25T12:00:00Z'), findsOneWidget);

    await tester.tap(find.byTooltip('Halaman berikutnya'));
    await tester.pumpAndSettle();
    expect(repository.requestedOffsets, [0, 20]);
    expect(find.text('Rezi memperbarui produk'), findsOneWidget);
  });

  testWidgets('audit log remains readable on a narrow screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminAuditLogScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: _FakeAuditLogsRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aktivitas terbaru'), findsOneWidget);
    expect(find.text('Rezi menambahkan produk'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FakeAuditLogsRepository extends AdminAuditLogsRepository {
  _FakeAuditLogsRepository()
    : super(
        backendApiUrl: 'http://localhost:8000',
        accessTokenProvider: () => 'admin-token',
      );

  final requestedOffsets = <int>[];

  @override
  Future<AdminAuditLogsPage> fetch({int limit = 20, int offset = 0}) async {
    requestedOffsets.add(offset);
    final record = {
      'id': 'log-$offset',
      'seller_id': 'seller-id',
      'actor_id': 'actor-id',
      'actor_name': 'Rezi',
      'seller_name': 'Ayu Seller',
      'action': offset == 0 ? 'product_created' : 'product_updated',
      'entity_type': 'product',
      'entity_id': 'product-id',
      'metadata': {'name': offset == 0 ? 'Beras Premium' : 'Beras Update'},
      'created_at': '2026-12-25T12:00:00Z',
    };
    return AdminAuditLogsPage(
      items: [record],
      columns: record.keys
          .where((key) => key != 'actor_name' && key != 'seller_name')
          .toList(),
      total: 24,
      limit: limit,
      offset: offset,
    );
  }
}
