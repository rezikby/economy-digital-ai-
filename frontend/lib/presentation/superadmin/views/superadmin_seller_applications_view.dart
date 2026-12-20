part of '../screens/superadmin_seller_applications_screen.dart';

class _SuperAdminSellerApplicationsView extends StatelessWidget {
  const _SuperAdminSellerApplicationsView({required this.controller});

  final SellerApplicationsController controller;

  Future<void> _showDetails(
    BuildContext context,
    SellerApplication application,
  ) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(application.businessName),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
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
                : FilledButton.styleFrom(backgroundColor: Colors.red),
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
                style: FilledButton.styleFrom(backgroundColor: Colors.red),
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
          backgroundColor: isError ? Colors.red : _sellerApplicationsPrimary,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final page = controller.page;
    final items = page?.items ?? const <SellerApplication>[];
    final start = page == null || page.total == 0 ? 0 : page.offset + 1;
    final end = page == null
        ? 0
        : (page.offset + page.items.length).clamp(0, page.total);
    final allSelected =
        items.isNotEmpty &&
        items.every(
          (application) =>
              controller.selectedApplicationIds.contains(application.id),
        );

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pengajuan Seller',
                      style: TextStyle(
                        color: _sellerApplicationsText,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Daftar pengajuan toko dari tabel seller_applications.',
                      style: TextStyle(
                        color: _sellerApplicationsSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang pengajuan',
                onPressed: controller.isLoading
                    ? null
                    : controller.loadApplications,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (controller.isLoading && page == null)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (controller.errorMessage != null && page == null)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      controller.errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _sellerApplicationsText),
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
            if (controller.isLoading) const LinearProgressIndicator(),
            if (controller.errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                controller.errorMessage!,
                style: const TextStyle(color: Colors.red),
              ),
            ],
            if (controller.selectedApplicationIds.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _sellerApplicationsSurface,
                  border: Border.all(color: const Color(0xFFE5EAF3)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${controller.selectedApplicationIds.length} '
                        'pengajuan dipilih',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: controller.isDeleting || controller.isLoading
                          ? null
                          : () => _deleteSelectedApplications(context),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.red,
                      ),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Hapus pilihan'),
                    ),
                  ],
                ),
              ),
            ],
            Expanded(
              child: page == null || items.isEmpty
                  ? const Center(
                      child: Text(
                        'Belum ada pengajuan seller.',
                        style: TextStyle(color: _sellerApplicationsSecondary),
                      ),
                    )
                  : SingleChildScrollView(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          headingRowColor: const WidgetStatePropertyAll(
                            _sellerApplicationsSurface,
                          ),
                          columns: [
                            DataColumn(
                              label: Tooltip(
                                message: 'Pilih semua di halaman ini',
                                child: Checkbox(
                                  tristate: true,
                                  value:
                                      controller.selectedApplicationIds.isEmpty
                                      ? false
                                      : allSelected
                                      ? true
                                      : null,
                                  onChanged:
                                      controller.isDeleting ||
                                          controller.isReviewing ||
                                          controller.isLoading
                                      ? null
                                      : (selected) {
                                          controller.togglePageSelection(
                                            items,
                                            selected == true,
                                          );
                                        },
                                ),
                              ),
                            ),
                            const DataColumn(label: Text('Foto')),
                            const DataColumn(label: Text('Nama pemohon')),
                            const DataColumn(label: Text('Waktu pengajuan')),
                            const DataColumn(label: Text('Nama usaha')),
                            const DataColumn(label: Text('Kategori')),
                            const DataColumn(label: Text('Dokumen')),
                            const DataColumn(label: Text('Status')),
                            const DataColumn(label: Text('Aksi')),
                          ],
                          rows: [
                            for (final application in items)
                              DataRow(
                                key: ValueKey(application.id),
                                selected: controller.selectedApplicationIds
                                    .contains(application.id),
                                cells: [
                                  DataCell(
                                    Tooltip(
                                      message:
                                          'Pilih ${application.businessName}',
                                      child: Checkbox(
                                        value: controller.selectedApplicationIds
                                            .contains(application.id),
                                        onChanged:
                                            controller.isDeleting ||
                                                controller.isReviewing
                                            ? null
                                            : (selected) {
                                                controller.toggleApplication(
                                                  application.id,
                                                  selected == true,
                                                );
                                              },
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    _ApplicationPhoto(
                                      url: application.photoUrl,
                                    ),
                                  ),
                                  DataCell(
                                    SizedBox(
                                      width: 150,
                                      child: Text(
                                        application.applicantName,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      _formatSubmissionDate(
                                        application.fields['created_at'],
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    SizedBox(
                                      width: 160,
                                      child: Text(
                                        application.businessName,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  DataCell(Text(application.businessCategory)),
                                  DataCell(
                                    _ApplicationDocumentUrls(
                                      urls: application.documentUrls,
                                    ),
                                  ),
                                  DataCell(
                                    _ApplicationStatus(
                                      status: application.status,
                                    ),
                                  ),
                                  DataCell(
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Lihat detail pengajuan',
                                          onPressed: () => _showDetails(
                                            context,
                                            application,
                                          ),
                                          icon: const Icon(
                                            Icons.visibility_outlined,
                                            color: _sellerApplicationsPrimary,
                                          ),
                                        ),
                                        if (application.status
                                                .trim()
                                                .toUpperCase() ==
                                            'PENDING') ...[
                                          IconButton(
                                            tooltip: 'Terima pengajuan',
                                            onPressed: controller.isReviewing
                                                ? null
                                                : () => _reviewApplication(
                                                    context,
                                                    application,
                                                    'approve',
                                                  ),
                                            icon: const Icon(
                                              Icons.check_circle_outline,
                                              color: Color(0xFF067647),
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Tolak pengajuan',
                                            onPressed: controller.isReviewing
                                                ? null
                                                : () => _reviewApplication(
                                                    context,
                                                    application,
                                                    'reject',
                                                  ),
                                            icon: const Icon(
                                              Icons.cancel_outlined,
                                              color: Color(0xFFB42318),
                                            ),
                                          ),
                                        ],
                                        IconButton(
                                          tooltip: 'Hapus pengajuan',
                                          onPressed:
                                              controller.isDeleting ||
                                                  controller.isReviewing
                                              ? null
                                              : () => _deleteApplication(
                                                  context,
                                                  application,
                                                ),
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            color: Color(0xFFB42318),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Menampilkan $start–$end dari ${page?.total ?? 0} pengajuan',
                    style: const TextStyle(
                      color: _sellerApplicationsSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Halaman sebelumnya',
                  onPressed: controller.isLoading || controller.offset == 0
                      ? null
                      : controller.loadPreviousPage,
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip: 'Halaman berikutnya',
                  onPressed:
                      controller.isLoading ||
                          page == null ||
                          controller.offset + page.items.length >= page.total
                      ? null
                      : controller.loadNextPage,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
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
      'APPROVED' => (const Color(0xFF067647), const Color(0xFFECFDF3)),
      'REJECTED' => (const Color(0xFFB42318), const Color(0xFFFEF3F2)),
      _ => (const Color(0xFFB54708), const Color(0xFFFFFAEB)),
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
