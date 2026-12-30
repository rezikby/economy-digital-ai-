import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/models/complaint_models.dart';
import '../../data/repositories/complaint_repository.dart';

Color complaintStatusColor(String status) {
  return switch (status.toUpperCase()) {
    'OPEN' => const Color(0xFFD97706),
    'WAITING_SELLER' => const Color(0xFFEA580C),
    'WAITING_BUYER' => const Color(0xFF2563EB),
    'UNDER_REVIEW' => const Color(0xFF7C3AED),
    'RESOLVED' => const Color(0xFF15803D),
    'REJECTED' => const Color(0xFFB91C1C),
    'CLOSED' => const Color(0xFF475569),
    _ => const Color(0xFF64748B),
  };
}

String formatComplaintDateTime(DateTime? dt) {
  if (dt == null) return '-';
  final d = dt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

class ComplaintStatusBadge extends StatelessWidget {
  const ComplaintStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = complaintStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        complaintStatusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

Future<ComplaintItem?> showCreateComplaintDialog(
  BuildContext context, {
  required String orderId,
  required String orderTitle,
  ComplaintRepository? repository,
}) async {
  final repo = repository ?? ComplaintRepository();
  final titleCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  String selectedCategory = 'DAMAGED';
  Uint8List? imageBytes;
  String? imageName;
  String? imageContentType;
  String? formError;
  bool isSubmitting = false;

  final created = await showDialog<ComplaintItem>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Ajukan Komplain Pesanan'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  orderTitle,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F2D6B),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedCategory,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Kategori Masalah',
                    border: OutlineInputBorder(),
                  ),
                  items: complaintCategoryLabels.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: isSubmitting
                      ? null
                      : (v) {
                          if (v != null) {
                            setDialogState(() => selectedCategory = v);
                          }
                        },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  enabled: !isSubmitting,
                  decoration: const InputDecoration(
                    labelText: 'Judul Komplain',
                    hintText: 'Contoh: Kemasan penyok & barang pecah',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  enabled: !isSubmitting,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Deskripsi Masalah',
                    hintText: 'Jelaskan kendala secara detail (min. 10 karakter)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final picked = await ImagePicker().pickImage(
                            source: ImageSource.gallery,
                            maxWidth: 1600,
                            imageQuality: 85,
                          );
                          if (picked == null) return;
                          final lower = picked.name.toLowerCase();
                          String contentType;
                          if (lower.endsWith('.png')) {
                            contentType = 'image/png';
                          } else if (lower.endsWith('.webp')) {
                            contentType = 'image/webp';
                          } else if (lower.endsWith('.jpg') ||
                              lower.endsWith('.jpeg')) {
                            contentType = 'image/jpeg';
                          } else {
                            setDialogState(() {
                              formError =
                                  'Format foto harus JPG, PNG, atau WEBP.';
                            });
                            return;
                          }
                          final bytes = await picked.readAsBytes();
                          if (bytes.length > 5 * 1024 * 1024) {
                            setDialogState(() {
                              formError = 'Ukuran foto maksimal 5 MB.';
                            });
                            return;
                          }
                          setDialogState(() {
                            imageBytes = bytes;
                            imageName = picked.name;
                            imageContentType = contentType;
                            formError = null;
                          });
                        },
                  icon: const Icon(Icons.attach_file, size: 18),
                  label: Text(
                    imageName == null
                        ? 'Lampirkan Foto Bukti (Opsional)'
                        : 'Bukti: $imageName',
                  ),
                ),
                if (formError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    formError!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: isSubmitting ? null : () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: isSubmitting
                ? null
                : () async {
                    final title = titleCtrl.text.trim();
                    final desc = descCtrl.text.trim();
                    if (title.length < 3) {
                      setDialogState(
                        () => formError = 'Judul komplain minimal 3 karakter.',
                      );
                      return;
                    }
                    if (desc.length < 10) {
                      setDialogState(
                        () => formError = 'Deskripsi masalah minimal 10 karakter.',
                      );
                      return;
                    }
                    setDialogState(() {
                      isSubmitting = true;
                      formError = null;
                    });
                    try {
                      final item = await repo.createBuyerComplaint(
                        orderId: orderId,
                        category: selectedCategory,
                        title: title,
                        description: desc,
                      );
                      if (imageBytes != null &&
                          imageName != null &&
                          imageContentType != null) {
                        await repo.uploadBuyerAttachment(
                          complaintId: item.id,
                          bytes: imageBytes!,
                          fileName: imageName!,
                          contentType: imageContentType!,
                        );
                      }
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext, item);
                      }
                    } catch (e) {
                      setDialogState(() {
                        isSubmitting = false;
                        formError = e.toString();
                      });
                    }
                  },
            child: isSubmitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Kirim Komplain'),
          ),
        ],
      ),
    ),
  );

  titleCtrl.dispose();
  descCtrl.dispose();
  return created;
}

class ComplaintThreadScreen extends StatefulWidget {
  const ComplaintThreadScreen({
    super.key,
    required this.complaintId,
    required this.role,
    this.repository,
    this.accentColor = const Color(0xFF2563EB),
  });

  final String complaintId;
  final String role; // 'pembeli' | 'penjual' | 'superadmin'
  final ComplaintRepository? repository;
  final Color accentColor;

  @override
  State<ComplaintThreadScreen> createState() => _ComplaintThreadScreenState();
}

class _ComplaintThreadScreenState extends State<ComplaintThreadScreen> {
  late final ComplaintRepository _repository;
  final _replyController = TextEditingController();
  ComplaintDetail? _detail;
  bool _isLoading = true;
  bool _isSending = false;
  bool _isInternalNote = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? ComplaintRepository();
    _loadDetail();
  }

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final detail = switch (widget.role) {
        'penjual' => await _repository.fetchSellerComplaintDetail(
          widget.complaintId,
        ),
        'superadmin' => await _repository.fetchAdminComplaintDetail(
          widget.complaintId,
        ),
        _ => await _repository.fetchBuyerComplaintDetail(widget.complaintId),
      };
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? const Color(0xFFB91C1C) : null,
      ),
    );
  }

  Future<void> _sendReply() async {
    final body = _replyController.text.trim();
    if (body.isEmpty || _isSending) return;
    setState(() => _isSending = true);
    try {
      switch (widget.role) {
        case 'penjual':
          await _repository.replyAsSeller(
            complaintId: widget.complaintId,
            body: body,
          );
        case 'superadmin':
          await _repository.replyAsAdmin(
            complaintId: widget.complaintId,
            body: body,
            isInternal: _isInternalNote,
          );
        default:
          await _repository.replyAsBuyer(
            complaintId: widget.complaintId,
            body: body,
          );
      }
      _replyController.clear();
      if (_isInternalNote) {
        _showSnack('Catatan internal superadmin tersimpan.');
      }
      await _loadDetail();
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _pickAndUploadAttachment() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;
    final lower = picked.name.toLowerCase();
    String contentType;
    if (lower.endsWith('.png')) {
      contentType = 'image/png';
    } else if (lower.endsWith('.webp')) {
      contentType = 'image/webp';
    } else if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      contentType = 'image/jpeg';
    } else {
      _showSnack('Format file harus JPG, PNG, atau WEBP.', isError: true);
      return;
    }
    final bytes = await picked.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) {
      _showSnack('Ukuran lampiran maksimal 5 MB.', isError: true);
      return;
    }

    setState(() => _isSending = true);
    try {
      switch (widget.role) {
        case 'penjual':
          await _repository.uploadSellerAttachment(
            complaintId: widget.complaintId,
            bytes: bytes,
            fileName: picked.name,
            contentType: contentType,
          );
        case 'superadmin':
          await _repository.uploadAdminAttachment(
            complaintId: widget.complaintId,
            bytes: bytes,
            fileName: picked.name,
            contentType: contentType,
          );
        default:
          await _repository.uploadBuyerAttachment(
            complaintId: widget.complaintId,
            bytes: bytes,
            fileName: picked.name,
            contentType: contentType,
          );
      }
      _showSnack('Lampiran bukti berhasil diunggah.');
      await _loadDetail();
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _buyerEscalate() async {
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Minta Tinjauan Superadmin'),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Alasan Eskalasi',
            hintText: 'Jelaskan mengapa komplain perlu ditinjau admin',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, reasonCtrl.text.trim()),
            child: const Text('Eskalasi'),
          ),
        ],
      ),
    );
    reasonCtrl.dispose();
    if (reason == null || reason.length < 5) {
      if (reason != null) {
        _showSnack('Alasan eskalasi minimal 5 karakter.', isError: true);
      }
      return;
    }
    setState(() => _isSending = true);
    try {
      await _repository.escalateComplaint(
        complaintId: widget.complaintId,
        reason: reason,
      );
      _showSnack('Komplain berhasil dieskalasi ke Superadmin.');
      await _loadDetail();
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _buyerRespondProposal(String action) async {
    final noteCtrl = TextEditingController();
    bool escalate = action == 'reject';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            action == 'accept'
                ? 'Terima Proposal Penyelesaian'
                : 'Tolak Proposal Penyelesaian',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: action == 'accept'
                      ? 'Catatan (opsional)'
                      : 'Alasan penolakan',
                  border: const OutlineInputBorder(),
                ),
              ),
              if (action == 'reject') ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: escalate,
                  onChanged: (v) =>
                      setDialogState(() => escalate = v ?? false),
                  title: const Text(
                    'Sekaligus eskalasi ke Superadmin',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(action == 'accept' ? 'Setujui' : 'Tolak'),
            ),
          ],
        ),
      ),
    );
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (confirmed != true) return;
    setState(() => _isSending = true);
    try {
      await _repository.respondToProposal(
        complaintId: widget.complaintId,
        action: action,
        note: note,
        escalateToAdmin: action == 'reject' && escalate,
      );
      _showSnack(
        action == 'accept'
            ? 'Proposal disetujui. Komplain dinyatakan selesai.'
            : 'Proposal ditolak.',
      );
      await _loadDetail();
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _sellerProposeResolution() async {
    String selectedType = 'RESHIP';
    final noteCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Ajukan Proposal Penyelesaian'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedType,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Jenis Solusi',
                    border: OutlineInputBorder(),
                  ),
                  items: resolutionTypeLabels.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedType = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Detail Solusi',
                    hintText: 'Jelaskan tawaran solusi (min. 5 karakter)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Ajukan Solusi'),
            ),
          ],
        ),
      ),
    );
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (confirmed != true) return;
    if (note.length < 5) {
      _showSnack('Detail solusi minimal 5 karakter.', isError: true);
      return;
    }
    setState(() => _isSending = true);
    try {
      await _repository.proposeResolution(
        complaintId: widget.complaintId,
        resolutionType: selectedType,
        note: note,
      );
      _showSnack('Proposal penyelesaian dikirim ke pembeli.');
      await _loadDetail();
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _adminDecide() async {
    String decisionStatus = 'RESOLVED';
    String resolutionType = 'REFUND';
    bool closeImmediately = false;
    final noteCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Keputusan Superadmin'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: decisionStatus,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Hasil Keputusan',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'RESOLVED',
                        child: Text('RESOLVED (Selesai / Dikabulkan)'),
                      ),
                      DropdownMenuItem(
                        value: 'REJECTED',
                        child: Text('REJECTED (Komplain Ditolak)'),
                      ),
                      DropdownMenuItem(
                        value: 'CLOSED',
                        child: Text('CLOSED (Putuskan & Tutup)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() => decisionStatus = v);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: resolutionType,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Jenis Penyelesaian',
                      border: OutlineInputBorder(),
                    ),
                    items: resolutionTypeLabels.entries
                        .map(
                          (e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() => resolutionType = v);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Alasan Keputusan',
                      hintText: 'Catat dasar keputusan & bukti (min. 5 karakter)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (decisionStatus != 'CLOSED') ...[
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: closeImmediately,
                      onChanged: (v) =>
                          setDialogState(() => closeImmediately = v ?? false),
                      title: const Text(
                        'Langsung tutup komplain setelah keputusan',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Simpan Keputusan'),
            ),
          ],
        ),
      ),
    );

    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (confirmed != true) return;
    if (note.length < 5) {
      _showSnack('Alasan keputusan minimal 5 karakter.', isError: true);
      return;
    }
    setState(() => _isSending = true);
    try {
      await _repository.submitAdminDecision(
        complaintId: widget.complaintId,
        decisionStatus: decisionStatus,
        resolutionType: resolutionType,
        decisionNote: note,
        closeImmediately: closeImmediately,
      );
      _showSnack('Keputusan superadmin berhasil dicatat.');
      await _loadDetail();
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _adminChangeStatus(String currentStatus) async {
    String selectedStatus = currentStatus;
    final noteCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Ubah Status Komplain'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedStatus,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Status Baru',
                  border: OutlineInputBorder(),
                ),
                items: complaintStatusLabels.entries
                    .map(
                      (e) => DropdownMenuItem(
                        value: e.key,
                        child: Text('${e.key} (${e.value})'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedStatus = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Catatan perubahan (opsional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Perbarui'),
            ),
          ],
        ),
      ),
    );
    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (confirmed != true) return;
    setState(() => _isSending = true);
    try {
      await _repository.updateComplaintStatus(
        complaintId: widget.complaintId,
        status: selectedStatus,
        note: note,
      );
      _showSnack('Status komplain diperbarui menjadi $selectedStatus.');
      await _loadDetail();
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _adminReopen() async {
    final noteCtrl = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Buka Kembali Komplain'),
        content: TextField(
          controller: noteCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Alasan Pembukaan Kembali',
            hintText: 'Minimal 5 karakter',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, noteCtrl.text.trim()),
            child: const Text('Buka Kembali'),
          ),
        ],
      ),
    );
    noteCtrl.dispose();
    if (note == null) return;
    if (note.length < 5) {
      _showSnack('Alasan pembukaan kembali minimal 5 karakter.', isError: true);
      return;
    }
    setState(() => _isSending = true);
    try {
      await _repository.reopenComplaint(
        complaintId: widget.complaintId,
        note: note,
      );
      _showSnack('Komplain dibuka kembali (UNDER_REVIEW).');
      await _loadDetail();
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _adminModerateAttachment(
    ComplaintAttachment att,
    String status,
  ) async {
    setState(() => _isSending = true);
    try {
      await _repository.moderateAttachment(
        complaintId: widget.complaintId,
        attachmentId: att.id,
        moderationStatus: status,
      );
      _showSnack('Lampiran dimoderasi menjadi $status.');
      await _loadDetail();
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7FC),
        appBar: AppBar(
          title: Text(detail?.complaint.ticketNumber ?? 'Detail Komplain'),
          backgroundColor: widget.accentColor,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              tooltip: 'Muat ulang',
              icon: const Icon(Icons.refresh),
              onPressed: _isLoading ? null : _loadDetail,
            ),
          ],
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Color(0xFFDCE7FF),
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Percakapan & Bukti'),
              Tab(text: 'Riwayat & Audit'),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Colors.red,
                        size: 40,
                      ),
                      const SizedBox(height: 10),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _loadDetail,
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                ),
              )
            : detail == null
            ? const SizedBox.shrink()
            : TabBarView(
                children: [
                  _buildConversationTab(detail),
                  _buildHistoryTab(detail),
                ],
              ),
      ),
    );
  }

  Widget _buildConversationTab(ComplaintDetail detail) {
    final c = detail.complaint;
    final isClosed = c.isClosed;
    final canReply =
        widget.role == 'superadmin' ? (!isClosed || _isInternalNote) : !isClosed;

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadDetail,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildSummaryHeaderCard(c),
                const SizedBox(height: 12),
                _buildRoleActionsBar(c),
                if (detail.attachments.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildAttachmentsSection(detail.attachments),
                ],
                const SizedBox(height: 12),
                const Text(
                  'Thread Percakapan',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: Color(0xFF0F2D6B),
                  ),
                ),
                const SizedBox(height: 8),
                ...detail.messages.map(_buildMessageCard),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        _buildComposer(isClosed: isClosed, canReply: canReply),
      ],
    );
  }

  Widget _buildSummaryHeaderCard(ComplaintItem c) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  c.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F2D6B),
                  ),
                ),
              ),
              ComplaintStatusBadge(status: c.status),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _InfoChip(label: c.ticketNumber),
              _InfoChip(label: c.categoryLabel),
              if (c.orderSummary?.productName != null)
                _InfoChip(label: c.orderSummary!.productName!),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Pembeli: ${c.buyerName}  •  Penjual: ${c.sellerName}',
            style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
          ),
          if (c.estimatedResponseAt != null)
            Text(
              'Estimasi respons: ${formatComplaintDateTime(c.estimatedResponseAt)}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          const SizedBox(height: 8),
          Text(c.description, style: const TextStyle(fontSize: 13.5)),
          if (c.hasActiveProposal) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Proposal Penjual: ${resolutionTypeLabel(c.proposedResolutionType ?? '')}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                  if (c.proposedResolutionNote != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(c.proposedResolutionNote!),
                    ),
                ],
              ),
            ),
          ],
          if (c.decisionResolutionType != null &&
              c.decisionResolutionType!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Keputusan: ${resolutionTypeLabel(c.decisionResolutionType!)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF15803D),
                    ),
                  ),
                  if (c.decisionNote != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(c.decisionNote!),
                    ),
                  if (widget.role == 'penjual' &&
                      c.decisionResolutionType?.toUpperCase() == 'RESHIP') ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                        ),
                        onPressed: _isSending ? null : () => _createReshipOrder(c),
                        icon: const Icon(Icons.local_shipping_outlined, size: 18),
                        label: const Text('Buat Pengiriman Ulang (Rp 0)'),
                      ),
                    ),
                  ],
                  if (c.decisionResolutionType?.toUpperCase() == 'REFUND') ...[
                    const SizedBox(height: 10),
                    _buildRefundActionSection(c),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRefundActionSection(ComplaintItem c) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _repository.fetchRefundInfo(c.id),
      builder: (context, snapshot) {
        final info = snapshot.data ?? const <String, dynamic>{};
        final bankName = (info['bank_name'] ?? '').toString().trim();
        final accNum = (info['account_number'] ?? '').toString().trim();
        final accHolder = (info['account_holder'] ?? '').toString().trim();
        final hasAccount = bankName.isNotEmpty && accNum.isNotEmpty;
        final isRefunded =
            (info['status'] ?? '').toString().toUpperCase() == 'REFUNDED';
        final refundAmount = info['refund_amount'];
        final refundNote = (info['note'] ?? '').toString().trim();
        final infoProofUrl = (info['proof_url'] ?? '').toString().trim();

        // Cari lampiran bukti_refund_* terbaru dari Supabase Storage agar tetap
        // muncul meski Vercel cold start atau signed URL lama kedaluwarsa.
        String attachmentProofUrl = '';
        for (final att in (_detail?.attachments ?? const <ComplaintAttachment>[]).reversed) {
          if (att.isImage &&
              att.fileName.toLowerCase().startsWith('bukti_refund_') &&
              att.moderationStatus != 'REMOVED' &&
              (att.signedUrl ?? '').isNotEmpty) {
            attachmentProofUrl = att.signedUrl!;
            break;
          }
        }
        final proofUrl = attachmentProofUrl.isNotEmpty
            ? attachmentProofUrl
            : infoProofUrl;
        final hasRefundProof = proofUrl.isNotEmpty;
        final showDone = isRefunded || hasRefundProof;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFBBF7D0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 16,
                    color: Color(0xFF15803D),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    showDone
                        ? 'Pengembalian Dana Selesai ✓'
                        : 'Proses Pengembalian Dana (Refund)',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: Color(0xFF15803D),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (hasAccount)
                Text(
                  'Rekening Tujuan Pembeli: $bankName $accNum a.n. $accHolder',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B),
                  ),
                )
              else if (!showDone)
                const Text(
                  'Menunggu pembeli mengisi rekening / e-wallet tujuan pengembalian dana.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              if (isRefunded) ...[
                const SizedBox(height: 4),
                Text(
                  'Nominal ditransfer: Rp ${refundAmount ?? 0}${refundNote.isNotEmpty ? ' • $refundNote' : ''}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF166534),
                  ),
                ),
              ],
              if (hasRefundProof) ...[
                const SizedBox(height: 8),
                const Text(
                  'Bukti Transfer Refund (ketuk untuk perbesar):',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _openImagePreviewDialog(
                    'Bukti Transfer Refund',
                    proofUrl,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      proofUrl,
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Foto bukti refund belum dapat dimuat.',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (widget.role == 'pembeli' && !showDone) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                    ),
                    onPressed: _isSending
                        ? null
                        : () => _openBuyerRefundAccountDialog(c, info),
                    icon: const Icon(Icons.account_balance_outlined, size: 17),
                    label: Text(
                      hasAccount
                          ? 'Ubah Rekening Tujuan Refund'
                          : 'Isi Rekening Tujuan Refund',
                    ),
                  ),
                ),
              ],
              if (widget.role == 'penjual' && !showDone) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF15803D),
                    ),
                    onPressed: _isSending
                        ? null
                        : () => _openSellerRefundProofDialog(c),
                    icon: const Icon(Icons.upload_file_outlined, size: 17),
                    label: const Text('Upload Bukti Transfer Refund'),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _openBuyerRefundAccountDialog(
    ComplaintItem c,
    Map<String, dynamic> existing,
  ) async {
    final bankCtrl = TextEditingController(
      text: (existing['bank_name'] ?? '').toString(),
    );
    final numCtrl = TextEditingController(
      text: (existing['account_number'] ?? '').toString(),
    );
    final holderCtrl = TextEditingController(
      text: (existing['account_holder'] ?? '').toString(),
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rekening Tujuan Refund'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: bankCtrl,
                decoration: const InputDecoration(
                  labelText: 'Bank / E-Wallet (BCA, BRI, DANA, dll)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: numCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Nomor Rekening / E-Wallet',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: holderCtrl,
                decoration: const InputDecoration(
                  labelText: 'Atas Nama',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (ok == true && mounted) {
      if (bankCtrl.text.trim().length < 2 ||
          numCtrl.text.trim().length < 4 ||
          holderCtrl.text.trim().length < 2) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Bank, nomor rekening, dan atas nama wajib diisi.'),
          ),
        );
      } else {
        setState(() => _isSending = true);
        try {
          await _repository.submitBuyerRefundAccount(
            complaintId: c.id,
            bankName: bankCtrl.text.trim(),
            accountNumber: numCtrl.text.trim(),
            accountHolder: holderCtrl.text.trim(),
          );
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Rekening tujuan refund berhasil dikirim ke penjual.'),
            ),
          );
          await _loadDetail();
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Gagal menyimpan rekening refund: $e')),
          );
        } finally {
          if (mounted) setState(() => _isSending = false);
        }
      }
    }

    bankCtrl.dispose();
    numCtrl.dispose();
    holderCtrl.dispose();
  }

  Future<void> _openImagePreviewDialog(String title, String imageUrl) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4,
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Gagal memuat gambar bukti.'),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Future<void> _openSellerRefundProofDialog(ComplaintItem c) async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    Uint8List? proofBytes;
    String? proofName;
    String? proofContentType;
    String? dialogError;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Upload Bukti Transfer Refund'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Setelah transfer ke rekening pembeli, masukkan nominal dan pilih foto bukti transfer agar pembeli dapat langsung melihatnya.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nominal Refund (Rp)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (opsional)',
                    hintText: 'Contoh: Sudah ditransfer via BCA',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Foto Bukti Transfer Refund',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    final picked = await ImagePicker().pickImage(
                      source: ImageSource.gallery,
                      maxWidth: 1600,
                      imageQuality: 85,
                    );
                    if (picked == null) return;
                    final lower = picked.name.toLowerCase();
                    String contentType;
                    if (lower.endsWith('.png')) {
                      contentType = 'image/png';
                    } else if (lower.endsWith('.webp')) {
                      contentType = 'image/webp';
                    } else if (lower.endsWith('.jpg') ||
                        lower.endsWith('.jpeg')) {
                      contentType = 'image/jpeg';
                    } else {
                      setDialogState(
                        () => dialogError =
                            'Format foto harus JPG, PNG, atau WEBP.',
                      );
                      return;
                    }
                    final bytes = await picked.readAsBytes();
                    if (bytes.length > 5 * 1024 * 1024) {
                      setDialogState(
                        () => dialogError = 'Ukuran foto maksimal 5 MB.',
                      );
                      return;
                    }
                    setDialogState(() {
                      proofBytes = bytes;
                      proofName = picked.name;
                      proofContentType = contentType;
                      dialogError = null;
                    });
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: proofBytes != null
                        ? Image.memory(
                            proofBytes!,
                            width: double.infinity,
                            height: 150,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            width: double.infinity,
                            height: 110,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFFCBD5E1),
                              ),
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.upload_file_outlined,
                                  size: 30,
                                  color: Colors.black45,
                                ),
                                SizedBox(height: 6),
                                Text(
                                  'Pilih Foto Bukti Refund',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.black54,
                                  ),
                                ),
                                Text(
                                  'JPG, PNG, atau WEBP (maks 5 MB)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.black45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    dialogError!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF15803D),
              ),
              onPressed: () {
                final parsedAmount = int.tryParse(amountCtrl.text.trim()) ?? 0;
                if (parsedAmount <= 0) {
                  setDialogState(
                    () => dialogError = 'Nominal refund harus lebih dari 0.',
                  );
                  return;
                }
                if (proofBytes == null) {
                  setDialogState(
                    () => dialogError =
                        'Pilih foto bukti transfer refund terlebih dahulu.',
                  );
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Kirim Bukti Refund'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && mounted) {
      final parsedAmount = int.tryParse(amountCtrl.text.trim()) ?? 0;
      setState(() => _isSending = true);
      try {
        final safeName = (proofName ?? 'bukti.jpg').trim();
        final uploadFileName = safeName.toLowerCase().startsWith('bukti_refund_')
            ? safeName
            : 'bukti_refund_$safeName';
        final uploaded = await _repository.uploadSellerAttachment(
          complaintId: c.id,
          bytes: proofBytes!,
          fileName: uploadFileName,
          contentType: proofContentType ?? 'image/jpeg',
        );
        await _repository.submitSellerRefundProof(
          complaintId: c.id,
          amount: parsedAmount,
          proofUrl: uploaded.signedUrl ?? '',
          note: noteCtrl.text.trim(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Bukti transfer pengembalian dana berhasil diunggah & dikirim ke pembeli!',
            ),
          ),
        );
        await _loadDetail();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengirim bukti refund: $e')),
        );
      } finally {
        if (mounted) setState(() => _isSending = false);
      }
    }

    amountCtrl.dispose();
    noteCtrl.dispose();
  }

  Future<void> _createReshipOrder(ComplaintItem c) async {
    setState(() => _isSending = true);
    try {
      final res = await _repository.createReshipOrder(c.id);
      if (!mounted) return;
      final msg = (res['message'] ??
              'Pesanan pengiriman ulang (Rp 0) berhasil dibuat! Buka Pesanan Masuk → tab Diproses untuk mengirim.')
          .toString();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      await _loadDetail();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuat pengiriman ulang: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Widget _buildRoleActionsBar(ComplaintItem c) {
    final actions = <Widget>[];
    if (widget.role == 'pembeli' && !c.isClosed) {
      if (c.hasActiveProposal) {
        actions.add(
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF15803D),
            ),
            onPressed: _isSending ? null : () => _buyerRespondProposal('accept'),
            icon: const Icon(Icons.check_circle_outline, size: 18),
            label: const Text('Terima Solusi'),
          ),
        );
        actions.add(
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFB91C1C),
            ),
            onPressed: _isSending ? null : () => _buyerRespondProposal('reject'),
            icon: const Icon(Icons.cancel_outlined, size: 18),
            label: const Text('Tolak Solusi'),
          ),
        );
      }
      if (c.status != 'UNDER_REVIEW') {
        actions.add(
          OutlinedButton.icon(
            onPressed: _isSending ? null : _buyerEscalate,
            icon: const Icon(Icons.support_agent_outlined, size: 18),
            label: const Text('Minta Tinjauan Admin'),
          ),
        );
      }
    } else if (widget.role == 'penjual' &&
        !c.isClosed &&
        c.status != 'RESOLVED' &&
        c.status != 'REJECTED') {
      actions.add(
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: widget.accentColor),
          onPressed: _isSending ? null : _sellerProposeResolution,
          icon: const Icon(Icons.handshake_outlined, size: 18),
          label: const Text('Ajukan Penyelesaian'),
        ),
      );
    } else if (widget.role == 'superadmin') {
      actions.add(
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: widget.accentColor),
          onPressed: _isSending ? null : _adminDecide,
          icon: const Icon(Icons.gavel_outlined, size: 18),
          label: const Text('Putuskan Komplain'),
        ),
      );
      actions.add(
        OutlinedButton.icon(
          onPressed: _isSending ? null : () => _adminChangeStatus(c.status),
          icon: const Icon(Icons.swap_horiz, size: 18),
          label: const Text('Ubah Status'),
        ),
      );
      if (c.isClosed) {
        actions.add(
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF7C3AED),
            ),
            onPressed: _isSending ? null : _adminReopen,
            icon: const Icon(Icons.lock_open_outlined, size: 18),
            label: const Text('Buka Kembali'),
          ),
        );
      } else {
        actions.add(
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF475569),
            ),
            onPressed: _isSending
                ? null
                : () async {
                    setState(() => _isSending = true);
                    try {
                      await _repository.closeComplaint(
                        complaintId: widget.complaintId,
                      );
                      _showSnack('Komplain ditutup.');
                      await _loadDetail();
                    } catch (e) {
                      _showSnack(e.toString(), isError: true);
                    } finally {
                      if (mounted) setState(() => _isSending = false);
                    }
                  },
            icon: const Icon(Icons.lock_outline, size: 18),
            label: const Text('Tutup Komplain'),
          ),
        );
      }
    }

    if (actions.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 8, runSpacing: 8, children: actions);
  }

  Widget _buildAttachmentsSection(List<ComplaintAttachment> attachments) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Lampiran Bukti',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F2D6B),
            ),
          ),
          const SizedBox(height: 10),
          ...attachments.map((att) {
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        att.isImage
                            ? Icons.image_outlined
                            : Icons.picture_as_pdf_outlined,
                        size: 20,
                        color: widget.accentColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${att.fileName} (${(att.fileSizeBytes / 1024).toStringAsFixed(0)} KB) • ${att.uploaderName}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (att.moderationStatus != 'APPROVED')
                        _InfoChip(label: att.moderationStatus),
                      if (widget.role == 'superadmin')
                        PopupMenuButton<String>(
                          tooltip: 'Moderasi bukti',
                          onSelected: (v) => _adminModerateAttachment(att, v),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'APPROVED',
                              child: Text('Setujui (APPROVED)'),
                            ),
                            PopupMenuItem(
                              value: 'FLAGGED',
                              child: Text('Tandai (FLAGGED)'),
                            ),
                            PopupMenuItem(
                              value: 'REMOVED',
                              child: Text('Sembunyikan (REMOVED)'),
                            ),
                          ],
                        ),
                    ],
                  ),
                  if (att.isImage &&
                      att.signedUrl != null &&
                      att.signedUrl!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        att.signedUrl!,
                        height: 160,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Text(
                          'Pratinjau gambar tidak tersedia.',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildMessageCard(ComplaintMessage msg) {
    final isInternal = msg.isInternal;
    final bg = isInternal
        ? const Color(0xFFFEF3C7)
        : msg.senderRole == 'superadmin'
        ? const Color(0xFFEDE9FE)
        : msg.senderRole == widget.role
        ? const Color(0xFFEFF6FF)
        : Colors.white;
    final borderColor = isInternal
        ? const Color(0xFFF59E0B)
        : const Color(0xFFE2E8F0);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${msg.senderName} (${msg.senderRole.toUpperCase()})',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                  color: Color(0xFF0F2D6B),
                ),
              ),
              if (isInternal) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD97706),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'INTERNAL ADMIN',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Text(
                formatComplaintDateTime(msg.createdAt),
                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(msg.body, style: const TextStyle(fontSize: 13.5)),
        ],
      ),
    );
  }

  Widget _buildComposer({required bool isClosed, required bool canReply}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isClosed)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  widget.role == 'superadmin'
                      ? 'Komplain berstatus CLOSED. Aktifkan "Catatan Internal" atau klik "Buka Kembali" untuk membalas.'
                      : 'Komplain telah ditutup oleh Superadmin. Percakapan tidak dapat dibalas kecuali dibuka kembali.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
            if (widget.role == 'superadmin')
              Row(
                children: [
                  Switch(
                    value: _isInternalNote,
                    onChanged: _isSending
                        ? null
                        : (v) => setState(() => _isInternalNote = v),
                  ),
                  const Text(
                    'Catatan Internal (hanya terlihat Superadmin)',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            if (canReply)
              Row(
                children: [
                  if (!isClosed)
                    IconButton(
                      tooltip: 'Lampirkan foto bukti',
                      onPressed: _isSending ? null : _pickAndUploadAttachment,
                      icon: const Icon(Icons.attach_file),
                    ),
                  Expanded(
                    child: TextField(
                      controller: _replyController,
                      enabled: !_isSending,
                      minLines: 1,
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText: _isInternalNote
                            ? 'Tulis catatan internal admin...'
                            : 'Tulis balasan...',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: widget.accentColor,
                    ),
                    onPressed: _isSending ? null : _sendReply,
                    child: _isSending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send, size: 18),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryTab(ComplaintDetail detail) {
    if (detail.events.isEmpty) {
      return const Center(child: Text('Belum ada riwayat perubahan.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: detail.events.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final e = detail.events[index];
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      e.eventType.replaceAll('_', ' '),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F2D6B),
                      ),
                    ),
                  ),
                  Text(
                    formatComplaintDateTime(e.createdAt),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Aktor: ${e.actorName} (${e.actorRole.toUpperCase()})',
                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
              ),
              if (e.fromStatus != null || e.toStatus != null)
                Text(
                  'Status: ${e.fromStatus ?? '-'} -> ${e.toStatus ?? '-'}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (e.note != null && e.note!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(e.note!, style: const TextStyle(fontSize: 13)),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF334155),
        ),
      ),
    );
  }
}
