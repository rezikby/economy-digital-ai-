import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../admin_ui_theme.dart';
import '../controllers/admin_complaints_controller.dart';
import '../models/admin_search_index.dart';
import '../repositories/admin_complaints_repository.dart';

const _complaintPrimary = SuperAdminUiTheme.primary;
const _complaintText = SuperAdminUiTheme.textPrimary;
const _complaintSecondary = SuperAdminUiTheme.textSecondary;
const _complaintBorder = SuperAdminUiTheme.border;
const _complaintDanger = SuperAdminUiTheme.danger;
const _complaintSuccess = SuperAdminUiTheme.success;

class SuperAdminComplaintsView extends StatefulWidget {
  const SuperAdminComplaintsView({super.key, required this.controller});

  final AdminComplaintsController controller;

  @override
  State<SuperAdminComplaintsView> createState() =>
      _SuperAdminComplaintsViewState();
}

class _SuperAdminComplaintsViewState extends State<SuperAdminComplaintsView> {
  AdminComplaintsController get _controller => widget.controller;

  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.text = _controller.search;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({int? offset, String? status}) => _controller.load(
    nextOffset: offset,
    nextStatus: status,
    searchQuery: _searchController.text,
  );

  Future<void> _openComplaint(AdminComplaint complaint) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _ComplaintDetailDialog(
        complaintId: complaint.id,
        controller: _controller,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = _controller.page;
    final horizontalPadding = MediaQuery.sizeOf(context).width < 700
        ? 14.0
        : 24.0;
    if (page != null) {
      AdminSearchIndexScope.update(context, 'Komplain', [
        for (final complaint in page.items)
          AdminSearchEntry(
            section: 'Komplain',
            title: complaint.title,
            subtitle: '${complaint.ticketNumber} · ${complaint.status}',
            searchableValues: [
              complaint.id,
              complaint.category,
              complaint.description,
              complaint.buyer?['full_name'],
              complaint.buyer?['email'],
              complaint.seller?['full_name'],
              complaint.seller?['email'],
              complaint.order?['id'],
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
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Container(
              decoration: BoxDecoration(
                color: SuperAdminUiTheme.surface,
                border: Border.all(color: _complaintBorder),
                borderRadius: BorderRadius.circular(
                  SuperAdminUiTheme.cardRadius,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildStatusTabs(),
                  const Divider(height: 1, color: _complaintBorder),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: _buildToolbar(page),
                  ),
                  if (_controller.isLoading && page != null)
                    const LinearProgressIndicator(minHeight: 2),
                  if (_controller.error != null && page != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: _ComplaintErrorBanner(
                        message: _controller.error.toString(),
                        onRetry: _load,
                      ),
                    ),
                  Expanded(
                    child: _controller.isLoading && page == null
                        ? const Center(child: CircularProgressIndicator())
                        : _controller.error != null && page == null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: _ComplaintErrorBanner(
                                message: _controller.error.toString(),
                                onRetry: _load,
                              ),
                            ),
                          )
                        : page == null || page.items.isEmpty
                        ? _ComplaintEmptyState(status: _controller.status)
                        : _buildList(page),
                  ),
                  if (page != null && page.total > 0) _buildPagination(page),
                ],
              ),
            ),
          ),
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
          'Komplain',
          style: TextStyle(
            color: _complaintText,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Tinjau laporan, balas pihak terkait, lalu catat keputusan admin.',
          style: TextStyle(
            color: _complaintSecondary,
            fontSize: isCompact ? 12 : 14,
          ),
        ),
      ],
    );
  }

  Widget _buildStatusTabs() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final (value, label) in AdminComplaintsController.statusFilters)
          InkWell(
            onTap: _controller.isLoading ? null : () => _load(status: value),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: _controller.status == value
                        ? _complaintPrimary
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: _controller.status == value
                      ? _complaintPrimary
                      : _complaintSecondary,
                  fontSize: 13,
                  fontWeight: _controller.status == value
                      ? FontWeight.w600
                      : FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _buildToolbar(AdminComplaintsPage? page) => LayoutBuilder(
    builder: (context, constraints) {
      final search = SizedBox(
        width: math.min(320, constraints.maxWidth),
        child: TextField(
          controller: _searchController,
          onSubmitted: (_) => _controller.load(
            nextOffset: 0,
            nextSearch: _searchController.text,
          ),
          decoration: InputDecoration(
            hintText: 'Cari tiket atau judul',
            prefixIcon: const Icon(Icons.search, size: 18),
            suffixIcon: IconButton(
              tooltip: 'Cari',
              onPressed: _controller.isLoading
                  ? null
                  : () => _controller.load(
                      nextOffset: 0,
                      nextSearch: _searchController.text,
                    ),
              icon: const Icon(Icons.search, size: 18),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(
                SuperAdminUiTheme.controlRadius,
              ),
            ),
          ),
        ),
      );
      final total = page == null
          ? null
          : Text(
              '${page.total} komplain',
              style: const TextStyle(color: _complaintSecondary, fontSize: 12),
            );
      if (constraints.maxWidth < 520) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            search,
            if (total != null) ...[
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: total),
            ],
          ],
        );
      }
      return Row(children: [search, const Spacer(), ?total]);
    },
  );

  Widget _buildList(AdminComplaintsPage page) => LayoutBuilder(
    builder: (context, constraints) {
      final tableWidth = math.max(960.0, constraints.maxWidth);
      return SingleChildScrollView(
        key: const ValueKey('complaint_table_scroll'),
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: tableWidth,
          height: constraints.maxHeight,
          child: Column(
            children: [
              const _ComplaintTableHeader(),
              Expanded(
                child: ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: page.items.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: _complaintBorder),
                  itemBuilder: (context, index) => _ComplaintTableRow(
                    complaint: page.items[index],
                    onTap: () => _openComplaint(page.items[index]),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _buildPagination(AdminComplaintsPage page) {
    final first = page.offset + 1;
    final last = (page.offset + page.items.length).clamp(0, page.total);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _complaintBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Menampilkan $first–$last dari ${page.total} komplain',
              style: const TextStyle(color: _complaintSecondary, fontSize: 12),
            ),
          ),
          IconButton(
            tooltip: 'Sebelumnya',
            onPressed: _controller.isLoading || page.offset == 0
                ? null
                : () => _load(
                    offset: page.offset - AdminComplaintsController.pageSize,
                  ),
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: 'Berikutnya',
            onPressed:
                _controller.isLoading ||
                    page.offset + page.items.length >= page.total
                ? null
                : () => _load(
                    offset: page.offset + AdminComplaintsController.pageSize,
                  ),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

class _ComplaintTableHeader extends StatelessWidget {
  const _ComplaintTableHeader();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: const BoxDecoration(
      color: SuperAdminUiTheme.page,
      border: Border(bottom: BorderSide(color: _complaintBorder)),
    ),
    child: const Row(
      children: [
        SizedBox(width: 136, child: _ComplaintHeaderCell('Tiket')),
        Expanded(flex: 4, child: _ComplaintHeaderCell('Komplain')),
        Expanded(flex: 2, child: _ComplaintHeaderCell('Pembeli')),
        Expanded(flex: 2, child: _ComplaintHeaderCell('Penjual')),
        SizedBox(width: 150, child: _ComplaintHeaderCell('Status')),
        SizedBox(width: 160, child: _ComplaintHeaderCell('Batas waktu')),
      ],
    ),
  );
}

class _ComplaintHeaderCell extends StatelessWidget {
  const _ComplaintHeaderCell(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      color: _complaintSecondary,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    ),
  );
}

class _ComplaintTableRow extends StatelessWidget {
  const _ComplaintTableRow({required this.complaint, required this.onTap});

  final AdminComplaint complaint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final slaDueAt = DateTime.tryParse(complaint.slaDueAt ?? '');
    final isOverdue = _isComplaintOverdue(complaint, slaDueAt);
    final orderNumber = complaint.order?['order_number'];
    final subtitle = [
      _categoryLabel(complaint.category),
      if (orderNumber != null) '#$orderNumber',
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      hoverColor: SuperAdminUiTheme.page,
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 136,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    complaint.ticketNumber,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _complaintPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _formatDate(complaint.createdAt),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _complaintSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 4,
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      complaint.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _complaintText,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _complaintSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text(
                  _profileName(complaint.buyer),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _complaintText, fontSize: 12),
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text(
                  _profileName(complaint.seller),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _complaintText, fontSize: 12),
                ),
              ),
            ),
            SizedBox(
              width: 150,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _StatusChip(status: complaint.status),
              ),
            ),
            SizedBox(
              width: 160,
              child: isOverdue
                  ? const Text(
                      'SLA terlewat',
                      style: TextStyle(
                        color: _complaintDanger,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  : Text(
                      slaDueAt == null
                          ? '—'
                          : _formatDate(slaDueAt.toIso8601String()),
                      style: const TextStyle(
                        color: _complaintSecondary,
                        fontSize: 12,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

bool _isComplaintOverdue(AdminComplaint complaint, DateTime? slaDueAt) =>
    slaDueAt != null &&
    slaDueAt.isBefore(DateTime.now()) &&
    !{'RESOLVED', 'REJECTED', 'CLOSED'}.contains(complaint.status);

class _ComplaintDetailDialog extends StatefulWidget {
  const _ComplaintDetailDialog({
    required this.complaintId,
    required this.controller,
  });

  final String complaintId;
  final AdminComplaintsController controller;

  @override
  State<_ComplaintDetailDialog> createState() => _ComplaintDetailDialogState();
}

class _ComplaintDetailDialogState extends State<_ComplaintDetailDialog> {
  final _messageController = TextEditingController();
  bool _isInternal = false;

  AdminComplaintsController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.loadDetail(widget.complaintId);
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _runAction(
    Future<bool> Function() action, {
    String? successMessage,
  }) async {
    final succeeded = await action();
    if (succeeded && mounted && successMessage != null) {
      _showMessage(successMessage);
    }
  }

  Future<void> _sendMessage() async {
    final body = _messageController.text.trim();
    if (body.isEmpty) return;
    await _runAction(
      () async {
        final succeeded = await _controller.sendMessage(
          complaintId: widget.complaintId,
          body: body,
          isInternal: _isInternal,
        );
        if (succeeded) _messageController.clear();
        return succeeded;
      },
      successMessage: _isInternal
          ? 'Catatan internal disimpan.'
          : 'Balasan dikirim.',
    );
  }

  Future<void> _changeStatus(AdminComplaint complaint) async {
    final result = await showDialog<_ComplaintStatusResult>(
      context: context,
      builder: (context) =>
          _ComplaintStatusDialog(currentStatus: complaint.status),
    );
    if (result == null || !mounted) return;
    await _runAction(
      () => _controller.setStatus(
        complaintId: widget.complaintId,
        status: result.status,
        note: result.note,
      ),
      successMessage: 'Status komplain diperbarui.',
    );
  }

  Future<void> _decide() async {
    final result = await showDialog<_DecisionResult>(
      context: context,
      builder: (context) => const _DecisionDialog(),
    );
    if (result == null || !mounted) return;
    await _runAction(
      () => _controller.decide(
        complaintId: widget.complaintId,
        resolutionType: result.resolutionType,
        note: result.note,
      ),
      successMessage: 'Keputusan komplain berhasil dicatat.',
    );
  }

  Future<void> _closeComplaint() async {
    final note = await showDialog<String?>(
      context: context,
      builder: (context) => const _CloseComplaintDialog(),
    );
    if (note == null || !mounted) return;
    await _runAction(
      () => _controller.close(complaintId: widget.complaintId, note: note),
      successMessage: 'Komplain berhasil ditutup.',
    );
  }

  Future<void> _downloadAttachment(Map<String, dynamic> attachment) async {
    final succeeded = await _controller.downloadAttachment(
      complaintId: widget.complaintId,
      attachment: attachment,
    );
    if (succeeded && mounted) {
      _showMessage('Bukti berhasil diunduh.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => _buildDialog(context),
    );
  }

  Widget _buildDialog(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dialogWidth = math.min(1040.0, size.width - 32);
    final dialogHeight = math.min(880.0, size.height - 32);
    final hasCurrentComplaint =
        _controller.detailComplaintId == widget.complaintId;
    final complaint = hasCurrentComplaint ? _controller.detailComplaint : null;
    final error = hasCurrentComplaint ? _controller.detailError : null;
    final isLoading = !hasCurrentComplaint || _controller.isDetailLoading;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      constraints: BoxConstraints(maxWidth: dialogWidth),
      backgroundColor: SuperAdminUiTheme.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
        side: const BorderSide(color: _complaintBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: isLoading && complaint == null
            ? const Center(child: CircularProgressIndicator())
            : error != null && complaint == null
            ? Center(
                child: _ComplaintErrorBanner(
                  message: error.toString(),
                  onRetry: () => _controller.loadDetail(widget.complaintId),
                ),
              )
            : complaint == null
            ? const Center(child: Text('Komplain tidak ditemukan.'))
            : _buildContent(complaint),
      ),
    );
  }

  Widget _buildContent(AdminComplaint complaint) {
    final isClosed = complaint.status == 'CLOSED';
    final canDecide = !{
      'RESOLVED',
      'REJECTED',
      'CLOSED',
    }.contains(complaint.status);
    final canClose = {'RESOLVED', 'REJECTED'}.contains(complaint.status);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      complaint.ticketNumber,
                      style: const TextStyle(
                        color: _complaintPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      complaint.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _complaintText,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              _StatusChip(status: complaint.status),
              IconButton(
                tooltip: 'Tutup detail',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (_controller.isDetailLoading)
          const LinearProgressIndicator(minHeight: 2),
        if (_controller.detailError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _ComplaintErrorBanner(
              message: _controller.detailError.toString(),
              onRetry: () => _controller.loadDetail(widget.complaintId),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: SuperAdminUiTheme.primarySoft,
              borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 18, color: _complaintPrimary),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Keputusan di halaman ini hanya dicatat sebagai riwayat. '
                    'Pesanan dan pembayaran tidak berubah otomatis.',
                    style: TextStyle(
                      color: _complaintText,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildSummary(complaint),
              const SizedBox(height: 12),
              _buildAttachments(complaint),
              const SizedBox(height: 12),
              _buildMessages(complaint),
              const SizedBox(height: 12),
              _buildTimeline(complaint),
              const SizedBox(height: 12),
              if (!isClosed) _buildMessageForm(),
              const SizedBox(height: 12),
              _buildActions(
                complaint,
                canDecide: canDecide,
                canClose: canClose,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummary(AdminComplaint complaint) {
    final orderLabel = _orderSummary(complaint.order);
    final decisionType = complaint.data['decision_resolution_type'];
    final decisionNote = complaint.data['decision_note'];
    final proposalStatus = complaint.data['proposal_status'] as String?;
    final proposalType = complaint.data['proposed_resolution_type'] as String?;
    final proposalNote = complaint.data['proposed_resolution_note'] as String?;
    final reopenedCount = complaint.data['reopened_count'];
    final details = <(IconData, String, String)>[
      (
        Icons.category_outlined,
        'Jenis laporan',
        _categoryLabel(complaint.category),
      ),
      (Icons.person_outline, 'Pembeli', _profileName(complaint.buyer)),
      (Icons.storefront_outlined, 'Penjual', _profileName(complaint.seller)),
      (Icons.receipt_long_outlined, 'Pesanan terkait', orderLabel),
      (Icons.schedule_outlined, 'Dilaporkan', _formatDate(complaint.createdAt)),
      if (complaint.slaDueAt != null)
        (
          Icons.alarm_outlined,
          'Batas waktu respons',
          _formatDate(complaint.slaDueAt),
        ),
      if (complaint.data['estimated_response_at'] is String)
        (
          Icons.mark_email_unread_outlined,
          'Perkiraan balasan',
          _formatDate(complaint.data['estimated_response_at'] as String),
        ),
      if (reopenedCount is num && reopenedCount > 0)
        (
          Icons.replay_outlined,
          'Dibuka kembali',
          '${reopenedCount.toInt()} kali',
        ),
    ];
    final proposalAuthor =
        complaint.data['proposal_author'] as Map<String, dynamic>?;
    final proposalTime = complaint.data['proposed_at'];
    final decisionMaker = complaint.data['decision_maker'];
    final decisionTime = complaint.data['decided_at'];

    return _DetailSection(
      title: 'Informasi laporan',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 760
                  ? 3
                  : constraints.maxWidth >= 460
                  ? 2
                  : 1;
              final itemWidth =
                  (constraints.maxWidth - ((columns - 1) * 16)) / columns;
              return Wrap(
                spacing: 16,
                runSpacing: 14,
                children: [
                  for (final (icon, label, value) in details)
                    SizedBox(
                      width: itemWidth,
                      child: _ComplaintMetaItem(
                        icon: icon,
                        label: label,
                        value: value,
                      ),
                    ),
                ],
              );
            },
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: _complaintBorder),
          ),
          const Text(
            'Pesan dari pelapor',
            style: TextStyle(
              color: _complaintText,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(
            complaint.description.isEmpty
                ? 'Pelapor belum menambahkan keterangan.'
                : complaint.description,
            style: const TextStyle(
              color: _complaintText,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          if (proposalStatus != null && proposalStatus != 'NONE') ...[
            _ComplaintRecord(
              title: 'Saran penyelesaian',
              status: _proposalStatusLabel(proposalStatus),
              statusColor: switch (proposalStatus) {
                'ACCEPTED' => _complaintSuccess,
                'REJECTED' => _complaintDanger,
                _ => SuperAdminUiTheme.warning,
              },
              action: proposalType == null
                  ? null
                  : _resolutionLabel(proposalType),
              note: proposalNote,
              attribution: [
                'Diajukan oleh ${_profileName(proposalAuthor)}',
                if (proposalTime is String) _formatDate(proposalTime),
              ].join(' · '),
            ),
          ],
          if (decisionType is String) ...[
            _ComplaintRecord(
              title: 'Keputusan admin',
              action: _resolutionLabel(decisionType),
              note: decisionNote is String ? decisionNote : null,
              attribution: [
                if (decisionMaker is Map<String, dynamic>)
                  'Diputuskan oleh ${_profileName(decisionMaker)}',
                if (decisionTime is String) _formatDate(decisionTime),
              ].join(' · '),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAttachments(AdminComplaint complaint) => _DetailSection(
    title: 'Lampiran bukti',
    child: complaint.attachments.isEmpty
        ? const Text('Belum ada bukti yang dilampirkan.')
        : Column(
            children: [
              for (final attachment in complaint.attachments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.attach_file),
                  title: Text(attachment['file_name'] as String? ?? 'Lampiran'),
                  subtitle: Text(
                    '${_formatFileSize(attachment['file_size_bytes'])}'
                    ' · ${_attachmentStatusLabel(attachment['moderation_status'])}',
                  ),
                  trailing: IconButton(
                    tooltip: 'Unduh bukti',
                    onPressed: _controller.isDetailBusy
                        ? null
                        : () => _downloadAttachment(attachment),
                    icon: const Icon(Icons.download_outlined),
                  ),
                ),
            ],
          ),
  );

  Widget _buildMessages(AdminComplaint complaint) => _DetailSection(
    title: 'Percakapan',
    child: complaint.messages.isEmpty
        ? const Text('Belum ada pesan.')
        : Column(
            children: [
              for (final message in complaint.messages)
                _MessageTile(message: message),
            ],
          ),
  );

  Widget _buildTimeline(AdminComplaint complaint) => _DetailSection(
    title: 'Riwayat penanganan',
    child: complaint.events.isEmpty
        ? const Text('Belum ada riwayat perubahan.')
        : Column(
            children: [
              for (final event in complaint.events)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history, color: _complaintPrimary),
                  title: Text(_eventLabel(event['event_type'] as String?)),
                  subtitle: Text(
                    [
                      if (event['from_status'] != null ||
                          event['to_status'] != null)
                        '${_statusLabel(event['from_status'] as String?)}'
                            ' → ${_statusLabel(event['to_status'] as String?)}',
                      if (event['note'] is String &&
                          (event['note'] as String).isNotEmpty)
                        event['note'] as String,
                      _profileName(event['actor'] as Map<String, dynamic>?),
                      _formatDate(event['created_at'] as String?),
                    ].join(' · '),
                  ),
                ),
            ],
          ),
  );

  Widget _buildMessageForm() => _DetailSection(
    title: 'Balasan dan catatan internal',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Catatan internal (hanya admin yang dapat melihatnya)',
          ),
          value: _isInternal,
          onChanged: _controller.isDetailBusy
              ? null
              : (value) => setState(() => _isInternal = value),
        ),
        TextField(
          controller: _messageController,
          enabled: !_controller.isDetailBusy,
          minLines: 3,
          maxLines: 6,
          maxLength: 5000,
          decoration: InputDecoration(
            hintText: _isInternal
                ? 'Tulis catatan untuk admin lain...'
                : 'Tulis balasan yang akan terlihat oleh pelapor...',
            border: const OutlineInputBorder(),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _controller.isDetailBusy ? null : _sendMessage,
            icon: const Icon(Icons.send, size: 18),
            label: Text(_isInternal ? 'Simpan catatan' : 'Kirim balasan'),
          ),
        ),
      ],
    ),
  );

  Widget _buildActions(
    AdminComplaint complaint, {
    required bool canDecide,
    required bool canClose,
  }) {
    return _DetailSection(
      title: 'Tindakan admin',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (canDecide)
                OutlinedButton.icon(
                  onPressed: _controller.isDetailBusy
                      ? null
                      : () => _changeStatus(complaint),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(
                    complaint.status == 'OPEN'
                        ? 'Atur penanganan'
                        : 'Ubah status',
                  ),
                ),
              if (canDecide)
                FilledButton.icon(
                  onPressed: _controller.isDetailBusy ? null : _decide,
                  icon: const Icon(Icons.gavel_outlined),
                  label: const Text('Catat keputusan'),
                ),
              if (canClose)
                OutlinedButton.icon(
                  onPressed: _controller.isDetailBusy ? null : _closeComplaint,
                  icon: const Icon(Icons.task_alt),
                  label: const Text('Tutup komplain'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ComplaintStatusDialog extends StatefulWidget {
  const _ComplaintStatusDialog({required this.currentStatus});

  final String currentStatus;

  @override
  State<_ComplaintStatusDialog> createState() => _ComplaintStatusDialogState();
}

class _ComplaintStatusDialogState extends State<_ComplaintStatusDialog> {
  late String _status = widget.currentStatus == 'UNDER_REVIEW'
      ? 'WAITING_BUYER'
      : 'UNDER_REVIEW';
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Atur penanganan komplain'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Status berikutnya'),
            items: const [
              DropdownMenuItem(
                value: 'UNDER_REVIEW',
                child: Text('Sedang ditinjau admin'),
              ),
              DropdownMenuItem(
                value: 'WAITING_BUYER',
                child: Text('Menunggu jawaban pembeli'),
              ),
              DropdownMenuItem(
                value: 'WAITING_SELLER',
                child: Text('Menunggu jawaban penjual'),
              ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _status = value);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteController,
            maxLength: 1000,
            decoration: const InputDecoration(
              labelText: 'Catatan perubahan (opsional)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          _ComplaintStatusResult(_status, _noteController.text.trim()),
        ),
        child: const Text('Simpan status'),
      ),
    ],
  );
}

class _ComplaintStatusResult {
  const _ComplaintStatusResult(this.status, this.note);

  final String status;
  final String note;
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({required this.message});

  final Map<String, dynamic> message;

  @override
  Widget build(BuildContext context) {
    final isInternal = message['is_internal'] == true;
    final sender = message['sender'] as Map<String, dynamic>?;
    final senderRole = message['sender_role'] as String?;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isInternal
            ? SuperAdminUiTheme.warningSoft
            : SuperAdminUiTheme.page,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: _complaintBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              Text(
                _profileName(sender),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                _roleLabel(senderRole),
                style: const TextStyle(color: _complaintSecondary),
              ),
              if (isInternal)
                const Text(
                  'Catatan internal',
                  style: TextStyle(
                    color: _complaintDanger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              if (message['message_type'] is String)
                Text(
                  _messageTypeLabel(message['message_type'] as String),
                  style: const TextStyle(color: _complaintSecondary),
                ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(message['body'] as String? ?? ''),
          const SizedBox(height: 5),
          Text(
            _formatDate(message['created_at'] as String?),
            style: const TextStyle(color: _complaintSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog();

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _noteController = TextEditingController();
  String _resolutionType = 'REFUND';

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Catat keputusan komplain'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _resolutionType,
            decoration: const InputDecoration(labelText: 'Jenis keputusan'),
            items: const [
              DropdownMenuItem(value: 'REFUND', child: Text('Refund')),
              DropdownMenuItem(value: 'RESHIP', child: Text('Kirim ulang')),
              DropdownMenuItem(value: 'VOUCHER', child: Text('Voucher')),
              DropdownMenuItem(value: 'CANCEL', child: Text('Pembatalan')),
              DropdownMenuItem(value: 'REJECT', child: Text('Tolak komplain')),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _resolutionType = value);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteController,
            minLines: 3,
            maxLines: 5,
            maxLength: 3000,
            decoration: const InputDecoration(
              labelText: 'Alasan keputusan',
              border: OutlineInputBorder(),
            ),
          ),
          const Text(
            'Keputusan ini hanya dicatat. Refund, perubahan pesanan, kirim '
            'ulang, atau voucher tidak diproses otomatis.',
            style: TextStyle(
              color: _complaintSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () {
          final note = _noteController.text.trim();
          if (note.isNotEmpty) {
            Navigator.pop(context, _DecisionResult(_resolutionType, note));
          }
        },
        child: const Text('Simpan keputusan'),
      ),
    ],
  );
}

class _DecisionResult {
  const _DecisionResult(this.resolutionType, this.note);

  final String resolutionType;
  final String note;
}

class _CloseComplaintDialog extends StatefulWidget {
  const _CloseComplaintDialog();

  @override
  State<_CloseComplaintDialog> createState() => _CloseComplaintDialogState();
}

class _CloseComplaintDialogState extends State<_CloseComplaintDialog> {
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tutup komplain?'),
    content: TextField(
      controller: _noteController,
      maxLength: 1000,
      decoration: const InputDecoration(
        labelText: 'Catatan penutupan (terlihat di riwayat, opsional)',
        border: OutlineInputBorder(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _noteController.text.trim()),
        child: const Text('Tutup komplain'),
      ),
    ],
  );
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      border: Border.all(color: _complaintBorder),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: _complaintText,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

class _ComplaintMetaItem extends StatelessWidget {
  const _ComplaintMetaItem({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 17, color: _complaintPrimary),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: _complaintSecondary,
                fontSize: 11,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _complaintText,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _ComplaintRecord extends StatelessWidget {
  const _ComplaintRecord({
    required this.title,
    required this.action,
    required this.note,
    required this.attribution,
    this.status,
    this.statusColor,
  });

  final String title;
  final String? status;
  final Color? statusColor;
  final String? action;
  final String? note;
  final String attribution;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.only(left: 12),
    decoration: const BoxDecoration(
      border: Border(left: BorderSide(color: _complaintBorder, width: 2)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: _complaintText,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (status != null || action != null) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              if (status != null)
                Text(
                  'Status: $status',
                  style: TextStyle(
                    color: statusColor ?? _complaintSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (action != null)
                Text(
                  'Penyelesaian: $action',
                  style: const TextStyle(color: _complaintText, fontSize: 12),
                ),
            ],
          ),
        ],
        if (note != null && note!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(note!, style: const TextStyle(fontSize: 13, height: 1.4)),
        ],
        if (attribution.isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            attribution,
            style: const TextStyle(color: _complaintSecondary, fontSize: 11),
          ),
        ],
      ],
    ),
  );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'RESOLVED' => _complaintSuccess,
      'REJECTED' => _complaintDanger,
      'CLOSED' => _complaintSecondary,
      'UNDER_REVIEW' => _complaintPrimary,
      _ => SuperAdminUiTheme.warning,
    };
    return Text(
      _statusLabel(status),
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
    );
  }
}

class _ComplaintErrorBanner extends StatelessWidget {
  const _ComplaintErrorBanner({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: SuperAdminUiTheme.dangerSoft,
      border: Border.all(color: SuperAdminUiTheme.dangerBorder),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 8,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: Text(message, style: const TextStyle(color: _complaintDanger)),
        ),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Coba lagi'),
        ),
      ],
    ),
  );
}

class _ComplaintEmptyState extends StatelessWidget {
  const _ComplaintEmptyState({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.support_agent_outlined,
            size: 44,
            color: _complaintSecondary,
          ),
          const SizedBox(height: 12),
          Text(
            status == 'ALL'
                ? 'Belum ada komplain.'
                : 'Tidak ada komplain dengan status ${_statusLabel(status)}.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _complaintSecondary),
          ),
        ],
      ),
    ),
  );
}

String _profileName(Map<String, dynamic>? profile) {
  if (profile == null) return 'Pengguna tidak diketahui';
  for (final key in ['full_name', 'name', 'email']) {
    final value = profile[key];
    if (value is String && value.trim().isNotEmpty) return value;
  }
  return 'Pengguna';
}

String _statusLabel(String? status) => switch (status) {
  'OPEN' => 'Baru',
  'WAITING_SELLER' => 'Menunggu Seller',
  'WAITING_BUYER' => 'Menunggu Pembeli',
  'UNDER_REVIEW' => 'Sedang ditinjau',
  'RESOLVED' => 'Selesai',
  'REJECTED' => 'Ditolak',
  'CLOSED' => 'Ditutup',
  _ => status ?? 'Status tidak diketahui',
};

String _categoryLabel(String category) => switch (category) {
  'DAMAGED' => 'Barang rusak',
  'NOT_AS_DESCRIBED' => 'Tidak sesuai deskripsi',
  'MISSING_ITEM' => 'Barang kurang',
  'WRONG_ITEM' => 'Barang salah',
  'LATE_DELIVERY' => 'Pengiriman terlambat',
  'OTHER' => 'Lainnya',
  _ => category,
};

String _orderSummary(Map<String, dynamic>? order) {
  if (order == null) return 'Tidak ada pesanan terkait';
  final details = [
    if (order['order_number'] != null) '#${order['order_number']}',
    if (order['status'] != null) _orderStatusLabel(order['status']),
    if (order['total'] is num) _formatRupiah(order['total'] as num),
  ];
  return details.isEmpty
      ? 'Informasi pesanan tidak tersedia'
      : details.join(' · ');
}

String _orderStatusLabel(Object status) =>
    switch (status.toString().toUpperCase()) {
      'COMPLETED' || 'DELIVERED' || 'DONE' => 'Selesai',
      'PROCESSING' || 'IN_PROGRESS' => 'Diproses',
      'PENDING' || 'WAITING_PAYMENT' => 'Menunggu',
      'SHIPPED' || 'IN_DELIVERY' => 'Dikirim',
      'PAID' => 'Sudah dibayar',
      'CANCELLED' || 'CANCELED' => 'Dibatalkan',
      _ => status.toString().replaceAll('_', ' ').toLowerCase(),
    };

String _formatRupiah(num value) {
  final amount = value.round();
  final digits = amount.abs().toString().split('').reversed.toList();
  final grouped = <String>[];
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && index % 3 == 0) grouped.add('.');
    grouped.add(digits[index]);
  }
  return 'Rp ${amount < 0 ? '-' : ''}${grouped.reversed.join()}';
}

String _attachmentStatusLabel(Object? status) =>
    switch (status?.toString().toUpperCase()) {
      'APPROVED' => 'Disetujui',
      'PENDING' => 'Menunggu pemeriksaan',
      'REJECTED' => 'Ditolak',
      _ => status?.toString() ?? 'Belum diperiksa',
    };

String _resolutionLabel(String type) => switch (type) {
  'REFUND' => 'Pengembalian dana',
  'RESHIP' => 'Kirim ulang',
  'VOUCHER' => 'Voucher',
  'CANCEL' => 'Pembatalan',
  'REJECT' => 'Tolak komplain',
  _ => type,
};

String _proposalStatusLabel(String status) => switch (status) {
  'PROPOSED' => 'Menunggu tanggapan',
  'ACCEPTED' => 'Diterima',
  'REJECTED' => 'Ditolak',
  _ => status,
};

String _roleLabel(String? role) => switch (role?.toLowerCase()) {
  'buyer' || 'pembeli' => 'Pembeli',
  'seller' || 'penjual' => 'Penjual',
  'superadmin' => 'Admin',
  _ => role ?? 'Pengguna',
};

String _messageTypeLabel(String type) => switch (type) {
  'DECISION' => 'Keputusan',
  'PROPOSAL' => 'Usulan',
  'SYSTEM' => 'Sistem',
  _ => '',
};

String _eventLabel(String? event) => switch (event) {
  'STATUS_CHANGED' => 'Status diperbarui',
  'INTERNAL_NOTE_ADDED' => 'Catatan internal ditambahkan',
  'MESSAGE_ADDED' || 'MESSAGE_SENT' => 'Pesan dikirim',
  'DECISION_MADE' => 'Keputusan dicatat',
  _ => event ?? 'Aktivitas',
};

String _formatDate(String? value) {
  final date = DateTime.tryParse(value ?? '');
  if (date == null) return 'Waktu tidak tersedia';
  final local = date.toLocal();
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${twoDigits(local.day)}/${twoDigits(local.month)}/${local.year} '
      '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
}

String _formatFileSize(Object? value) {
  if (value is! num) return 'Ukuran tidak diketahui';
  final size = value.toDouble();
  if (size < 1024) return '${size.toInt()} B';
  if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
  return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
}
