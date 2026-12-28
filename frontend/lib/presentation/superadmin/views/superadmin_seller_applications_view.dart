part of '../screens/superadmin_seller_applications_screen.dart';

class _SuperAdminSellerApplicationsView extends StatelessWidget {
  const _SuperAdminSellerApplicationsView({required this.controller});

  final SellerApplicationsController controller;

  void _openImageZoom(BuildContext context, String title, String imageUrl) {
    showDialog<void>(
      context: context,
      builder: (zoomCtx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 480,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              imageUrl,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Gagal memuat gambar.'),
              ),
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(zoomCtx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDetails(
    BuildContext context,
    SellerApplication application,
  ) {
    final photoUrl = application.photoUrl?.trim() ?? '';
    final docs = application.documentUrls
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(application.businessName),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (photoUrl.isNotEmpty) ...[
                  const Text(
                    'Foto Tempat Usaha / Produk',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _openImageZoom(
                      dialogContext,
                      'Foto Usaha — ${application.businessName}',
                      photoUrl,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        photoUrl,
                        width: double.infinity,
                        height: 180,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          height: 100,
                          color: const Color(0xFFF1F5F9),
                          alignment: Alignment.center,
                          child: const Text('Gagal memuat foto usaha.'),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (docs.isNotEmpty) ...[
                  const Text(
                    'Dokumen Pendukung',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < docs.length; i++)
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _openImageZoom(
                            dialogContext,
                            'Dokumen ${i + 1} — ${application.businessName}',
                            docs[i],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              docs[i],
                              width: 96,
                              height: 96,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                width: 96,
                                height: 96,
                                color: const Color(0xFFF1F5F9),
                                alignment: Alignment.center,
                                child: const Icon(Icons.description_outlined),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                for (final entry in application.fields.entries)
                  if (entry.key != 'photo_url' && entry.key != 'document_urls')
                    _ApplicationDetail(
                      label: _fieldLabel(entry.key),
                      value: _fieldValue(entry.value),
                    ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  String _displayOptional(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? '—' : trimmed;
  }

  String _fieldLabel(String field) => field
      .split('_')
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');

  String _fieldValue(dynamic value) {
    if (value == null) return '—';
    if (value is String) return _displayOptional(value);
    if (value is Map || value is List) return jsonEncode(value);
    return value.toString();
  }

  Future<void> _reviewApplication(
    BuildContext context,
    SellerApplication application,
    String decision,
  ) async {
    final isApproval = decision == 'approve';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isApproval ? 'Terima pengajuan?' : 'Tolak pengajuan?'),
        content: Text(
          isApproval
              ? 'Pengajuan ${application.businessName} akan diterima dan akun '
                    'Buyer pemohon akan diubah menjadi Seller.'
              : 'Pengajuan ${application.businessName} akan ditolak.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: isApproval
                ? null
                : FilledButton.styleFrom(
                    backgroundColor: SuperAdminUiTheme.danger,
                  ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(isApproval ? 'Terima' : 'Tolak'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await controller.reviewApplication(
        applicationId: application.id,
        decision: decision,
      );
      if (context.mounted) {
        _showMessage(
          context,
          isApproval
              ? 'Pengajuan diterima; role Buyer pemohon diubah menjadi Seller.'
              : 'Pengajuan berhasil ditolak.',
        );
      }
    } on SellerApplicationsApiException catch (error) {
      if (context.mounted) _showMessage(context, error.message, isError: true);
    } on FormatException catch (error) {
      if (context.mounted) _showMessage(context, error.message, isError: true);
    }
  }

  Future<bool> _confirmDelete(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: SuperAdminUiTheme.danger,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(confirmLabel),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _deleteApplication(
    BuildContext context,
    SellerApplication application,
  ) async {
    final confirmed = await _confirmDelete(
      context,
      title: 'Hapus pengajuan seller?',
      message:
          'Pengajuan ${application.businessName} akan dihapus permanen. '
          'Akun pemohon dan file Storage tidak dihapus. Jika pengajuan sudah '
          'disetujui, role Seller pemohon tetap aktif.',
      confirmLabel: 'Hapus pengajuan',
    );
    if (!confirmed || !context.mounted) return;

    try {
      await controller.deleteApplication(application.id);
      if (context.mounted) {
        _showMessage(context, 'Pengajuan seller berhasil dihapus.');
      }
    } on SellerApplicationsApiException catch (error) {
      if (context.mounted) _showMessage(context, error.message, isError: true);
    } on FormatException catch (error) {
      if (context.mounted) _showMessage(context, error.message, isError: true);
    }
  }

  Future<void> _deleteSelectedApplications(BuildContext context) async {
    final count = controller.selectedApplicationIds.length;
    if (count == 0) return;
    final confirmed = await _confirmDelete(
      context,
      title: 'Hapus pengajuan terpilih?',
      message:
          '$count pengajuan akan dihapus permanen. '
          'Akun pemohon dan file Storage tidak dihapus. Jika pengajuan sudah '
          'disetujui, role Seller pemohon tetap aktif.',
      confirmLabel: 'Hapus $count pengajuan',
    );
    if (!confirmed || !context.mounted) return;

    try {
      final result = await controller.deleteSelectedApplications();
      if (context.mounted) {
        _showMessage(
          context,
          result.message ??
              '${result.deletedIds.length} pengajuan seller berhasil dihapus.',
          isError: result.message != null,
        );
      }
    } on SellerApplicationsApiException catch (error) {
      if (context.mounted) _showMessage(context, error.message, isError: true);
    } on FormatException catch (error) {
      if (context.mounted) _showMessage(context, error.message, isError: true);
    }
  }

  void _showMessage(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError
              ? SuperAdminUiTheme.danger
              : _sellerApplicationsPrimary,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final page = controller.page;
    final items = page?.items ?? const <SellerApplication>[];
    if (page != null) {
      AdminSearchIndexScope.update(context, 'Pengajuan Seller', [
        for (final application in items)
          AdminSearchEntry(
            section: 'Pengajuan Seller',
            title: application.businessName.isEmpty
                ? application.applicantName
                : application.businessName,
            subtitle: '${application.applicantName} · ${application.status}',
            searchableValues: [
              application.id,
              application.userId,
              application.businessCategory,
              application.address,
              application.phone,
              application.description,
            ],
          ),
      ]);
    }
    final start = page == null || page.total == 0 ? 0 : page.offset + 1;
    final end = page == null
        ? 0
        : (page.offset + page.items.length).clamp(0, page.total);

    return Container(
      color: _sellerApplicationsSurface,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Pengajuan Seller',
            style: TextStyle(
              color: _sellerApplicationsText,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Daftar pengajuan toko dari tabel seller_applications.',
            style: TextStyle(color: _sellerApplicationsSecondary, fontSize: 13),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: _sellerApplicationsBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Row(
                      children: [
                        _ApplicationsToolButton(
                          icon: Icons.delete_outline,
                          label: 'Hapus pilihan',
                          color: _sellerApplicationsDanger,
                          onTap:
                              controller.selectedApplicationIds.isEmpty ||
                                  controller.isDeleting ||
                                  controller.isReviewing
                              ? null
                              : () => _deleteSelectedApplications(context),
                        ),
                        if (controller.selectedApplicationIds.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Text(
                            '${controller.selectedApplicationIds.length} dipilih',
                            style: const TextStyle(
                              color: _sellerApplicationsSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const Spacer(),
                        if (page != null)
                          Text(
                            '${page.total} pengajuan',
                            style: const TextStyle(
                              color: _sellerApplicationsSecondary,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: _sellerApplicationsBorder),
                  if (controller.isLoading && page == null)
                    const Expanded(
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (controller.errorMessage != null && page == null)
                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              controller.errorMessage!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: _sellerApplicationsText,
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: controller.isLoading
                                  ? null
                                  : controller.loadApplications,
                              child: const Text('Coba lagi'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else ...[
                    if (controller.errorMessage != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                        child: _ApplicationsInlineError(
                          message: controller.errorMessage!,
                        ),
                      ),
                    if (controller.isLoading ||
                        controller.isDeleting ||
                        controller.isReviewing)
                      const LinearProgressIndicator(minHeight: 2),
                    Expanded(
                      child: items.isEmpty
                          ? Center(
                              child: Text(
                                controller.errorMessage ??
                                    'Belum ada pengajuan seller.',
                                style: const TextStyle(
                                  color: _sellerApplicationsSecondary,
                                ),
                              ),
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                final tableWidth = constraints.maxWidth < 1100
                                    ? 1100.0
                                    : constraints.maxWidth;
                                return SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: SizedBox(
                                    width: tableWidth,
                                    child: SingleChildScrollView(
                                      child: _ApplicationsTable(
                                        applications: items,
                                        selectedIds:
                                            controller.selectedApplicationIds,
                                        enabled:
                                            !controller.isDeleting &&
                                            !controller.isReviewing &&
                                            !controller.isLoading,
                                        onToggle: controller.toggleApplication,
                                        onTogglePage:
                                            controller.togglePageSelection,
                                        onDetails: (application) =>
                                            _showDetails(context, application),
                                        onApprove: (application) =>
                                            _reviewApplication(
                                              context,
                                              application,
                                              'approve',
                                            ),
                                        onReject: (application) =>
                                            _reviewApplication(
                                              context,
                                              application,
                                              'reject',
                                            ),
                                        onDelete: (application) =>
                                            _deleteApplication(
                                              context,
                                              application,
                                            ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    const Divider(height: 1, color: _sellerApplicationsBorder),
                    _ApplicationsPagination(
                      start: start,
                      end: end,
                      total: page?.total ?? 0,
                      onPrevious:
                          controller.isLoading ||
                              controller.isDeleting ||
                              controller.offset == 0
                          ? null
                          : controller.loadPreviousPage,
                      onNext:
                          controller.isLoading ||
                              controller.isDeleting ||
                              page == null ||
                              controller.offset + page.items.length >=
                                  page.total
                          ? null
                          : controller.loadNextPage,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ApplicationsToolButton extends StatelessWidget {
  const _ApplicationsToolButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: enabled
                ? _sellerApplicationsBorder
                : _sellerApplicationsBorder.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: enabled
                  ? color
                  : _sellerApplicationsSecondary.withValues(alpha: 0.4),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: enabled
                    ? _sellerApplicationsText
                    : _sellerApplicationsSecondary.withValues(alpha: 0.5),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ApplicationsInlineError extends StatelessWidget {
  const _ApplicationsInlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _sellerApplicationsDangerLight,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline,
            size: 16,
            color: _sellerApplicationsDanger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: _sellerApplicationsDanger,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ApplicationsPagination extends StatelessWidget {
  const _ApplicationsPagination({
    required this.start,
    required this.end,
    required this.total,
    required this.onPrevious,
    required this.onNext,
  });

  final int start;
  final int end;
  final int total;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Text(
            total == 0
                ? 'Tidak ada data'
                : 'Menampilkan $start–$end dari $total',
            style: const TextStyle(
              color: _sellerApplicationsSecondary,
              fontSize: 12,
            ),
          ),
          const Spacer(),
          _ApplicationPageButton(
            tooltip: 'Halaman sebelumnya',
            label: 'Sebelumnya',
            icon: Icons.chevron_left_rounded,
            onPressed: onPrevious,
          ),
          const SizedBox(width: 6),
          _ApplicationPageButton(
            tooltip: 'Halaman berikutnya',
            label: 'Berikutnya',
            icon: Icons.chevron_right_rounded,
            iconAfter: true,
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

class _ApplicationPageButton extends StatelessWidget {
  const _ApplicationPageButton({
    required this.tooltip,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.iconAfter = false,
  });

  final String tooltip;
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool iconAfter;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: _sellerApplicationsText,
          disabledForegroundColor: _sellerApplicationsSecondary.withValues(
            alpha: 0.4,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!iconAfter) Icon(icon, size: 16),
            if (!iconAfter) const SizedBox(width: 2),
            Text(label),
            if (iconAfter) const SizedBox(width: 2),
            if (iconAfter) Icon(icon, size: 16),
          ],
        ),
      ),
    );
  }
}

class _ApplicationsTable extends StatelessWidget {
  const _ApplicationsTable({
    required this.applications,
    required this.selectedIds,
    required this.enabled,
    required this.onToggle,
    required this.onTogglePage,
    required this.onDetails,
    required this.onApprove,
    required this.onReject,
    required this.onDelete,
  });

  final List<SellerApplication> applications;
  final Set<String> selectedIds;
  final bool enabled;
  final void Function(String applicationId, bool selected) onToggle;
  final void Function(List<SellerApplication> applications, bool selected)
  onTogglePage;
  final ValueChanged<SellerApplication> onDetails;
  final ValueChanged<SellerApplication> onApprove;
  final ValueChanged<SellerApplication> onReject;
  final ValueChanged<SellerApplication> onDelete;

  @override
  Widget build(BuildContext context) {
    final allSelected =
        applications.isNotEmpty &&
        applications.every(
          (application) => selectedIds.contains(application.id),
        );
    final someSelected =
        applications.any(
          (application) => selectedIds.contains(application.id),
        ) &&
        !allSelected;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: _sellerApplicationsBorder),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: Tooltip(
                  message: 'Pilih semua di halaman ini',
                  child: Checkbox(
                    value: someSelected ? null : allSelected,
                    tristate: true,
                    onChanged: enabled
                        ? (selected) =>
                              onTogglePage(applications, selected ?? false)
                        : null,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    side: const BorderSide(
                      color: _sellerApplicationsBorder,
                      width: 1.5,
                    ),
                    activeColor: _sellerApplicationsPrimary,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                flex: 3,
                child: _ApplicationHeaderCell(label: 'Pemohon'),
              ),
              const Expanded(
                flex: 3,
                child: _ApplicationHeaderCell(label: 'Usaha'),
              ),
              const Expanded(
                flex: 3,
                child: _ApplicationHeaderCell(label: 'Dokumen'),
              ),
              const Expanded(
                flex: 1,
                child: _ApplicationHeaderCell(label: 'Status'),
              ),
              const SizedBox(
                width: 144,
                child: Text(
                  'Aksi',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: _sellerApplicationsSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        ...applications.asMap().entries.map((entry) {
          final application = entry.value;
          final isSelected = selectedIds.contains(application.id);
          return _ApplicationRow(
            application: application,
            selected: isSelected,
            enabled: enabled,
            isLast: entry.key == applications.length - 1,
            onToggle: (selected) => onToggle(application.id, selected),
            onDetails: () => onDetails(application),
            onApprove: () => onApprove(application),
            onReject: () => onReject(application),
            onDelete: () => onDelete(application),
          );
        }),
      ],
    );
  }
}

class _ApplicationHeaderCell extends StatelessWidget {
  const _ApplicationHeaderCell({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: _sellerApplicationsText,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _ApplicationRow extends StatelessWidget {
  const _ApplicationRow({
    required this.application,
    required this.selected,
    required this.enabled,
    required this.isLast,
    required this.onToggle,
    required this.onDetails,
    required this.onApprove,
    required this.onReject,
    required this.onDelete,
  });

  final SellerApplication application;
  final bool selected;
  final bool enabled;
  final bool isLast;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDetails;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isPending = application.status.trim().toUpperCase() == 'PENDING';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: selected ? _sellerApplicationsPrimaryLight : null,
        border: isLast
            ? null
            : const Border(
                bottom: BorderSide(
                  color: _sellerApplicationsBorder,
                  width: 0.5,
                ),
              ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: Checkbox(
              value: selected,
              onChanged: enabled ? (value) => onToggle(value ?? false) : null,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              side: const BorderSide(
                color: _sellerApplicationsBorder,
                width: 1.5,
              ),
              activeColor: _sellerApplicationsPrimary,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Row(
              children: [
                _ApplicationPhoto(url: application.photoUrl),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        application.applicantName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _sellerApplicationsText,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatSubmissionDate(application.fields['created_at']),
                        style: const TextStyle(
                          color: _sellerApplicationsSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  application.businessName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _sellerApplicationsText,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  application.businessCategory,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _sellerApplicationsSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: _ApplicationDocumentUrls(urls: application.documentUrls),
          ),
          Expanded(child: _ApplicationStatus(status: application.status)),
          SizedBox(
            width: 192,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _ApplicationActionIcon(
                  tooltip: 'Lihat detail pengajuan',
                  icon: Icons.visibility_outlined,
                  color: _sellerApplicationsPrimary,
                  onPressed: onDetails,
                ),
                if (isPending) ...[
                  _ApplicationActionIcon(
                    tooltip: 'Terima pengajuan',
                    icon: Icons.check_circle_outline,
                    color: SuperAdminUiTheme.success,
                    onPressed: enabled ? onApprove : null,
                  ),
                  _ApplicationActionIcon(
                    tooltip: 'Tolak pengajuan',
                    icon: Icons.cancel_outlined,
                    color: SuperAdminUiTheme.danger,
                    onPressed: enabled ? onReject : null,
                  ),
                ],
                _ApplicationActionIcon(
                  tooltip: 'Hapus pengajuan',
                  icon: Icons.delete_outline,
                  color: _sellerApplicationsDanger,
                  onPressed: enabled ? onDelete : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ApplicationActionIcon extends StatelessWidget {
  const _ApplicationActionIcon({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        color: color,
        disabledColor: _sellerApplicationsSecondary.withValues(alpha: 0.3),
        splashRadius: 16,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      ),
    );
  }
}

String _formatSubmissionDate(dynamic value) {
  if (value is! String) return '—';
  final date = DateTime.tryParse(value);
  if (date == null) return value;
  final localDate = date.toLocal();
  String twoDigits(int part) => part.toString().padLeft(2, '0');
  return '${twoDigits(localDate.day)}/${twoDigits(localDate.month)}/'
      '${localDate.year} ${twoDigits(localDate.hour)}:'
      '${twoDigits(localDate.minute)}';
}

class _ApplicationPhoto extends StatelessWidget {
  const _ApplicationPhoto({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final imageUrl = url?.trim();
    if (imageUrl == null || imageUrl.isEmpty) return const Text('—');
    return Tooltip(
      message: imageUrl,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.network(
          imageUrl,
          width: 48,
          height: 48,
          cacheWidth: (48 * MediaQuery.devicePixelRatioOf(context)).round(),
          cacheHeight: (48 * MediaQuery.devicePixelRatioOf(context)).round(),
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => const SizedBox(
            width: 48,
            height: 48,
            child: Icon(Icons.broken_image_outlined),
          ),
        ),
      ),
    );
  }
}

class _ApplicationDocumentUrls extends StatelessWidget {
  const _ApplicationDocumentUrls({required this.urls});

  final List<String> urls;

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const Text('—');
    return SizedBox(
      width: 220,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final url in urls)
            Tooltip(
              message: url,
              child: Text(
                url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _sellerApplicationsPrimary,
                  decoration: TextDecoration.underline,
                  fontSize: 12,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ApplicationDetail extends StatelessWidget {
  const _ApplicationDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: _sellerApplicationsSecondary,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 3),
          SelectableText(
            value,
            style: const TextStyle(color: _sellerApplicationsText),
          ),
        ],
      ),
    );
  }
}

class _ApplicationStatus extends StatelessWidget {
  const _ApplicationStatus({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalizedStatus = status.trim().toUpperCase();
    final (Color foreground, Color background) = switch (normalizedStatus) {
      'APPROVED' => (SuperAdminUiTheme.success, SuperAdminUiTheme.successSoft),
      'REJECTED' => (SuperAdminUiTheme.danger, SuperAdminUiTheme.dangerSoft),
      _ => (SuperAdminUiTheme.warning, SuperAdminUiTheme.warningSoft),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        normalizedStatus.isEmpty ? 'UNKNOWN' : normalizedStatus,
        style: TextStyle(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
