import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../admin_ui_theme.dart';
import '../controllers/admin_ai_approvals_controller.dart';
import '../models/admin_search_index.dart';
import '../repositories/admin_ai_approvals_repository.dart';

const _approvalPrimary = SuperAdminUiTheme.primary;
const _approvalText = SuperAdminUiTheme.textPrimary;
const _approvalSecondary = SuperAdminUiTheme.textSecondary;
const _approvalBorder = SuperAdminUiTheme.border;
const _approvalDanger = SuperAdminUiTheme.danger;
const _approvalSuccess = SuperAdminUiTheme.success;

class SuperAdminAiApprovalsView extends StatelessWidget {
  const SuperAdminAiApprovalsView({super.key, required this.controller});

  final AdminAiApprovalsController controller;

  static const _statusFilters = [
    ('PENDING', 'Menunggu'),
    ('ALL', 'Semua'),
    ('APPROVED', 'Disetujui'),
    ('REJECTED', 'Ditolak'),
    ('EXPIRED', 'Kedaluwarsa'),
  ];

  Future<void> _decide(
    BuildContext context,
    AdminAiApproval approval, {
    required bool approve,
  }) async {
    final result = await showDialog<_ApprovalDecisionResult>(
      context: context,
      builder: (dialogContext) => _ApprovalDecisionDialog(approve: approve),
    );
    if (result == null || !context.mounted) return;
    final message = await controller.decide(
      approval,
      approve: approve,
      decisionNote: result.note,
    );
    if (message == null || !context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final page = controller.page;
    final horizontalPadding = MediaQuery.sizeOf(context).width < 700
        ? 14.0
        : 24.0;
    if (page != null) {
      AdminSearchIndexScope.update(context, 'Persetujuan AI', [
        for (final approval in page.items)
          AdminSearchEntry(
            section: 'Persetujuan AI',
            title: approval.action,
            subtitle: '${approval.status} · ${approval.riskLevel}',
            searchableValues: [
              approval.id,
              approval.taskId,
              approval.approverId,
              approval.decisionNote,
              jsonEncode(approval.payload),
              jsonEncode(approval.task),
            ],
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
        Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: _buildToolbar(page),
        ),
        if (controller.isLoading && page != null)
          const LinearProgressIndicator(minHeight: 2),
        if (controller.error != null && page != null)
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              12,
              horizontalPadding,
              0,
            ),
            child: _ErrorBanner(
              message: controller.error.toString(),
              onRetry: controller.load,
            ),
          ),
        Expanded(
          child: controller.isLoading && page == null
              ? const Center(child: CircularProgressIndicator())
              : controller.error != null && page == null
              ? Center(
                  child: _ErrorBanner(
                    message: controller.error.toString(),
                    onRetry: controller.load,
                  ),
                )
              : page == null || page.items.isEmpty
              ? _EmptyApprovals(status: controller.status)
              : _buildList(page, horizontalPadding),
        ),
        if (page != null && page.total > 0)
          _buildPagination(page, horizontalPadding),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 700;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Persetujuan AI',
          style: TextStyle(
            color: _approvalText,
            fontSize: 22,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Tinjau detail dan risiko sebelum task AI masuk antrean.',
          style: TextStyle(
            color: _approvalSecondary,
            fontSize: isCompact ? 12 : 14,
          ),
        ),
      ],
    );
  }

  Widget _buildToolbar(AdminAiApprovalsPage? page) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: SuperAdminUiTheme.surface,
      border: Border.all(color: _approvalBorder),
      borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
    ),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 8,
      children: [
        DropdownButton<String>(
          value: controller.status,
          onChanged: controller.isLoading
              ? null
              : (value) {
                  if (value != null) controller.load(status: value);
                },
          items: [
            for (final (value, label) in _statusFilters)
              DropdownMenuItem(value: value, child: Text(label)),
          ],
        ),
        if (page != null)
          Text(
            'Total: ${page.total}',
            style: const TextStyle(
              color: _approvalSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
      ],
    ),
  );

  Widget _buildList(AdminAiApprovalsPage page, double horizontalPadding) =>
      ListView.separated(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          12,
          horizontalPadding,
          20,
        ),
        itemCount: page.items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) => _ApprovalCard(
          approval: page.items[index],
          isBusy: controller.busyApprovalId == page.items[index].id,
          onDecide: (approve) =>
              _decide(context, page.items[index], approve: approve),
        ),
      );

  Widget _buildPagination(AdminAiApprovalsPage page, double horizontalPadding) {
    final first = page.offset + 1;
    final last = (page.offset + page.items.length).clamp(0, page.total);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: 12,
      ),
      decoration: const BoxDecoration(
        color: SuperAdminUiTheme.surface,
        border: Border(top: BorderSide(color: _approvalBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Menampilkan $first–$last dari ${page.total} task',
              style: const TextStyle(color: _approvalSecondary, fontSize: 12),
            ),
          ),
          IconButton(
            tooltip: 'Halaman sebelumnya',
            onPressed: page.offset > 0 && !controller.isLoading
                ? () => controller.load(
                    offset: (page.offset - AdminAiApprovalsController.pageSize)
                        .clamp(0, page.total),
                  )
                : null,
            icon: const Icon(Iconsax.arrow_left_2),
          ),
          IconButton(
            tooltip: 'Halaman berikutnya',
            onPressed:
                page.offset + page.items.length < page.total &&
                    !controller.isLoading
                ? () => controller.load(
                    offset: page.offset + AdminAiApprovalsController.pageSize,
                  )
                : null,
            icon: const Icon(Iconsax.arrow_right_3),
          ),
        ],
      ),
    );
  }
}

class _ApprovalDecisionResult {
  const _ApprovalDecisionResult(this.note);

  final String? note;
}

class _ApprovalDecisionDialog extends StatefulWidget {
  const _ApprovalDecisionDialog({required this.approve});

  final bool approve;

  @override
  State<_ApprovalDecisionDialog> createState() =>
      _ApprovalDecisionDialogState();
}

class _ApprovalDecisionDialogState extends State<_ApprovalDecisionDialog> {
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.approve ? 'Setujui task AI?' : 'Tolak task AI?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.approve
              ? 'Task akan masuk antrean QUEUED. Persetujuan ini belum berarti aksinya sudah dijalankan.'
              : 'Task akan ditandai ditolak dan tidak masuk antrean eksekusi.',
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _noteController,
          maxLength: 1000,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Catatan keputusan (opsional)',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Batal'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: widget.approve ? _approvalPrimary : _approvalDanger,
        ),
        onPressed: () {
          final note = _noteController.text.trim();
          Navigator.of(
            context,
          ).pop(_ApprovalDecisionResult(note.isEmpty ? null : note));
        },
        child: Text(widget.approve ? 'Setujui & antrekan' : 'Tolak task'),
      ),
    ],
  );
}

class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard({
    required this.approval,
    required this.isBusy,
    required this.onDecide,
  });

  final AdminAiApproval approval;
  final bool isBusy;
  final ValueChanged<bool> onDecide;

  @override
  Widget build(BuildContext context) {
    final task = approval.task;
    final agent = task['agent'] is Map<String, dynamic>
        ? task['agent'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final requester = task['requester'] is Map<String, dynamic>
        ? task['requester'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final requesterName =
        requester['full_name'] ?? requester['email'] ?? task['requested_by'];
    final risk = approval.riskLevel.toUpperCase();
    final riskColor = switch (risk) {
      'HIGH' => _approvalDanger,
      'LOW' => _approvalSuccess,
      _ => SuperAdminUiTheme.warning,
    };

    return Material(
      color: SuperAdminUiTheme.surface,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: _approvalBorder),
        borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: ValueKey('ai_approval_${approval.id}'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        leading: SvgPicture.asset(
          'assets/images/icons/task_persetujuan.svg',
          width: 32,
          height: 32,
          semanticsLabel: 'Task menunggu persetujuan',
        ),
        title: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              _displayAction(approval.action),
              style: const TextStyle(
                color: _approvalText,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            _ApprovalTag(
              label: _statusLabel(approval.status),
              color: _statusColor(approval.status),
            ),
            _ApprovalTag(label: 'Risiko $risk', color: riskColor),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '${_displayDate(approval.createdAt)} · Task ${_shortId(approval.taskId)} · Peminta: ${_display(requesterName)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _approvalSecondary, fontSize: 12),
          ),
        ),
        children: [
          const Divider(height: 1, color: _approvalBorder),
          const SizedBox(height: 10),
          _DetailField(label: 'Jenis task', value: task['task_type']),
          _DetailField(label: 'Status task', value: task['status']),
          _DetailField(label: 'Agent AI', value: agent['name']),
          _DetailField(label: 'Peminta', value: requesterName),
          _DetailField(label: 'Dibuat', value: approval.createdAt),
          _DetailField(label: 'Risiko', value: approval.riskLevel),
          _DetailField(label: 'Aksi', value: approval.action),
          _DetailField(label: 'Payload aksi', value: approval.payload),
          _DetailField(label: 'Input task', value: task['input']),
          if (approval.decisionNote != null)
            _DetailField(
              label: 'Catatan keputusan',
              value: approval.decisionNote,
            ),
          if (approval.status == 'PENDING' && approval.canDecide) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: isBusy ? null : () => onDecide(false),
                    child: const Text('Tolak'),
                  ),
                  FilledButton.icon(
                    onPressed: isBusy ? null : () => onDecide(true),
                    icon: const Icon(Iconsax.tick_circle, size: 18),
                    label: const Text('Setujui & antrekan'),
                  ),
                ],
              ),
            ),
          ] else if (approval.status == 'PENDING' && !approval.canDecide)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Persetujuan ini ditugaskan kepada admin lain.',
                  style: TextStyle(color: _approvalSecondary, fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DetailField extends StatelessWidget {
  const _DetailField({required this.label, required this.value});

  final String label;
  final Object? value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final display = value is Map || value is List
            ? const JsonEncoder.withIndent('  ').convert(value)
            : _display(value);
        final labelWidget = Text(
          label,
          style: const TextStyle(
            color: _approvalSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        );
        final valueWidget = SelectableText(
          display,
          style: const TextStyle(
            color: _approvalText,
            fontSize: 12,
            height: 1.45,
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
            SizedBox(width: 135, child: labelWidget),
            const SizedBox(width: 12),
            Expanded(child: valueWidget),
          ],
        );
      },
    ),
  );
}

class _ApprovalTag extends StatelessWidget {
  const _ApprovalTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
  );
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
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
          style: const TextStyle(color: _approvalDanger, fontSize: 13),
        ),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: onRetry, child: const Text('Coba lagi')),
      ],
    ),
  );
}

class _EmptyApprovals extends StatelessWidget {
  const _EmptyApprovals({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final message = status == 'PENDING'
        ? 'Belum ada task AI yang menunggu persetujuan.'
        : 'Tidak ada persetujuan AI untuk filter ini.';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SvgPicture.asset(
              'assets/images/icons/task_persetujuan.svg',
              width: 42,
              height: 42,
              semanticsLabel: 'Antrean persetujuan kosong',
            ),
            const SizedBox(height: 12),
            const Text(
              'Antrean persetujuan kosong',
              style: TextStyle(
                color: _approvalText,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _approvalSecondary, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

String _display(Object? value) {
  if (value == null) return '—';
  if (value is Map || value is List) return jsonEncode(value);
  final text = value.toString().trim();
  return text.isEmpty ? '—' : text;
}

String _displayAction(String action) => action
    .split('_')
    .where((word) => word.isNotEmpty)
    .map((word) => '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}')
    .join(' ');

String _displayDate(String value) {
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

String _statusLabel(String status) => switch (status) {
  'PENDING' => 'Menunggu',
  'APPROVED' => 'Disetujui',
  'REJECTED' => 'Ditolak',
  'EXPIRED' => 'Kedaluwarsa',
  _ => status,
};

Color _statusColor(String status) => switch (status) {
  'APPROVED' => _approvalSuccess,
  'REJECTED' || 'EXPIRED' => _approvalDanger,
  _ => SuperAdminUiTheme.warning,
};
