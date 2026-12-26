import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../admin_ui_theme.dart';
import '../controllers/admin_audit_logs_controller.dart';
import '../models/admin_search_index.dart';
import '../repositories/admin_audit_logs_repository.dart';

const _auditPrimary = SuperAdminUiTheme.primary;
const _auditText = SuperAdminUiTheme.textPrimary;
const _auditSecondary = SuperAdminUiTheme.textSecondary;
const _auditBorder = SuperAdminUiTheme.border;
const _auditSurface = SuperAdminUiTheme.surface;
const _auditDanger = SuperAdminUiTheme.danger;

class SuperAdminAuditLogView extends StatelessWidget {
  const SuperAdminAuditLogView({super.key, required this.controller});

  final AdminAuditLogsController controller;

  @override
  Widget build(BuildContext context) {
    final page = controller.page;
    final horizontalPadding = MediaQuery.sizeOf(context).width < 700
        ? 14.0
        : 24.0;
    if (page != null) {
      AdminSearchIndexScope.update(context, 'Audit Log', [
        for (final log in page.items)
          AdminSearchEntry.fromMap(
            section: 'Audit Log',
            data: log,
            titleFields: const [
              'action',
              'event',
              'event_type',
              'entity_type',
              'id',
            ],
            subtitleFields: const [
              'actor_email',
              'actor_name',
              'created_at',
              'status',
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
        if (page != null)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: _buildSummary(page),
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
              onRetry: () => controller.load(),
            ),
          ),
        Expanded(
          child: controller.isLoading && page == null
              ? const Center(child: CircularProgressIndicator())
              : controller.error != null && page == null
              ? Center(
                  child: _ErrorBanner(
                    message: controller.error.toString(),
                    onRetry: () => controller.load(),
                  ),
                )
              : page == null || page.items.isEmpty
              ? const _EmptyAuditLogs()
              : _buildLogList(page, horizontalPadding),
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
          'Audit Log',
          style: TextStyle(
            color: _auditText,
            fontSize: 22,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Riwayat aktivitas dan perubahan data seller.',
          style: TextStyle(
            color: _auditSecondary,
            fontSize: isCompact ? 12 : 14,
          ),
        ),
      ],
    );
  }

  Widget _buildSummary(AdminAuditLogsPage page) {
    final start = page.total == 0 ? 0 : page.offset + 1;
    final end = (page.offset + page.items.length).clamp(0, page.total);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _auditSurface,
        border: Border.all(color: _auditBorder),
        borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
      ),
      child: Wrap(
        spacing: 36,
        runSpacing: 10,
        children: [
          _SummaryValue(
            label: 'Total aktivitas',
            value: '${page.total}',
            icon: Iconsax.clock,
          ),
          _SummaryValue(
            label: 'Rentang saat ini',
            value: '$start–$end',
            icon: Iconsax.row_vertical,
          ),
        ],
      ),
    );
  }

  Widget _buildLogList(AdminAuditLogsPage page, double horizontalPadding) =>
      Padding(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          12,
          horizontalPadding,
          20,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: _auditSurface,
            border: Border.all(color: _auditBorder),
            borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 620;
                    if (compact) {
                      return const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Aktivitas terbaru',
                          style: TextStyle(
                            color: _auditSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    }
                    return const Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            'Aktivitas',
                            style: TextStyle(
                              color: _auditSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'Jenis data',
                            style: TextStyle(
                              color: _auditSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'Waktu',
                            style: TextStyle(
                              color: _auditSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const Divider(height: 1, color: _auditBorder),
              Expanded(
                child: ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: page.items.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: _auditBorder),
                  itemBuilder: (context, index) => _AuditLogCard(
                    record: page.items[index],
                    columns: page.columns,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildPagination(AdminAuditLogsPage page, double horizontalPadding) {
    final previousEnabled = page.offset > 0 && !controller.isLoading;
    final nextEnabled =
        page.offset + page.items.length < page.total && !controller.isLoading;
    final first = page.offset + 1;
    final last = (page.offset + page.items.length).clamp(0, page.total);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: 12,
      ),
      decoration: const BoxDecoration(
        color: SuperAdminUiTheme.surface,
        border: Border(top: BorderSide(color: _auditBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Menampilkan $first–$last dari ${page.total} aktivitas',
              style: const TextStyle(color: _auditSecondary, fontSize: 12),
            ),
          ),
          IconButton(
            tooltip: 'Halaman sebelumnya',
            onPressed: previousEnabled
                ? () => controller.load(
                    nextOffset:
                        (page.offset - AdminAuditLogsController.pageSize).clamp(
                          0,
                          page.total,
                        ),
                  )
                : null,
            icon: const Icon(Iconsax.arrow_left_2),
          ),
          IconButton(
            tooltip: 'Halaman berikutnya',
            onPressed: nextEnabled
                ? () => controller.load(
                    nextOffset: page.offset + AdminAuditLogsController.pageSize,
                  )
                : null,
            icon: const Icon(Iconsax.arrow_right_3),
          ),
        ],
      ),
    );
  }
}

class _AuditLogCard extends StatelessWidget {
  const _AuditLogCard({required this.record, required this.columns});

  final Map<String, dynamic> record;
  final List<String> columns;

  @override
  Widget build(BuildContext context) {
    final action = _display(record['action']);
    final entity = _display(record['entity_type']);
    final actor = _display(record['actor_id']);
    final actorName = _display(record['actor_name'] ?? actor);
    final entityId = _display(record['entity_id']);
    final timestamp = _displayDate(record['created_at']);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 620;
        final title = _activityTitle(
          actorName: actorName,
          action: action,
          entity: entity,
        );
        return Material(
          color: Colors.transparent,
          child: ExpansionTile(
            tilePadding: EdgeInsets.symmetric(
              horizontal: compact ? 12 : 16,
              vertical: 4,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            leading: compact
                ? const Icon(Iconsax.document_text, color: _auditPrimary)
                : null,
            title: compact
                ? Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: _auditText,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      _Tag(label: _displayEntity(entity)),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _auditText,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          _displayEntity(entity),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _auditSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          timestamp,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _auditSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
            subtitle: Text(
              compact
                  ? '$timestamp · Data: ${_shortId(entityId)}'
                  : 'ID: ${_shortId(entityId)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _auditSecondary, fontSize: 12),
            ),
            children: [
              const Divider(height: 1, color: _auditBorder),
              const SizedBox(height: 8),
              if (record['actor_name'] != null)
                _AuditField(label: 'Nama aktor', value: record['actor_name']),
              if (record['seller_name'] != null)
                _AuditField(label: 'Nama seller', value: record['seller_name']),
              for (final column in columns)
                _AuditField(label: _fieldLabel(column), value: record[column]),
            ],
          ),
        );
      },
    );
  }
}

class _AuditField extends StatelessWidget {
  const _AuditField({required this.label, required this.value});

  final String label;
  final Object? value;

  @override
  Widget build(BuildContext context) {
    final displayValue = _displayValue(value);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked = constraints.maxWidth < 520;
          final labelWidget = Text(
            label,
            style: const TextStyle(
              color: _auditSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          );
          final valueWidget = SelectableText(
            displayValue,
            style: const TextStyle(
              color: _auditText,
              fontSize: 12,
              height: 1.45,
              fontFamily: 'monospace',
            ),
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [labelWidget, const SizedBox(height: 4), valueWidget],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 130, child: labelWidget),
              const SizedBox(width: 12),
              Expanded(child: valueWidget),
            ],
          );
        },
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      color: _auditPrimary,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    ),
  );
}

class _SummaryValue extends StatelessWidget {
  const _SummaryValue({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 19, color: _auditPrimary),
      const SizedBox(width: 9),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: _auditSecondary, fontSize: 11),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: _auditText,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ],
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
          style: const TextStyle(color: _auditDanger, fontSize: 13),
        ),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: onRetry, child: const Text('Coba lagi')),
      ],
    ),
  );
}

class _EmptyAuditLogs extends StatelessWidget {
  const _EmptyAuditLogs();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Iconsax.clock, size: 36, color: _auditSecondary),
          const SizedBox(height: 12),
          const Text(
            'Belum ada aktivitas',
            style: TextStyle(
              color: _auditText,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Log aktivitas seller akan tampil di sini setelah tersedia.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _auditSecondary, fontSize: 13),
          ),
        ],
      ),
    ),
  );
}

String _display(Object? value) {
  if (value == null) return '—';
  if (value is Map || value is List) return jsonEncode(value);
  final text = value.toString().trim();
  return text.isEmpty ? '—' : text;
}

String _displayValue(Object? value) {
  if (value == null) return '—';
  if (value is Map || value is List) {
    return const JsonEncoder.withIndent('  ').convert(value);
  }
  return _display(value);
}

String _displayDate(Object? value) {
  if (value is! String) return _display(value);
  final date = DateTime.tryParse(value);
  if (date == null) return value;
  final local = date.toLocal();
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${twoDigits(local.day)}/${twoDigits(local.month)}/${local.year} '
      '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
}

String _shortId(String value) {
  if (value.length <= 18) return value;
  return '${value.substring(0, 8)}…${value.substring(value.length - 6)}';
}

String _displayAction(String action) => action
    .split('_')
    .where((word) => word.isNotEmpty)
    .map((word) => '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}')
    .join(' ');

String _activityTitle({
  required String actorName,
  required String action,
  required String entity,
}) {
  const descriptions = {
    'product_created': 'menambahkan produk',
    'product_updated': 'memperbarui produk',
    'product_deleted': 'menghapus produk',
    'order_status_updated': 'memperbarui status pesanan',
    'offer_created': 'membuat penawaran',
    'offer_updated': 'memperbarui penawaran',
    'offer_withdrawn': 'menarik penawaran',
  };
  final description = descriptions[action.toLowerCase()];
  if (description == null) return _displayAction(action);
  if (actorName == '—' || actorName.isEmpty) return description;
  return '$actorName $description';
}

String _displayEntity(String entity) => switch (entity.toLowerCase()) {
  'product' => 'Produk',
  'order' => 'Pesanan',
  'offer' => 'Penawaran',
  _ => _displayAction(entity),
};

String _fieldLabel(String field) => field
    .split('_')
    .map(
      (word) =>
          word.isEmpty ? word : '${word[0].toUpperCase()}${word.substring(1)}',
    )
    .join(' ');
