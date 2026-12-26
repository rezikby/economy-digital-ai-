import 'dart:typed_data';

import 'package:aplikasi_economy_digital_ai/presentation/superadmin/controllers/admin_complaints_controller.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_complaints_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_complaints_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('controller owns complaint filter and pagination state', () async {
    final repository = _MemoryComplaintsRepository();
    final controller = AdminComplaintsController(repository: repository);
    addTearDown(controller.dispose);

    await controller.load(
      nextStatus: 'WAITING_BUYER',
      nextSearch: ' CMP-100 ',
      nextOffset: 20,
    );

    expect(controller.status, 'WAITING_BUYER');
    expect(controller.search, ' CMP-100 ');
    expect(controller.offset, 20);
    expect(controller.isLoading, isFalse);
    expect(repository.lastFetch, (
      status: 'WAITING_BUYER',
      search: ' CMP-100 ',
      limit: 20,
      offset: 20,
    ));

    await controller.load(nextOffset: 40, searchQuery: 'pending');
    expect(controller.search, 'pending');
    expect(controller.offset, 40);
    expect(repository.lastFetch?.offset, 40);

    await controller.load(nextStatus: 'ALL');
    expect(controller.offset, 0);
    expect(repository.lastFetch?.status, 'ALL');
  });

  test(
    'controller exposes explicit repository errors and clears loading',
    () async {
      final repository = _MemoryComplaintsRepository()
        ..fetchError = const AdminComplaintsApiException(
          'Sesi admin sudah berakhir.',
        );
      final controller = AdminComplaintsController(repository: repository);
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.error.toString(), 'Sesi admin sudah berakhir.');
      expect(controller.isLoading, isFalse);
    },
  );

  testWidgets('admin reviews and records a complaint decision only', (
    WidgetTester tester,
  ) async {
    _useTallViewport(tester);
    final repository = _MemoryComplaintsRepository();
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('CMP-100'), findsOneWidget);
    expect(find.text('Barang rusak saat diterima'), findsOneWidget);

    await tester.tap(find.text('CMP-100'));
    await tester.pumpAndSettle();
    expect(find.text('Informasi laporan'), findsOneWidget);
    expect(find.text('Pesan dari pelapor'), findsOneWidget);
    expect(find.text('Pesanan terkait'), findsOneWidget);
    expect(
      find.textContaining('#ORD-1 · Diproses · Rp 120.000'),
      findsOneWidget,
    );
    expect(find.byType(Chip), findsNothing);

    final listView = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(ListView),
    );
    await tester.drag(listView, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.textContaining('tidak berubah otomatis'), findsOneWidget);

    final decideButton = find.text('Catat keputusan').last;
    await tester.ensureVisible(decideButton);
    await tester.tap(decideButton);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Refund disetujui dan harus diproses manual.',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Simpan keputusan'),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.decisions, [
      ('complaint-1', 'REFUND', 'Refund disetujui dan harus diproses manual.'),
    ]);
    expect(repository.orderWasModified, isFalse);
    expect(repository.complaint.status, 'RESOLVED');
  });

  testWidgets('admin can add an internal note separately from a public reply', (
    WidgetTester tester,
  ) async {
    _useTallViewport(tester);
    final repository = _MemoryComplaintsRepository();
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CMP-100'));
    await tester.pumpAndSettle();

    final listView = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(ListView),
    );
    await tester.drag(listView, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'Hubungi penjual sebelum memberi keputusan.',
    );
    final saveNoteButton = find.text('Simpan catatan');
    await tester.scrollUntilVisible(
      saveNoteButton,
      250,
      scrollable: find
          .descendant(
            of: find.byType(Dialog),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(saveNoteButton);
    await tester.pumpAndSettle();

    expect(repository.messages.single.isInternal, isTrue);
    expect(
      repository.messages.single.body,
      'Hubungi penjual sebelum memberi keputusan.',
    );
  });

  testWidgets('complaint table stays usable on a narrow screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _MemoryComplaintsRepository();

    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('CMP-100'), findsOneWidget);
    expect(find.text('Barang rusak saat diterima'), findsOneWidget);
    expect(find.text('Muat ulang'), findsNothing);
    expect(find.byType(Chip), findsNothing);
    expect(
      tester
          .widget<SingleChildScrollView>(
            find.byKey(const ValueKey('complaint_table_scroll')),
          )
          .scrollDirection,
      Axis.horizontal,
    );

    await tester.tap(find.text('Semua'));
    await tester.pumpAndSettle();
    expect(repository.lastFetch?.status, 'ALL');
  });
}

void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1100, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
}

Widget _app(_MemoryComplaintsRepository repository) => MaterialApp(
  home: Scaffold(
    body: SuperAdminComplaintsScreen(
      backendApiUrl: 'http://localhost:8000',
      accessTokenProvider: () => 'admin-token',
      repository: repository,
    ),
  ),
);

class _MemoryComplaintsRepository implements AdminComplaintsRepository {
  _MemoryComplaintsRepository()
    : complaint = AdminComplaint(
        data: {
          'id': 'complaint-1',
          'ticket_number': 'CMP-100',
          'title': 'Barang rusak saat diterima',
          'description': 'Kemasan rusak dan sebagian barang pecah.',
          'category': 'DAMAGED',
          'status': 'OPEN',
          'created_at': '2026-05-01T10:00:00+00:00',
          'sla_due_at': '2026-05-03T10:00:00+00:00',
          'buyer': {'full_name': 'Budi Pembeli'},
          'seller': {'full_name': 'Toko Contoh'},
          'order': {
            'order_number': 'ORD-1',
            'status': 'processing',
            'total': 120000,
          },
        },
        messages: const [],
        events: const [],
        attachments: const [],
      );

  AdminComplaint complaint;
  final List<({String body, bool isInternal})> messages = [];
  final List<(String, String, String)> decisions = [];
  bool orderWasModified = false;
  Object? fetchError;
  ({String status, String? search, int limit, int offset})? lastFetch;

  @override
  String get backendApiUrl => 'http://localhost:8000';

  @override
  String? Function() get accessTokenProvider =>
      () => 'admin-token';

  @override
  Future<AdminComplaintsPage> fetch({
    String status = 'OPEN',
    String? search,
    int limit = 20,
    int offset = 0,
  }) async {
    lastFetch = (status: status, search: search, limit: limit, offset: offset);
    if (fetchError != null) throw fetchError!;
    final matches = status == 'ALL' || complaint.status == status
        ? [complaint]
        : <AdminComplaint>[];
    return AdminComplaintsPage(
      items: matches.skip(offset).take(limit).toList(),
      total: matches.length,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<AdminComplaint> detail(String complaintId) async => complaint;

  @override
  Future<Map<String, dynamic>> startReview(String complaintId) async {
    complaint = _updateComplaint({'status': 'UNDER_REVIEW'});
    return {'status': complaint.status};
  }

  @override
  Future<Map<String, dynamic>> setStatus({
    required String complaintId,
    required String status,
    String? note,
  }) async {
    complaint = _updateComplaint({'status': status});
    return {'status': complaint.status};
  }

  @override
  Future<Map<String, dynamic>> addMessage({
    required String complaintId,
    required String body,
    required bool isInternal,
  }) async {
    messages.add((body: body, isInternal: isInternal));
    return {'status': complaint.status};
  }

  @override
  Future<Map<String, dynamic>> decide({
    required String complaintId,
    required String resolutionType,
    required String note,
  }) async {
    decisions.add((complaintId, resolutionType, note));
    complaint = _updateComplaint({
      'status': resolutionType == 'REJECT' ? 'REJECTED' : 'RESOLVED',
      'decision_resolution_type': resolutionType,
      'decision_note': note,
    });
    return {'status': complaint.status};
  }

  @override
  Future<Map<String, dynamic>> close({
    required String complaintId,
    String? note,
  }) async {
    complaint = _updateComplaint({'status': 'CLOSED'});
    return {'status': complaint.status};
  }

  @override
  Future<Uint8List> downloadAttachment({
    required String complaintId,
    required String attachmentId,
  }) async => Uint8List(0);

  AdminComplaint _updateComplaint(Map<String, dynamic> changes) =>
      AdminComplaint(
        data: {...complaint.data, ...changes},
        messages: complaint.messages,
        events: complaint.events,
        attachments: complaint.attachments,
      );
}
