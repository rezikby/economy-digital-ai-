import 'dart:convert';

import 'package:flutter/material.dart';

import '../repositories/admin_audit_logs_repository.dart';

const _auditPrimary = Color(0xFF003399);
const _auditText = Color(0xFF172033);
const _auditSecondary = Color(0xFF64748B);
const _auditBorder = Color(0xFFE5EAF3);
const _auditSurface = Color(0xFFF7F9FC);
const _auditDanger = Color(0xFFB42318);

class SuperAdminAuditLogScreen extends StatefulWidget {
  const SuperAdminAuditLogScreen({
    super.key,
    required this.backendApiUrl,
    required this.accessTokenProvider,
    this.repository,
  });

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final AdminAuditLogsRepository? repository;

  @override
  State<SuperAdminAuditLogScreen> createState() =>
      _SuperAdminAuditLogScreenState();
}

class _SuperAdminAuditLogScreenState extends State<SuperAdminAuditLogScreen> {
  static const _pageSize = 20;

  late final AdminAuditLogsRepository _repository;
  AdminAuditLogsPage? _page;
  Object? _error;
  int _offset = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ??
        AdminAuditLogsRepository(
          backendApiUrl: widget.backendApiUrl,
          accessTokenProvider: widget.accessTokenProvider,
        );
    _load();
  }

  Future<void> _load({int? offset}) async {
    if (offset != null) _offset = offset;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final page = await _repository.fetch(limit: _pageSize, offset: _offset);
      if (!mounted) return;
      setState(() {
        _page = page;
        _offset = page.offset;
        _isLoading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
          child: _buildHeader(context),
        ),
        if (page != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _buildSummary(page),
          ),
        if (_isLoading && page != null)
          const LinearProgressIndicator(minHeight: 2),
        if (_error != null && page != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: _ErrorBanner(message: _error.toString(), onRetry: _load),
          ),
        Expanded(
          child: _isLoading && page == null
              ? const Center(child: CircularProgressIndicator())
              : _error != null && page == null
              ? Center(
                  child: _ErrorBanner(
                    message: _error.toString(),
                    onRetry: _load,
                  ),
                )
              : page == null || page.items.isEmpty
              ? const _EmptyAuditLogs()
              : _buildLogList(page),
        ),
        if (page != null && page.total > 0) _buildPagination(page),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 700;
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Audit Log',
          style: TextStyle(
            color: _auditText,
            fontSize: 24,
            fontWeight: FontWeight.w700,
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
    final refresh = OutlinedButton.icon(
      onPressed: _isLoading ? null : _load,
      icon: const Icon(Icons.refresh, size: 18),
      label: const Text('Muat ulang'),
    );
    return isCompact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 12), refresh],
          )
        : Row(
            children: [
              Expanded(child: title),
              refresh,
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
        borderRadius: BorderRadius.circular(10),
      ),
      child: Wrap(
        spacing: 28,
        runSpacing: 10,
        children: [
          _SummaryValue(
            label: 'Total aktivitas',
            value: '${page.total}',
            icon: Icons.history,
          ),
          _SummaryValue(
            label: 'Ditampilkan',
            value: '$start–$end',
            icon: Icons.view_list_outlined,
          ),
          _SummaryValue(
            label: 'Kolom tabel',
            value: '${page.columns.length}',
            icon: Icons.view_column_outlined,
          ),
        ],
      ),
    );
  }

  Widget _buildLogList(AdminAuditLogsPage page) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      itemCount: page.items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) =>
          _AuditLogCard(record: page.items[index], columns: page.columns),
    );
  }

  Widget _buildPagination(AdminAuditLogsPage page) {
    final previousEnabled = page.offset > 0 && !_isLoading;
    final nextEnabled =
        page.offset + page.items.length < page.total && !_isLoading;
    final first = page.offset + 1;
    final last = (page.offset + page.items.length).clamp(0, page.total);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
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
                ? () => _load(
                    offset: (page.offset - _pageSize).clamp(0, page.total),
                  )
                : null,
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: 'Halaman berikutnya',
            onPressed: nextEnabled
                ? () => _load(offset: page.offset + _pageSize)
                : null,
            icon: const Icon(Icons.chevron_right),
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
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: _auditBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: _auditPrimary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.receipt_long_outlined,
            color: _auditPrimary,
            size: 20,
          ),
        ),
        title: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              _activityTitle(
                actorName: actorName,
                action: action,
                entity: entity,
              ),
              style: const TextStyle(
                color: _auditText,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            _Tag(label: _displayEntity(entity)),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '$timestamp  ·  Oleh: $actorName  ·  Data: ${_shortId(entityId)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _auditSecondary, fontSize: 12),
          ),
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFEFF4FF),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: _auditPrimary,
        fontSize: 10,
        fontWeight: FontWeight.w600,
      ),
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
      color: const Color(0xFFFEF3F2),
      border: Border.all(color: const Color(0xFFFECACA)),
      borderRadius: BorderRadius.circular(10),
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
          Icon(Icons.history_outlined, size: 42, color: Colors.blueGrey[300]),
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
