import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../data/models/complaint_models.dart';
import '../../../data/repositories/complaint_repository.dart';
import '../../shared/complaint_widgets.dart';
import '../../shared/order_tracking_sheet.dart';
import '../repositories/pembeli_repository.dart';
import 'komplain_pembeli_screen.dart';

class PesananSayaScreen extends StatefulWidget {
  const PesananSayaScreen({super.key, this.repository});

  final PembeliRepository? repository;

  @override
  State<PesananSayaScreen> createState() => _PesananSayaScreenState();
}

class _PesananSayaScreenState extends State<PesananSayaScreen> {
  static const _bg = Color(0xFFF4F7FC);
  static const _primary = Color(0xFF2563EB);
  static const _ink = Color(0xFF1E293B);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE5E7EB);
  static const _emerald = Color(0xFF16A34A);

  late final PembeliRepository _repository;
  late final ComplaintRepository _complaintRepository;
  List<BuyerOrder> _orders = const [];
  Map<String, ComplaintItem> _complaintsByOrderId = const {};
  bool _isLoading = true;
  String? _error;
  String _selectedStatus = 'all';
  String? _busyOrderId;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PembeliRepository();
    _complaintRepository = ComplaintRepository();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await _repository.fetchOrders(status: _selectedStatus);
      Map<String, ComplaintItem> complaintMap = const {};
      try {
        final complaints = await _complaintRepository.fetchBuyerComplaints();
        complaintMap = {for (final c in complaints) c.orderId: c};
      } catch (_) {
        // Biarkan daftar pesanan tetap tampil meski komplain gagal dimuat.
      }
      if (!mounted) return;
      setState(() {
        _orders = data;
        _complaintsByOrderId = complaintMap;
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

  Future<void> _payOrder(BuyerOrder order) async {
    Map<String, dynamic> paymentInfo = const {};
    try {
      paymentInfo = await _repository.fetchOrderPaymentInfo(order.id);
    } catch (_) {
      // Tetap lanjutkan dialog simulasi transfer meski info rekening gagal diambil
    }
    if (!mounted) return;

    final bankName = (paymentInfo['bank_name'] ?? '').toString().trim();
    final accountNumber = (paymentInfo['account_number'] ?? '').toString().trim();
    final accountHolder = (paymentInfo['account_holder'] ?? '').toString().trim();
    final hasBank = bankName.isNotEmpty && accountNumber.isNotEmpty;

    Uint8List? proofBytes;
    String? proofName;
    String? proofContentType;
    String? proofError;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Transfer Pembayaran'),
          content: SizedBox(
            width: 340,
            child: SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Transfer: Rp ${_formatRupiah(order.total)}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: _primary,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: hasBank
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Bank / E-Wallet: $bankName',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'No. Rek: $accountNumber',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Salin nomor rekening',
                                  icon: const Icon(Icons.copy, size: 18),
                                  onPressed: () {
                                    Clipboard.setData(
                                      ClipboardData(text: accountNumber),
                                    );
                                    ScaffoldMessenger.of(this.context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Nomor rekening disalin.'),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                            if (accountHolder.isNotEmpty)
                              Text(
                                'Atas Nama: $accountHolder',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.black54,
                                ),
                              ),
                          ],
                        )
                      : const Text(
                          'Penjual belum mengisi nomor rekening. Kamu tetap bisa melanjutkan simulasi transfer pembayaran.',
                          style: TextStyle(fontSize: 13, color: Colors.black54),
                        ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Upload Bukti Pembayaran',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 8),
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
                        () => proofError = 'Format foto harus JPG, PNG, atau WEBP.',
                      );
                      return;
                    }
                    final bytes = await picked.readAsBytes();
                    if (bytes.length > 2 * 1024 * 1024) {
                      setDialogState(
                        () => proofError = 'Ukuran foto maksimal 2 MB.',
                      );
                      return;
                    }
                    setDialogState(() {
                      proofBytes = bytes;
                      proofName = picked.name;
                      proofContentType = contentType;
                      proofError = null;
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
                                  size: 32,
                                  color: Colors.black45,
                                ),
                                SizedBox(height: 6),
                                Text(
                                  'Pilih Foto Bukti Transfer',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.black54,
                                  ),
                                ),
                                Text(
                                  'JPG, PNG, atau WEBP (maks 2 MB)',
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
                if (proofError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    proofError!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                const Text(
                  'Setelah bukti transfer diunggah, klik tombol di bawah agar penjual segera menyiapkan dan mengirim barang.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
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
              style: FilledButton.styleFrom(backgroundColor: _primary),
              onPressed: () {
                if (proofBytes == null) {
                  setDialogState(
                    () => proofError = 'Silakan upload bukti pembayaran terlebih dahulu.',
                  );
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Kirim Bukti & Bayar'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busyOrderId = order.id);
    try {
      String proofUrl = '';
      if (proofBytes != null) {
        proofUrl = await _repository.uploadPaymentProof(
          orderId: order.id,
          bytes: proofBytes!,
          fileName: proofName ?? 'bukti.jpg',
          contentType: proofContentType ?? 'image/jpeg',
        );
      }
      await _repository.payOrder(order.id, proofUrl: proofUrl);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bukti pembayaran terkirim! Pesanan diteruskan ke penjual untuk dikirim.',
          ),
        ),
      );
      await _loadOrders();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memproses pembayaran: $e')));
    } finally {
      if (mounted) setState(() => _busyOrderId = null);
    }
  }

  Future<void> _confirmReceipt(BuyerOrder order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Konfirmasi Penerimaan'),
        content: const Text(
          'Pastikan produk sudah diterima dengan baik. Pesanan akan diselesaikan (COMPLETED).',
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
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Ya, Sudah Diterima'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busyOrderId = order.id);
    try {
      await _repository.confirmOrder(order.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pesanan selesai! Terima kasih.')),
      );
      await _loadOrders();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal mengonfirmasi pesanan: $e')));
    } finally {
      if (mounted) setState(() => _busyOrderId = null);
    }
  }

  Future<void> _cancelOrder(BuyerOrder order) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Batalkan Pesanan'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(
            labelText: 'Alasan pembatalan (opsional)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Batalkan Pesanan'),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;

    setState(() => _busyOrderId = order.id);
    try {
      await _repository.cancelOrder(order.id, reason: reason);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Pesanan dibatalkan.')));
      await _loadOrders();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal membatalkan pesanan: $e')));
    } finally {
      if (mounted) setState(() => _busyOrderId = null);
    }
  }

  String _formatRupiah(int amount) {
    final raw = amount.toString();
    final buf = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final reverseIdx = raw.length - i;
      buf.write(raw[i]);
      if (reverseIdx > 1 && reverseIdx % 3 == 1) {
        buf.write('.');
      }
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    const filters = [
      ('all', 'Semua'),
      ('pending', 'Menunggu'),
      ('processing', 'Diproses'),
      ('shipped', 'Dikirim'),
      ('completed', 'Selesai'),
      ('cancelled', 'Dibatalkan'),
    ];

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'Pesanan Saya',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFF1F5F9)),
        ),
        actions: [
          IconButton(
            tooltip: 'Komplain Saya',
            icon: const Icon(Icons.support_agent_outlined),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      KomplainPembeliScreen(repository: _complaintRepository),
                ),
              );
              _loadOrders();
            },
          ),
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadOrders,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: _border)),
            ),
            child: SizedBox(
              height: 52,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                scrollDirection: Axis.horizontal,
                itemCount: filters.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final (value, label) = filters[index];
                  final selected = _selectedStatus == value;
                  return InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {
                      if (_selectedStatus != value) {
                        setState(() => _selectedStatus = value);
                        _loadOrders();
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFFEFF6FF)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFF93C5FD)
                              : _border,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? _primary : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 42,
                  color: Color(0xFFDC2626),
                ),
                const SizedBox(height: 10),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13.5, color: _ink),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _primary),
                  onPressed: _loadOrders,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_orders.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadOrders,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          children: [
            const SizedBox(height: 90),
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.shopping_bag_outlined,
                  size: 36,
                  color: _primary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Center(
              child: Text(
                'Belum ada pesanan',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Center(
              child: Text(
                'Pesanan yang kamu buat akan muncul di sini.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: _muted),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadOrders,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        itemCount: _orders.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10, left: 2),
              child: Text(
                '${_orders.length} pesanan ditemukan',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _muted,
                ),
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _buildOrderCard(_orders[index - 1]),
          );
        },
      ),
    );
  }

  void _openTracking(BuyerOrder order) {
    showOrderTrackingSheet(
      context,
      orderId: order.id,
      productName: order.items.isNotEmpty
          ? order.items.map((e) => e.productName).join(', ')
          : 'Pesanan #${order.id}',
      status: order.status,
      isSeller: false,
      courier: order.courier,
      trackingNumber: order.trackingNumber,
      shippingAddress: order.shippingAddress,
    );
  }

  Widget _buildOrderCard(BuyerOrder order) {
    final isBusy = _busyOrderId == order.id;
    final shortId = order.id.length > 8
        ? order.id.substring(0, 8).toUpperCase()
        : order.id.toUpperCase();

    Color badgeColor;
    Color badgeBg;
    String badgeText;
    switch (order.status) {
      case 'pending':
        if (order.isPaid) {
          badgeColor = const Color(0xFF0369A1);
          badgeBg = const Color(0xFFE0F2FE);
          badgeText = 'Menunggu Konfirmasi';
        } else {
          badgeColor = const Color(0xFFB45309);
          badgeBg = const Color(0xFFFEF3C7);
          badgeText = 'Menunggu Bayar';
        }
      case 'processing':
        badgeColor = const Color(0xFF1D4ED8);
        badgeBg = const Color(0xFFDBEAFE);
        badgeText = 'Diproses';
      case 'shipped':
        badgeColor = const Color(0xFF6D28D9);
        badgeBg = const Color(0xFFEDE9FE);
        badgeText = 'Dikirim';
      case 'completed':
        badgeColor = const Color(0xFF15803D);
        badgeBg = const Color(0xFFDCFCE7);
        badgeText = 'Selesai';
      case 'cancelled':
        badgeColor = const Color(0xFFB91C1C);
        badgeBg = const Color(0xFFFEE2E2);
        badgeText = 'Dibatalkan';
      default:
        badgeColor = const Color(0xFF475569);
        badgeBg = const Color(0xFFF1F5F9);
        badgeText = order.status.toUpperCase();
    }

    final title = order.items.isNotEmpty
        ? order.items.first.productName
        : 'Pesanan #$shortId';
    final isReplacement =
        order.total == 0 && title.toLowerCase().contains('pengganti');
    final canComplain = order.status == 'processing' ||
        order.status == 'shipped' ||
        order.status == 'completed' ||
        (order.status == 'pending' && order.isPaid);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: ID Pesanan & Status Pill
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              children: [
                const Icon(
                  Icons.receipt_long_rounded,
                  size: 16,
                  color: _muted,
                ),
                const SizedBox(width: 6),
                Text(
                  '#$shortId',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                    letterSpacing: 0.3,
                  ),
                ),
                if (isReplacement) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: const Text(
                      'Kirim Ulang',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: _emerald,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: badgeColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: badgeColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          // Isi Produk
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (order.items.isNotEmpty)
                  ...order.items.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: isReplacement
                                  ? const Color(0xFFECFDF5)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isReplacement
                                    ? const Color(0xFFA7F3D0)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: (item.imageUrl != null &&
                                    item.imageUrl!.trim().isNotEmpty)
                                ? Image.network(
                                    item.imageUrl!.trim(),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Icon(
                                      isReplacement
                                          ? Icons.autorenew_rounded
                                          : Icons.shopping_bag_outlined,
                                      size: 22,
                                      color: isReplacement
                                          ? _emerald
                                          : _primary,
                                    ),
                                  )
                                : Icon(
                                    isReplacement
                                        ? Icons.autorenew_rounded
                                        : Icons.shopping_bag_outlined,
                                    size: 22,
                                    color: isReplacement ? _emerald : _primary,
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.productName,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${item.quantity} × Rp ${_formatRupiah(item.unitPrice)}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: _muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            item.unitPrice == 0 && item.quantity > 0
                                ? 'Rp 0'
                                : 'Rp ${_formatRupiah(item.subtotal)}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.shopping_bag_outlined,
                          size: 20,
                          color: _primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                if (order.shippingAddress != null &&
                    order.shippingAddress!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: _muted,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          order.shippingAddress!,
                          style: const TextStyle(fontSize: 12, color: _muted),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                if ((order.courier != null && order.courier!.isNotEmpty) ||
                    (order.trackingNumber != null &&
                        order.trackingNumber!.isNotEmpty)) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F3FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFDDD6FE)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.local_shipping_outlined,
                          size: 17,
                          color: Color(0xFF6D28D9),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${order.courier ?? 'Kurir'}  •  Resi: ${order.trackingNumber ?? '-'}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF5B21B6),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (order.trackingNumber != null &&
                            order.trackingNumber!.trim().isNotEmpty)
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () {
                              Clipboard.setData(
                                ClipboardData(
                                  text: order.trackingNumber!.trim(),
                                ),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Nomor resi berhasil disalin.'),
                                ),
                              );
                            },
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(
                                Icons.copy_rounded,
                                size: 15,
                                color: Color(0xFF6D28D9),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (order.status == 'pending' && order.isPaid) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 15,
                          color: Color(0xFF0369A1),
                        ),
                        SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'Bukti transfer terkirim. Menunggu penjual mengonfirmasi & memproses pesanan.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF0369A1),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          // Footer: Total + Tombol Aksi Rapi
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total Pesanan',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: _muted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      isReplacement
                          ? 'Rp 0 (Pengganti)'
                          : 'Rp ${_formatRupiah(order.total)}',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: isReplacement ? _emerald : _primary,
                      ),
                    ),
                  ],
                ),
                if (order.status == 'pending' && !order.isPaid) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red.shade700,
                            side: BorderSide(color: Colors.red.shade200),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            minimumSize: const Size(0, 38),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: isBusy ? null : () => _cancelOrder(order),
                          child: const Text(
                            'Batalkan',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _primary,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            minimumSize: const Size(0, 38),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: isBusy ? null : () => _payOrder(order),
                          child: isBusy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Bayar Sekarang',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ] else if (order.status == 'pending' && order.isPaid) ...[
                  const SizedBox(height: 10),
                  _buildComplaintButton(order, title),
                ] else if (order.status == 'processing') ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _primary,
                            side: const BorderSide(color: Color(0xFFBFDBFE)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            minimumSize: const Size(0, 38),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => _openTracking(order),
                          icon: const Icon(
                            Icons.local_shipping_outlined,
                            size: 16,
                          ),
                          label: const Text(
                            'Lacak Kiriman',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      if (canComplain) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildComplaintButton(order, title),
                        ),
                      ],
                    ],
                  ),
                ] else if (order.status == 'shipped') ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _primary,
                            side: const BorderSide(color: Color(0xFFBFDBFE)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            minimumSize: const Size(0, 38),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => _openTracking(order),
                          icon: const Icon(
                            Icons.local_shipping_outlined,
                            size: 16,
                          ),
                          label: const Text(
                            'Lacak Posisi',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      if (canComplain) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildComplaintButton(order, title),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _emerald,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      minimumSize: const Size(0, 40),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: isBusy ? null : () => _confirmReceipt(order),
                    icon: const Icon(Icons.check_circle_outline, size: 17),
                    label: const Text(
                      'Konfirmasi Pesanan Diterima',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ] else if (order.status == 'completed') ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _emerald,
                            side: const BorderSide(color: Color(0xFFA7F3D0)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            minimumSize: const Size(0, 38),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => _openTracking(order),
                          icon: const Icon(Icons.history_rounded, size: 16),
                          label: const Text(
                            'Riwayat Kirim',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      if (canComplain) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildComplaintButton(order, title),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComplaintButton(BuyerOrder order, String orderTitle) {
    final existing = _complaintsByOrderId[order.id];
    if (existing != null) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF6D28D9),
          side: const BorderSide(color: Color(0xFFDDD6FE)),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          minimumSize: const Size(0, 38),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ComplaintThreadScreen(
                complaintId: existing.id,
                role: 'pembeli',
                repository: _complaintRepository,
                accentColor: _primary,
              ),
            ),
          );
          _loadOrders();
        },
        icon: const Icon(Icons.support_agent_outlined, size: 16),
        label: Text(
          'Komplain (${complaintStatusLabel(existing.status)})',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      );
    }

    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFFB45309),
        side: const BorderSide(color: Color(0xFFFDE68A)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        minimumSize: const Size(0, 38),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      onPressed: () async {
        final created = await showCreateComplaintDialog(
          context,
          orderId: order.id,
          orderTitle: orderTitle,
          repository: _complaintRepository,
        );
        if (created == null || !mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Komplain ${created.ticketNumber} berhasil diajukan.',
            ),
          ),
        );
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ComplaintThreadScreen(
              complaintId: created.id,
              role: 'pembeli',
              repository: _complaintRepository,
              accentColor: _primary,
            ),
          ),
        );
        _loadOrders();
      },
      icon: const Icon(Icons.report_problem_outlined, size: 16),
      label: const Text(
        'Ajukan Komplain',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}
