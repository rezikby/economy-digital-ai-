import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_ai_approvals_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_ai_approvals_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'admin approves pending task into queue without claiming execution',
    (WidgetTester tester) async {
      _useTallViewport(tester);
      final repository = _MemoryAiApprovalsRepository();
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();

      expect(find.text('Muat ulang'), findsNothing);
      expect(find.text('Create Order'), findsOneWidget);
      expect(find.byType(SvgPicture), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ai_approval_approval-1')));
      await tester.pumpAndSettle();
      expect(find.text('Risiko'), findsOneWidget);
      expect(find.textContaining('order_id'), findsOneWidget);

      final approveCardButton = find.text('Setujui & antrekan').first;
      await tester.ensureVisible(approveCardButton);
      await tester.tap(approveCardButton);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('belum berarti aksinya sudah dijalankan'),
        findsOneWidget,
      );
      final approveDialogButton = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Setujui & antrekan'),
      );
      await tester.ensureVisible(approveDialogButton);
      await tester.tap(approveDialogButton);
      await tester.pumpAndSettle();

      expect(repository.decisions, [('approval-1', 'approve', null)]);
      expect(repository.approvals.single.status, 'APPROVED');
      expect(repository.approvals.single.task['status'], 'QUEUED');
      expect(
        find.text(
          'Task disetujui dan masuk antrean. Eksekusi belum dikonfirmasi.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Belum ada task AI yang menunggu persetujuan.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('approval page fits a narrow screen without refresh control', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(_app(_MemoryAiApprovalsRepository()));
    await tester.pumpAndSettle();

    expect(find.text('Persetujuan AI'), findsOneWidget);
    expect(find.text('Create Order'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin can reject a pending task with a decision note', (
    WidgetTester tester,
  ) async {
    _useTallViewport(tester);
    final repository = _MemoryAiApprovalsRepository();
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai_approval_approval-1')));
    await tester.pumpAndSettle();

    final rejectCardButton = find.text('Tolak').first;
    await tester.ensureVisible(rejectCardButton);
    await tester.tap(rejectCardButton);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Risiko terlalu tinggi.');
    final rejectDialogButton = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Tolak task'),
    );
    await tester.ensureVisible(rejectDialogButton);
    await tester.tap(rejectDialogButton);
    await tester.pumpAndSettle();

    expect(repository.decisions, [
      ('approval-1', 'reject', 'Risiko terlalu tinggi.'),
    ]);
    expect(repository.approvals.single.status, 'REJECTED');
    expect(repository.approvals.single.task['status'], 'REJECTED');
  });

  testWidgets('assigned approval cannot be decided by another admin', (
    WidgetTester tester,
  ) async {
    _useTallViewport(tester);
    final repository = _MemoryAiApprovalsRepository(assignedToOtherAdmin: true);
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai_approval_approval-1')));
    await tester.pumpAndSettle();

    expect(
      find.text('Persetujuan ini ditugaskan kepada admin lain.'),
      findsOneWidget,
    );
    expect(find.text('Setujui & antrekan'), findsNothing);
    expect(find.text('Tolak'), findsNothing);
  });

  testWidgets('pagination and status filters retain their semantics', (
    WidgetTester tester,
  ) async {
    _useTallViewport(tester);
    final repository = _MemoryAiApprovalsRepository(approvalCount: 23);
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('Menampilkan 1–20 dari 23 task'), findsOneWidget);
    await tester.tap(find.byTooltip('Halaman berikutnya'));
    await tester.pumpAndSettle();
    expect(find.text('Menampilkan 21–23 dari 23 task'), findsOneWidget);
    expect(repository.fetches.last, ('PENDING', 20));

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semua').last);
    await tester.pumpAndSettle();

    expect(find.text('Menampilkan 1–20 dari 23 task'), findsOneWidget);
    expect(repository.fetches.last, ('ALL', 0));
  });
}

void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
}

Widget _app(_MemoryAiApprovalsRepository repository) => MaterialApp(
  home: Scaffold(
    body: SuperAdminAiApprovalsScreen(
      backendApiUrl: 'http://localhost:8000',
      accessTokenProvider: () => 'admin-token',
      repository: repository,
    ),
  ),
);

class _MemoryAiApprovalsRepository implements AdminAiApprovalsRepository {
  _MemoryAiApprovalsRepository({
    bool assignedToOtherAdmin = false,
    int approvalCount = 1,
  }) : approvals = List.generate(
         approvalCount,
         (index) => AdminAiApproval(
           id: 'approval-${index + 1}',
           taskId: 'task-${index + 1}',
           approverId: assignedToOtherAdmin ? 'another-admin' : null,
           action: 'create_order',
           riskLevel: 'MEDIUM',
           payload: {'order_id': 'order-${index + 1}'},
           status: 'PENDING',
           decisionNote: null,
           decidedBy: null,
           decidedAt: null,
           createdAt: '2026-12-26T10:00:00+00:00',
           canDecide: !assignedToOtherAdmin,
           task: {
             'task_type': 'order_create',
             'status': 'WAITING_APPROVAL',
             'agent': {'name': 'Order assistant'},
             'requester': {'full_name': 'Buyer Example'},
             'input': {'product': 'Rice'},
           },
         ),
       );

  final List<AdminAiApproval> approvals;
  final List<(String, int)> fetches = [];
  final List<(String, String, String?)> decisions = [];

  @override
  String get backendApiUrl => 'http://localhost:8000';

  @override
  String? Function() get accessTokenProvider =>
      () => 'admin-token';

  @override
  Future<AdminAiApprovalsPage> fetch({
    String status = 'PENDING',
    int limit = 20,
    int offset = 0,
  }) async {
    fetches.add((status, offset));
    final matching = approvals
        .where((approval) => status == 'ALL' || approval.status == status)
        .toList();
    return AdminAiApprovalsPage(
      items: matching.skip(offset).take(limit).toList(),
      total: matching.length,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<Map<String, dynamic>> decide({
    required String approvalId,
    required String decision,
    String? decisionNote,
  }) async {
    decisions.add((approvalId, decision, decisionNote));
    final index = approvals.indexWhere((approval) => approval.id == approvalId);
    final current = approvals[index];
    final isApproved = decision == 'approve';
    approvals[index] = AdminAiApproval(
      id: current.id,
      taskId: current.taskId,
      approverId: current.approverId,
      action: current.action,
      riskLevel: current.riskLevel,
      payload: current.payload,
      status: isApproved ? 'APPROVED' : 'REJECTED',
      decisionNote: decisionNote,
      decidedBy: 'admin-1',
      decidedAt: '2026-12-26T10:01:00+00:00',
      createdAt: current.createdAt,
      canDecide: current.canDecide,
      task: {...current.task, 'status': isApproved ? 'QUEUED' : 'REJECTED'},
    );
    return {
      'approval_status': isApproved ? 'APPROVED' : 'REJECTED',
      'task_status': isApproved ? 'QUEUED' : 'REJECTED',
    };
  }
}
