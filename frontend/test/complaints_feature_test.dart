import 'package:aplikasi_economy_digital_ai/data/models/complaint_models.dart';
import 'package:aplikasi_economy_digital_ai/data/repositories/complaint_repository.dart';
import 'package:aplikasi_economy_digital_ai/data/repositories/notification_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/pembeli/screens/komplain_pembeli_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/penjual/screens/komplain_toko_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/shared/notification_bell_button.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_complaints_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeComplaintRepository extends ComplaintRepository {
  _FakeComplaintRepository({required this.items, required this.detail})
    : super(
        backendApiUrl: 'http://localhost:8000',
        accessTokenProvider: () => 'test-token',
      );

  final List<ComplaintItem> items;
  final ComplaintDetail detail;
  final List<String> calls = [];

  @override
  Future<List<ComplaintItem>> fetchBuyerComplaints({
    String? status,
    String? orderId,
  }) async {
    calls.add('fetchBuyerComplaints:$status');
    return items;
  }

  @override
  Future<List<ComplaintItem>> fetchSellerComplaints({String? status}) async {
    calls.add('fetchSellerComplaints:$status');
    return items;
  }

  @override
  Future<AdminComplaintsPage> fetchAdminComplaints({
    String? status,
    String? category,
    String? search,
    int limit = 20,
    int offset = 0,
  }) async {
    calls.add('fetchAdminComplaints:$status');
    return AdminComplaintsPage(
      items: items,
      total: items.length,
      limit: limit,
      offset: offset,
      summary: {'OPEN': 1, 'UNDER_REVIEW': 1, 'CLOSED': 0},
    );
  }

  @override
  Future<ComplaintDetail> fetchBuyerComplaintDetail(String complaintId) async =>
      detail;

  @override
  Future<ComplaintDetail> fetchSellerComplaintDetail(String complaintId) async =>
      detail;

  @override
  Future<ComplaintDetail> fetchAdminComplaintDetail(String complaintId) async =>
      detail;
}

class _FakeNotificationRepository extends NotificationRepository {
  _FakeNotificationRepository()
    : super(
        backendApiUrl: 'http://localhost:8000',
        accessTokenProvider: () => 'test-token',
      );

  @override
  Future<NotificationsFeed> fetchNotifications({
    int limit = 30,
    int offset = 0,
    bool unreadOnly = false,
  }) async {
    return NotificationsFeed(
      unreadCount: 1,
      items: [
        InAppNotification(
          id: 'notif-1',
          userId: 'user-1',
          recipientRole: 'pembeli',
          type: 'COMPLAINT_REPLY',
          title: 'Balasan Penjual di CMP-20261226-ABC123',
          body: 'Kami akan proses pengiriman ulang.',
          entityType: 'complaint',
          entityId: 'cmp-1',
          isRead: false,
          metadata: const {},
          createdAt: DateTime(2026, 12, 26, 10, 0),
        ),
      ],
    );
  }
}

void main() {
  final sampleComplaint = ComplaintItem(
    id: 'cmp-1',
    ticketNumber: 'CMP-20261226-ABC123',
    orderId: 'ord-1',
    buyerId: 'buyer-1',
    sellerId: 'seller-1',
    buyerName: 'Budi Pembeli',
    sellerName: 'Toko Berkah',
    category: 'DAMAGED',
    categoryLabel: 'Barang Rusak / Cacat',
    title: 'Kemasan robek saat diterima',
    description: 'Kardus penyok dan barang rusak sebagian.',
    status: 'UNDER_REVIEW',
    proposalStatus: 'PROPOSED',
    proposedResolutionType: 'RESHIP',
    proposedResolutionNote: 'Kirim ulang produk baru.',
    reopenedCount: 0,
  );

  final sampleDetail = ComplaintDetail(
    complaint: sampleComplaint,
    messages: [
      ComplaintMessage(
        id: 'm1',
        complaintId: 'cmp-1',
        senderId: 'buyer-1',
        senderRole: 'pembeli',
        senderName: 'Budi Pembeli',
        body: 'Barang rusak saat diterima.',
        isInternal: false,
        messageType: 'MESSAGE',
      ),
      ComplaintMessage(
        id: 'm2',
        complaintId: 'cmp-1',
        senderId: 'admin-1',
        senderRole: 'superadmin',
        senderName: 'Super Admin',
        body: 'Catatan internal: validasi resi ekspedisi.',
        isInternal: true,
        messageType: 'INTERNAL_NOTE',
      ),
    ],
    attachments: const [],
    events: [
      ComplaintEvent(
        id: 'e1',
        complaintId: 'cmp-1',
        actorRole: 'pembeli',
        actorName: 'Budi Pembeli',
        eventType: 'COMPLAINT_CREATED',
        toStatus: 'OPEN',
        note: 'Kemasan robek saat diterima',
      ),
    ],
  );

  testWidgets('Buyer complaints list opens thread and shows proposal buttons', (
    tester,
  ) async {
    final repo = _FakeComplaintRepository(
      items: [sampleComplaint],
      detail: sampleDetail,
    );
    await tester.pumpWidget(
      MaterialApp(home: KomplainPembeliScreen(repository: repo)),
    );
    await tester.pumpAndSettle();

    expect(find.text('CMP-20261226-ABC123'), findsOneWidget);
    expect(find.text('Kemasan robek saat diterima'), findsOneWidget);

    await tester.tap(find.text('Kemasan robek saat diterima'));
    await tester.pumpAndSettle();

    expect(find.text('Terima Solusi'), findsOneWidget);
    expect(find.text('Tolak Solusi'), findsOneWidget);
  });

  testWidgets('Seller complaints screen renders and opens propose action', (
    tester,
  ) async {
    final repo = _FakeComplaintRepository(
      items: [sampleComplaint],
      detail: sampleDetail,
    );
    await tester.pumpWidget(
      MaterialApp(home: KomplainTokoScreen(repository: repo)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Komplain Pesanan Toko'), findsOneWidget);
    await tester.tap(find.text('Kemasan robek saat diterima'));
    await tester.pumpAndSettle();

    expect(find.text('Ajukan Penyelesaian'), findsOneWidget);
  });

  testWidgets('Superadmin complaints screen shows summary & internal note', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = _FakeComplaintRepository(
      items: [sampleComplaint],
      detail: sampleDetail,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SuperAdminComplaintsScreen(repository: repo)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Manajemen Komplain & Mediasi'), findsOneWidget);
    expect(find.text('CMP-20261226-ABC123'), findsOneWidget);

    await tester.tap(find.text('Kemasan robek saat diterima'));
    await tester.pumpAndSettle();

    expect(find.text('INTERNAL ADMIN'), findsOneWidget);
    expect(find.text('Putuskan Komplain'), findsOneWidget);
  });

  testWidgets('Notification bell shows unread badge and opens feed', (
    tester,
  ) async {
    String? openedComplaintId;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            actions: [
              NotificationBellButton(
                repository: _FakeNotificationRepository(),
                onOpenComplaint: (id) => openedComplaintId = id,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.notifications_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Notifikasi In-App'), findsOneWidget);
    expect(
      find.text('Balasan Penjual di CMP-20261226-ABC123'),
      findsOneWidget,
    );
    await tester.tap(find.text('Balasan Penjual di CMP-20261226-ABC123'));
    await tester.pumpAndSettle();

    expect(openedComplaintId, 'cmp-1');
  });
}
