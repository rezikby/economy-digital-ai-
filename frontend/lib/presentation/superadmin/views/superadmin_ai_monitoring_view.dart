import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../admin_ui_theme.dart';
import '../controllers/admin_ai_monitoring_controller.dart';
import '../models/admin_search_index.dart';
import '../repositories/admin_ai_monitoring_repository.dart';

const _monitorPrimary = SuperAdminUiTheme.primary;
const _monitorText = SuperAdminUiTheme.textPrimary;
const _monitorSecondary = SuperAdminUiTheme.textSecondary;
const _monitorBorder = SuperAdminUiTheme.border;
const _monitorDanger = SuperAdminUiTheme.danger;
const _monitorSuccess = SuperAdminUiTheme.success;

class SuperAdminAiMonitoringView extends StatelessWidget {
  const SuperAdminAiMonitoringView({super.key, required this.controller});

  final AdminAiMonitoringController controller;

  @override
  Widget build(BuildContext context) {
    final snapshot = controller.snapshot;
    final horizontalPadding = MediaQuery.sizeOf(context).width < 700
        ? 14.0
        : 24.0;
    if (snapshot != null) {
      AdminSearchIndexScope.update(context, 'Monitoring AI', [
        for (final entry in snapshot.summary.entries)
          AdminSearchEntry(
            section: 'Monitoring AI',
            title: entry.key,
            subtitle: entry.value.toString(),
          ),
        for (final agent in snapshot.agents)
          AdminSearchEntry.fromMap(
            section: 'Monitoring AI',
            data: agent,
            titleFields: const ['name', 'agent_name', 'agent_id', 'id'],
          ),
        for (final task in snapshot.recentTasks)
          AdminSearchEntry.fromMap(
            section: 'Monitoring AI',
            data: task,
            titleFields: const ['title', 'task_name', 'id', 'task_id'],
          ),
        for (final log in snapshot.recentToolLogs)
          AdminSearchEntry.fromMap(
            section: 'Monitoring AI',
            data: log,
            titleFields: const ['tool_name', 'name', 'id', 'tool_id'],
          ),
        for (final log in snapshot.recentAuditLogs)
          AdminSearchEntry.fromMap(
            section: 'Monitoring AI',
            data: log,
            titleFields: const ['action', 'event', 'id'],
          ),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            22,
            horizontalPadding,
            16,
          ),
          child: _buildHeader(context),
        ),
        if (controller.isLoading && snapshot != null)
          const LinearProgressIndicator(minHeight: 2),
        if (controller.error != null && snapshot != null)
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              12,
              horizontalPadding,
              0,
            ),
            child: _MonitorError(
              message: controller.error.toString(),
              onRetry: controller.load,
            ),
          ),
        Expanded(
          child: controller.isLoading && snapshot == null
              ? const Center(child: CircularProgressIndicator())
              : controller.error != null && snapshot == null
              ? Center(
                  child: _MonitorError(
                    message: controller.error.toString(),
                    onRetry: controller.load,
                  ),
                )
              : snapshot == null
              ? const SizedBox.shrink()
              : _buildSnapshot(snapshot, horizontalPadding: horizontalPadding),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 700;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Monitoring AI',
          style: TextStyle(
            color: _monitorText,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Pantau status task, agent, aktivitas tool, dan audit AI.',
          style: TextStyle(
            color: _monitorSecondary,
            fontSize: isCompact ? 12 : 14,
          ),
        ),
      ],
    );
  }

  Widget _buildSnapshot(
    AdminAiMonitoringSnapshot snapshot, {
    required double horizontalPadding,
  }) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(horizontalPadding, 8, horizontalPadding, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildMetrics(snapshot.summary),
        const SizedBox(height: 20),
        _buildAgents(snapshot.agents),
        const SizedBox(height: 20),
        _buildRecentTasks(snapshot.recentTasks),
        const SizedBox(height: 20),
        _buildToolLogs(snapshot.recentToolLogs),
        const SizedBox(height: 20),
        _buildAuditLogs(snapshot.recentAuditLogs),
      ],
    ),
  );

  Widget _buildMetrics(Map<String, int> summary) {
    final values = [
      _MetricData(
        'Total task',
        summary['tasks_total'] ?? 0,
        'assets/images/icons/task_total.svg',
      ),
      _MetricData(
        'Dalam antrean',
        summary['tasks_queued'] ?? 0,
        'assets/images/icons/task_antrean.svg',
      ),
      _MetricData(
        'Sedang berjalan',
        summary['tasks_running'] ?? 0,
        'assets/images/icons/task_berjalan.svg',
      ),
      _MetricData(
        'Menunggu persetujuan',
        summary['approvals_pending'] ?? 0,
        'assets/images/icons/task_persetujuan.svg',
      ),
      _MetricData(
        'Task gagal/escalated',
        summary['tasks_failed'] ?? 0,
        'assets/images/icons/task_gagal.svg',
        color: _monitorDanger,
      ),
      _MetricData(
        'Task selesai',
        summary['tasks_completed'] ?? 0,
        'assets/images/icons/task_selesai.svg',
        color: _monitorSuccess,
      ),
      _MetricData(
        'Agent aktif',
        summary['agents_active'] ?? 0,
        'assets/images/icons/agent_aktif.svg',
      ),
      _MetricData(
        'Total agent',
        summary['agents_total'] ?? 0,
        'assets/images/icons/agent_total.svg',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000
            ? 4
            : constraints.maxWidth >= 620
            ? 2
            : 1;
        final width = (constraints.maxWidth - ((columns - 1) * 16)) / columns;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final metric in values)
              SizedBox(
                width: width,
                child: _MetricCard(metric: metric),
              ),
          ],
        );
      },
    );
  }

  Widget _buildAgents(List<Map<String, dynamic>> agents) => _MonitorSection(
    title: 'Agent AI',
    subtitle: '${agents.length} agent ditampilkan',
    emptyMessage: 'Belum ada data agent AI.',
    isEmpty: agents.isEmpty,
    children: [for (final agent in agents) _AgentRow(agent: agent)],
  );

  Widget _buildRecentTasks(List<Map<String, dynamic>> tasks) => _MonitorSection(
    title: 'Task terbaru',
    subtitle: 'Maksimal 20 task terakhir',
    emptyMessage: 'Belum ada task AI.',
    isEmpty: tasks.isEmpty,
    children: [for (final task in tasks) _TaskRow(task: task)],
  );

  Widget _buildToolLogs(List<Map<String, dynamic>> logs) => _MonitorSection(
    title: 'Aktivitas tool',
    subtitle: 'Maksimal 20 pemanggilan tool terakhir',
    emptyMessage: 'Belum ada aktivitas tool yang tercatat.',
    isEmpty: logs.isEmpty,
    children: [for (final log in logs) _ToolLogRow(log: log)],
  );

  Widget _buildAuditLogs(List<Map<String, dynamic>> logs) => _MonitorSection(
    title: 'Audit AI terbaru',
    subtitle: 'Maksimal 20 aktivitas audit terakhir',
    emptyMessage: 'Belum ada audit AI yang tercatat.',
    isEmpty: logs.isEmpty,
    children: [for (final log in logs) _AuditLogRow(log: log)],
  );
}

class _MetricData {
  const _MetricData(this.label, this.value, this.iconAsset, {this.color});

  final String label;
  final int value;
  final String iconAsset;
  final Color? color;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric});

  final _MetricData metric;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: SuperAdminUiTheme.surface,
      border: Border.all(color: _monitorBorder),
      borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
    ),
    child: Row(
      children: [
        SvgPicture.asset(
          metric.iconAsset,
          width: 32,
          height: 32,
          semanticsLabel: metric.label,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                metric.label,
                style: const TextStyle(
                  color: _monitorSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${metric.value}',
                style: TextStyle(
                  color: metric.color ?? _monitorText,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _MonitorSection extends StatelessWidget {
  const _MonitorSection({
    required this.title,
    required this.subtitle,
    required this.emptyMessage,
    required this.isEmpty,
    required this.children,
  });

  final String title;
  final String subtitle;
  final String emptyMessage;
  final bool isEmpty;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: SuperAdminUiTheme.surface,
      border: Border.all(color: _monitorBorder),
      borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _monitorText,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(color: _monitorSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _monitorBorder),
        if (isEmpty)
          Padding(
            padding: const EdgeInsets.all(18),
            child: Text(
              emptyMessage,
              style: const TextStyle(color: _monitorSecondary, fontSize: 13),
            ),
          )
        else
          Material(
            color: Colors.transparent,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < children.length; index++) ...[
                  if (index > 0)
                    const Divider(height: 1, color: _monitorBorder),
                  children[index],
                ],
              ],
            ),
          ),
      ],
    ),
  );
}

class _AgentRow extends StatelessWidget {
  const _AgentRow({required this.agent});

  final Map<String, dynamic> agent;

  @override
  Widget build(BuildContext context) {
    final status = '${agent['status'] ?? 'UNKNOWN'}'.toUpperCase();
    return ListTile(
      dense: true,
      title: Text(
        '${agent['name'] ?? 'Agent tanpa nama'}',
        style: const TextStyle(
          color: _monitorText,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        [
          '${agent['agent_type'] ?? 'Tipe tidak tersedia'}',
          if (agent['description'] is String &&
              (agent['description'] as String).trim().isNotEmpty)
            (agent['description'] as String).trim(),
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: _StatusTag(
        label: _agentStatusLabel(status),
        color: _agentStatusColor(status),
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task});

  final Map<String, dynamic> task;

  @override
  Widget build(BuildContext context) {
    final agent = task['agent'] is Map<String, dynamic>
        ? task['agent'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final status = '${task['status'] ?? 'UNKNOWN'}'.toUpperCase();
    final error = task['error_message'];
    return ExpansionTile(
      key: ValueKey('ai_monitor_task_${task['id']}'),
      leading: _taskIcon(status),
      title: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            _displayAction('${task['task_type'] ?? 'Task AI'}'),
            style: const TextStyle(
              color: _monitorText,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          _StatusTag(
            label: _taskStatusLabel(status),
            color: _taskStatusColor(status),
          ),
        ],
      ),
      subtitle: Text(
        '${agent['name'] ?? 'Agent tidak diketahui'} · ${_formatDate(task['created_at'])}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      children: [
        _DataField(label: 'Task ID', value: task['id']),
        _DataField(label: 'Agent', value: agent['name'] ?? task['agent_id']),
        _DataField(label: 'Jenis task', value: task['task_type']),
        _DataField(
          label: 'Memerlukan persetujuan',
          value: task['requires_approval'] == true ? 'Ya' : 'Tidak',
        ),
        _DataField(label: 'Dibuat', value: task['created_at']),
        _DataField(label: 'Mulai', value: task['started_at']),
        _DataField(label: 'Selesai', value: task['finished_at']),
        if (error is String && error.isNotEmpty)
          _DataField(label: 'Pesan error', value: error, color: _monitorDanger),
      ],
    );
  }

  Widget _taskIcon(String status) {
    final iconAsset = _taskIconAsset(status);
    return iconAsset == null
        ? Icon(Iconsax.cpu, color: _taskStatusColor(status))
        : SvgPicture.asset(
            iconAsset,
            width: 32,
            height: 32,
            semanticsLabel: _taskStatusLabel(status),
          );
  }
}

class _ToolLogRow extends StatelessWidget {
  const _ToolLogRow({required this.log});

  final Map<String, dynamic> log;

  @override
  Widget build(BuildContext context) {
    final succeeded = log['success'] == true;
    final taskId = _display(log['task_id']);
    return ListTile(
      dense: true,
      leading: Icon(
        succeeded ? Iconsax.tick_circle : Iconsax.danger,
        color: succeeded ? _monitorSuccess : _monitorDanger,
      ),
      title: Text(
        _displayAction('${log['tool_name'] ?? 'Tool'}'),
        style: const TextStyle(
          color: _monitorText,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        'Task ${_shortId(taskId)} · ${_formatDate(log['created_at'])}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        log['duration_ms'] is num ? '${log['duration_ms']} ms' : '—',
        style: const TextStyle(color: _monitorSecondary, fontSize: 12),
      ),
    );
  }
}

class _AuditLogRow extends StatelessWidget {
  const _AuditLogRow({required this.log});

  final Map<String, dynamic> log;

  @override
  Widget build(BuildContext context) {
    final action = '${log['action'] ?? 'Aktivitas AI'}';
    final actor = log['actor_type'] ?? log['actor_role'] ?? log['actor_id'];
    final approvalNeeded = log['requires_approval'] == true;
    return ExpansionTile(
      key: ValueKey('ai_monitor_audit_${log['id']}'),
      leading: approvalNeeded
          ? SvgPicture.asset(
              'assets/images/icons/task_persetujuan.svg',
              width: 32,
              height: 32,
              semanticsLabel: 'Memerlukan persetujuan',
            )
          : const Icon(Iconsax.clock, color: _monitorPrimary),
      title: Text(
        _displayAction(action),
        style: const TextStyle(
          color: _monitorText,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        '${_display(actor)} · ${_formatDate(log['created_at'])}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      children: [
        _DataField(label: 'Aktor', value: actor),
        _DataField(label: 'Jenis entitas', value: log['entity_type']),
        _DataField(label: 'ID entitas', value: log['entity_id']),
        _DataField(
          label: 'Memerlukan persetujuan',
          value: approvalNeeded ? 'Ya' : 'Tidak',
        ),
        _DataField(label: 'Detail', value: log['details']),
        _DataField(label: 'Hasil', value: log['result']),
      ],
    );
  }
}

class _DataField extends StatelessWidget {
  const _DataField({required this.label, required this.value, this.color});

  final String label;
  final Object? value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final labelWidget = Text(
          label,
          style: const TextStyle(
            color: _monitorSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        );
        final valueWidget = SelectableText(
          _formatValue(value),
          style: TextStyle(
            color: color ?? _monitorText,
            fontSize: 12,
            height: 1.4,
            fontFamily: 'monospace',
          ),
        );
        if (constraints.maxWidth < 520) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [labelWidget, const SizedBox(height: 4), valueWidget],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 150, child: labelWidget),
            const SizedBox(width: 10),
            Expanded(child: valueWidget),
          ],
        );
      },
    ),
  );
}

class _StatusTag extends StatelessWidget {
  const _StatusTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
  );
}

class _MonitorError extends StatelessWidget {
  const _MonitorError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(24),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: SuperAdminUiTheme.dangerSoft,
      border: Border.all(color: SuperAdminUiTheme.dangerBorder),
      borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _monitorDanger, fontSize: 13),
        ),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: onRetry, child: const Text('Coba lagi')),
      ],
    ),
  );
}

String _display(Object? value) {
  if (value == null) return '—';
  final text = value.toString().trim();
  return text.isEmpty ? '—' : text;
}

String _formatValue(Object? value) {
  if (value == null) return '—';
  if (value is Map || value is List) {
    return const JsonEncoder.withIndent('  ').convert(value);
  }
  return _display(value);
}

String _displayAction(String action) => action
    .split('_')
    .where((word) => word.isNotEmpty)
    .map((word) => '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}')
    .join(' ');

String _formatDate(Object? value) {
  if (value is! String) return _display(value);
  final date = DateTime.tryParse(value);
  if (date == null) return value;
  final local = date.toLocal();
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${twoDigits(local.day)}/${twoDigits(local.month)}/${local.year} '
      '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
}

String _shortId(String value) => value.length <= 18
    ? value
    : '${value.substring(0, 8)}…${value.substring(value.length - 6)}';

String _taskStatusLabel(String status) => switch (status) {
  'QUEUED' => 'Dalam antrean',
  'RUNNING' => 'Berjalan',
  'WAITING_APPROVAL' => 'Menunggu persetujuan',
  'COMPLETED' => 'Selesai',
  'FAILED' => 'Gagal',
  'REJECTED' => 'Ditolak',
  'PAUSED' => 'Dijeda',
  'STOPPED' => 'Dihentikan',
  'ESCALATED' => 'Perlu penanganan',
  _ => status,
};

String? _taskIconAsset(String status) => switch (status) {
  'QUEUED' => 'assets/images/icons/task_antrean.svg',
  'RUNNING' => 'assets/images/icons/task_berjalan.svg',
  'WAITING_APPROVAL' => 'assets/images/icons/task_persetujuan.svg',
  'COMPLETED' => 'assets/images/icons/task_selesai.svg',
  'FAILED' || 'ESCALATED' => 'assets/images/icons/task_gagal.svg',
  _ => null,
};

Color _taskStatusColor(String status) => switch (status) {
  'COMPLETED' => _monitorSuccess,
  'FAILED' || 'ESCALATED' => _monitorDanger,
  'RUNNING' || 'QUEUED' => _monitorPrimary,
  _ => SuperAdminUiTheme.warning,
};

String _agentStatusLabel(String status) => switch (status) {
  'ACTIVE' => 'Aktif',
  'PAUSED' => 'Dijeda',
  'STOPPED' => 'Berhenti',
  _ => status,
};

Color _agentStatusColor(String status) => switch (status) {
  'ACTIVE' => _monitorSuccess,
  'STOPPED' => _monitorDanger,
  _ => SuperAdminUiTheme.warning,
};
