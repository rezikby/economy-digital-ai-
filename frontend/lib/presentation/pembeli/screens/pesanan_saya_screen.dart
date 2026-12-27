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
  static const _bg = Color(0xFFF0F3F8);
  static const _primary = Color(0xFF456BE8);
  static const _ink = Color(0xFF1E293B);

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
      ('pending', 'Belum Bayar'),
      ('processing', 'Diproses'),
      ('shipped', 'Dikirim'),
      ('completed', 'Selesai'),
      ('cancelled', 'Dibatalkan'),
    ];

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text('Pesanan Saya'),
        backgroundColor: _primary,
        foregroundColor: Colors.white,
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
            icon: const Icon(Icons.refresh),
            onPressed: _loadOrders,
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              scrollDirection: Axis.horizontal,
              itemCount: filters.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final (value, label) = filters[index];
                final selected = _selectedStatus == value;
                return ChoiceChip(
                  label: Text(label),
                  selected: selected,
                  onSelected: (_) {
                    if (_selectedStatus != value) {
                      setState(() => _selectedStatus = value);
                      _loadOrders();
                    }
                  },
                );
              },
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 42, color: Colors.red),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loadOrders,
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      );
    }
    if (_orders.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadOrders,
        child: ListView(
          children: const [
            SizedBox(height: 120),
            Icon(Icons.shopping_bag_outlined, size: 48, color: Colors.black38),
            SizedBox(height: 12),
            Center(
              child: Text(
                'Belum ada pesanan.',
                style: TextStyle(fontSize: 15, color: Colors.black54),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadOrders,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: _orders.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) => _buildOrderCard(_orders[index]),
      ),
    );
  }

  Widget _buildOrderCard(BuyerOrder order) {
    final isBusy = _busyOrderId == order.id;

    Color badgeColor;
    String badgeText;
    switch (order.status) {
      case 'pending':
        if (order.isPaid) {
          badgeColor = const Color(0xFF0284C7);
          badgeText = 'MENUNGGU KONFIRMASI';
        } else {
          badgeColor = const Color(0xFFD97706);
          badgeText = 'MENUNGGU BAYAR';
        }
      case 'processing':
        badgeColor = const Color(0xFF2563EB);
        badgeText = 'DIPROSES';
      case 'shipped':
        badgeColor = const Color(0xFF7C3AED);
        badgeText = 'DIKIRIM';
      case 'completed':
        badgeColor = const Color(0xFF15803D);
        badgeText = 'SELESAI';
      case 'cancelled':
        badgeColor = const Color(0xFFB91C1C);
        badgeText = 'DIBATALKAN';
      default:
        badgeColor = Colors.blueGrey;
        badgeText = order.status.toUpperCase();
    }

    final title = order.items.isNotEmpty
        ? order.items.first.productName
        : 'Pesanan #${order.id}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: _ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Total: Rp ${_formatRupiah(order.total)}',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: _primary,
            ),
          ),
          if (order.items.isNotEmpty) ...[
            const SizedBox(height: 4),
            ...order.items.map(
              (item) => Text(
                '• ${item.productName} (${item.quantity} × Rp ${_formatRupiah(item.unitPrice)})',
                style: const TextStyle(fontSize: 13, color: Colors.black87),
              ),
            ),
          ],
          if (order.shippingAddress != null &&
              order.shippingAddress!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Alamat: ${order.shippingAddress}',
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
          ],
          if ((order.courier != null && order.courier!.isNotEmpty) ||
              (order.trackingNumber != null &&
                  order.trackingNumber!.isNotEmpty)) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F3FF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.local_shipping_outlined,
                    size: 18,
                    color: Color(0xFF7C3AED),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Kurir: ${order.courier ?? '-'}  •  Resi: ${order.trackingNumber ?? '-'}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF5B21B6),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (order.status == 'pending' && order.isPaid) ...[
            const SizedBox(height: 10),
            const Text(
              'Bukti transfer terkirim. Menunggu penjual memproses pesanan.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF0284C7),
                fontWeight: FontWeight.w500,
              ),
            ),
          ] else if (order.status == 'pending') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                    ),
                    onPressed: isBusy ? null : () => _cancelOrder(order),
                    child: const Text('Batalkan'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _primary),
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
                        : const Text('Bayar Sekarang'),
                  ),
                ),
              ],
            ),
          ] else if (order.status == 'processing') ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: _primary),
                onPressed: () => showOrderTrackingSheet(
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
                ),
                icon: const Icon(Icons.local_shipping_outlined, size: 18),
                label: const Text('Lacak Pengiriman'),
              ),
            ),
          ] else if (order.status == 'shipped') ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: _primary),
                onPressed: () => showOrderTrackingSheet(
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
                ),
                icon: const Icon(Icons.local_shipping_outlined, size: 18),
                label: const Text('Lacak Posisi Barang'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF15803D),
                ),
                onPressed: isBusy ? null : () => _confirmReceipt(order),
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: const Text('Konfirmasi Pesanan Diterima'),
              ),
            ),
          ] else if (order.status == 'completed') ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF15803D),
                ),
                onPressed: () => showOrderTrackingSheet(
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
                ),
                icon: const Icon(Icons.history_outlined, size: 18),
                label: const Text('Lihat Riwayat Pengiriman'),
              ),
            ),
          ],
          if (order.status == 'processing' ||
              order.status == 'shipped' ||
              order.status == 'completed' ||
              (order.status == 'pending' && order.isPaid)) ...[
            const SizedBox(height: 8),
            _buildComplaintButton(order, title),
          ],
        ],
      ),
    );
  }

  Widget _buildComplaintButton(BuyerOrder order, String orderTitle) {
    final existing = _complaintsByOrderId[order.id];
    if (existing != null) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF7C3AED),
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
          icon: const Icon(Icons.support_agent_outlined, size: 18),
          label: Text(
            'Lihat Komplain (${complaintStatusLabel(existing.status)})',
          ),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFB45309),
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
        icon: const Icon(Icons.report_problem_outlined, size: 18),
        label: const Text('Ajukan Komplain'),
      ),
    );
  }
}
