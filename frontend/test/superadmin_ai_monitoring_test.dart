import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_ai_monitoring_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_ai_monitoring_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows task and agent monitoring data', (
    WidgetTester tester,
  ) async {
    _useTallViewport(tester);
    final repository = _MemoryAiMonitoringRepository();
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('Muat ulang'), findsNothing);
    expect(find.text('Task gagal/escalated'), findsOneWidget);
    expect(find.byType(SvgPicture), findsAtLeastNWidgets(8));
    expect(find.text('Task monitor'), findsOneWidget);
    expect(find.text('Index Products'), findsOneWidget);
    expect(find.text('Gagal'), findsOneWidget);
    expect(find.text('Worker timeout'), findsNothing);

    final taskTile = find.byKey(const ValueKey('ai_monitor_task_task-1'));
    await tester.ensureVisible(taskTile);
    await tester.tap(taskTile);
    await tester.pumpAndSettle();
    expect(find.text('Worker timeout'), findsOneWidget);
    expect(find.text('Aktivitas tool'), findsOneWidget);
    expect(find.text('Audit AI terbaru'), findsOneWidget);
  });

  testWidgets('keeps monitoring content usable on a narrow screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final repository = _MemoryAiMonitoringRepository();
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('Monitoring AI'), findsOneWidget);
    expect(find.text('Agent AI'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows empty states when monitoring tables have no rows', (
    WidgetTester tester,
  ) async {
    _useTallViewport(tester);
    final repository = _MemoryAiMonitoringRepository(empty: true);
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada data agent AI.'), findsOneWidget);
    expect(find.text('Belum ada task AI.'), findsOneWidget);
    expect(
      find.text('Belum ada aktivitas tool yang tercatat.'),
      findsOneWidget,
    );
  });

  testWidgets('shows monitoring errors and can retry', (
    WidgetTester tester,
  ) async {
    _useTallViewport(tester);
    final repository = _MemoryAiMonitoringRepository(failFirstFetch: true);
    await tester.pumpWidget(_app(repository));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();

    expect(find.text('Exception: Monitoring unavailable'), findsOneWidget);
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(repository.fetchCount, 2);
    expect(find.text('Task monitor'), findsOneWidget);
  });
}

void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
}

Widget _app(_MemoryAiMonitoringRepository repository) => MaterialApp(
  home: Scaffold(
    body: SuperAdminAiMonitoringScreen(
      backendApiUrl: 'http://localhost:8000',
      accessTokenProvider: () => 'admin-token',
      repository: repository,
    ),
  ),
);

class _MemoryAiMonitoringRepository implements AdminAiMonitoringRepository {
  _MemoryAiMonitoringRepository({
    bool empty = false,
    this.failFirstFetch = false,
  }) : snapshot = AdminAiMonitoringSnapshot(
         summary: {
           'agents_total': empty ? 0 : 1,
           'agents_active': empty ? 0 : 1,
           'tasks_total': empty ? 0 : 1,
           'tasks_queued': 0,
           'tasks_running': 0,
           'tasks_waiting_approval': 0,
           'tasks_completed': 0,
           'tasks_failed': empty ? 0 : 1,
           'approvals_pending': 0,
         },
         agents: empty
             ? []
             : [
                 {
                   'id': 'agent-1',
                   'name': 'Task monitor',
                   'agent_type': 'monitor',
                   'description': 'Tracks product indexing',
                   'status': 'ACTIVE',
                 },
               ],
         recentTasks: empty
             ? []
             : [
                 {
                   'id': 'task-1',
                   'agent_id': 'agent-1',
                   'task_type': 'index_products',
                   'status': 'FAILED',
                   'error_message': 'Worker timeout',
                   'requires_approval': false,
                   'created_at': '2026-12-26T10:00:00+00:00',
                   'agent': {'name': 'Task monitor'},
                 },
               ],
         recentToolLogs: empty
             ? []
             : [
                 {
                   'id': 'tool-1',
                   'task_id': 'task-1',
                   'tool_name': 'search_products',
                   'success': true,
                   'duration_ms': 100,
                 },
               ],
         recentAuditLogs: empty
             ? []
             : [
                 {
                   'id': 1,
                   'action': 'task_failed',
                   'actor_type': 'SYSTEM',
                   'details': {'summary': 'Task failed'},
                 },
               ],
       );

  final AdminAiMonitoringSnapshot snapshot;
  final bool failFirstFetch;
  int fetchCount = 0;

  @override
  String get backendApiUrl => 'http://localhost:8000';

  @override
  String? Function() get accessTokenProvider =>
      () => 'admin-token';

  @override
  Future<AdminAiMonitoringSnapshot> fetch() async {
    fetchCount++;
    if (failFirstFetch && fetchCount == 1) {
      throw Exception('Monitoring unavailable');
    }
    return snapshot;
  }
}
