import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/order_tracking_sheet.dart';
import '../models/penjual_models.dart';
import '../repositories/penjual_repository.dart';
import '../widgets/penjual_state_widgets.dart';

class PesananMasukScreen extends StatefulWidget {
  const PesananMasukScreen({super.key, this.repository});

  final PenjualRepository? repository;

  @override
  State<PesananMasukScreen> createState() => _PesananMasukScreenState();
}

class _PesananMasukScreenState extends State<PesananMasukScreen> {
  static const _statusOptions = <(String, String)>[
    ('all', 'Semua'),
    ('pending', 'Menunggu'),
    ('processing', 'Diproses'),
    ('shipped', 'Dikirim'),
    ('completed', 'Selesai'),
    ('cancelled', 'Dibatalkan'),
  ];

  late final PenjualRepository _repository;
  List<SellerOrder> _orders = const [];
  Map<String, String> _productImagesById = const {};
  Map<String, String> _productImagesByName = const {};
  bool _isLoading = true;
  bool _isMutating = false;
  String? _errorMessage;
  String _selectedStatus = 'all';

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PenjualRepository();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final orders = await _repository.fetchOrders(status: _selectedStatus);
      final byId = <String, String>{};
      final byName = <String, String>{};
      try {
        final sellerProducts = await _repository.fetchProducts();
        for (final p in sellerProducts) {
          final img = (p.imageUrl ?? '').trim();
          if (img.isEmpty) continue;
          byId[p.id] = img;
          byName[p.name.trim().toLowerCase()] = img;
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _productImagesById = byId;
        _productImagesByName = byName;
        _isLoading = false;
      });
    } on PenjualApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.message;
        _isLoading = false;
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Terjadi kesalahan saat memuat pesanan.';
        _isLoading = false;
      });
    }
  }

  Future<void> _updateOrderStatus(
    SellerOrder order,
    String nextStatus, {
    String? courier,
    String? trackingNumber,
    String? cancelReason,
  }) async {
    setState(() => _isMutating = true);
    try {
      await _repository.updateOrderStatus(
        orderId: order.id,
        status: nextStatus,
        courier: courier,
        trackingNumber: trackingNumber,
        cancelReason: cancelReason,
      );
      if (!mounted) return;
      showPenjualNotification(
        context,
        'Pesanan #${order.id} diperbarui menjadi ${_statusLabel(nextStatus)}.',
        type: PenjualNotificationType.success,
      );
      await _loadOrders();
    } on PenjualApiException catch (error) {
      if (!mounted) return;
      showPenjualNotification(
        context,
        error.message,
        type: PenjualNotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _isMutating = false);
    }
  }

  Future<void> _promptShipment(SellerOrder order) async {
    final result = await showDialog<({String courier, String trackingNumber})>(
      context: context,
      builder: (_) => const _ShipmentDialog(),
    );
    if (result == null || !mounted) return;
    await _updateOrderStatus(
      order,
      'shipped',
      courier: result.courier,
      trackingNumber: result.trackingNumber,
    );
  }

  Future<void> _promptCancel(SellerOrder order) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _CancelOrderDialog(),
    );
    if (reason == null || !mounted) return;
    await _updateOrderStatus(order, 'cancelled', cancelReason: reason);
  }

  Future<void> _openOrderDetail(SellerOrder order) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Detail Pesanan #${order.id}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: penjualInkColor,
                      ),
                    ),
                  ),
                  _OrderStatusBadge(
                    status: order.status,
                    isPaid: order.isPaid,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _DetailRow(
                label: 'Pembeli',
                value: order.buyerName ?? order.buyerId,
              ),
              _DetailRow(
                label: 'Tanggal',
                value: formatDateTimeShort(order.createdAt),
              ),
              _DetailRow(
                label: 'Alamat Kirim',
                value: order.shippingAddress ?? '-',
              ),
              if (order.shippingLatitude != null &&
                  order.shippingLongitude != null)
                _DetailRow(
                  label: 'Titik GPS',
                  value:
                      '${order.shippingLatitude!.toStringAsFixed(6)}, ${order.shippingLongitude!.toStringAsFixed(6)}',
                ),
              if (order.cleanNotes.isNotEmpty)
                _DetailRow(label: 'Catatan', value: order.cleanNotes),
              if (order.paymentProofUrl != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          order.paymentProofUrl!,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            width: 48,
                            height: 48,
                            color: const Color(0xFFDCFCE7),
                            child: const Icon(
                              Icons.receipt_long_outlined,
                              color: Color(0xFF15803D),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Bukti Transfer Pembeli',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: Color(0xFF166534),
                              ),
                            ),
                            Text(
                              'Periksa foto sebelum memproses pesanan.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF15803D),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            _openPaymentProofDialog(order.paymentProofUrl!),
                        child: const Text('Lihat'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
              ],
              if (order.trackingNumber != null &&
                  order.trackingNumber!.isNotEmpty)
                _DetailRow(
                  label: 'Resi (${order.courier ?? 'Kurir'})',
                  value: order.trackingNumber!,
                ),
              if (order.cancelReason != null && order.cancelReason!.isNotEmpty)
                _DetailRow(
                  label: 'Alasan Batal',
                  value: order.cancelReason!,
                ),
              const Divider(height: 24),
              const Text(
                'Daftar Item',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: penjualInkColor,
                ),
              ),
              const SizedBox(height: 8),
              if (order.items.isEmpty)
                const Text(
                  'Tidak ada detail item pada pesanan ini.',
                  style: TextStyle(color: penjualMutedColor),
                )
              else
                ...order.items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${item.productName} (${item.quantity}x '
                            '${formatRupiah(item.unitPrice)})',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        Text(
                          formatRupiah(item.subtotal),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              const Divider(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Total Pesanan',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    formatRupiah(order.total),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: penjualPrimaryColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildActionButtons(sheetContext, order),
            ],
          ),
        ),
      ),
    );
  }

  void _openPaymentProofDialog(String imageUrl) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Bukti Transfer Pembeli'),
        content: SizedBox(
          width: 340,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              imageUrl,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return const SizedBox(
                  height: 220,
                  child: Center(child: CircularProgressIndicator()),
                );
              },
              errorBuilder: (_, _, _) => const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.broken_image_outlined, size: 42, color: Colors.black38),
                    SizedBox(height: 8),
                    Text(
                      'Gagal memuat gambar bukti transfer.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: penjualPrimaryColor),
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(BuildContext sheetContext, SellerOrder order) {
    if (order.status == 'pending') {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFB91C1C),
              ),
              onPressed: () {
                Navigator.pop(sheetContext);
                _promptCancel(order);
              },
              child: const Text('Tolak'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: order.isPaid
                    ? const Color(0xFF15803D)
                    : penjualPrimaryColor,
              ),
              onPressed: order.isPaid
                  ? () {
                      Navigator.pop(sheetContext);
                      _updateOrderStatus(order, 'processing');
                    }
                  : null,
              child: Text(
                order.isPaid ? 'Konfirmasi & Proses' : 'Menunggu Bayar',
              ),
            ),
          ),
        ],
      );
    }
    if (order.status == 'processing') {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFB91C1C),
              ),
              onPressed: () {
                Navigator.pop(sheetContext);
                _promptCancel(order);
              },
              child: const Text('Batalkan'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: penjualPrimaryColor,
              ),
              onPressed: () {
                Navigator.pop(sheetContext);
                _promptShipment(order);
              },
              child: const Text('Kirim & Input Resi'),
            ),
          ),
        ],
      );
    }
    if (order.status == 'shipped') {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Pesanan sedang dikirim. Menunggu pembeli mengonfirmasi barang diterima.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(0xFF7C3AED),
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: () => Navigator.pop(sheetContext),
        child: const Text('Tutup'),
      ),
    );
  }

  String? _resolveProductImage(SellerOrderItem item) {
    final pid = item.productId?.trim() ?? '';
    if (pid.isNotEmpty && _productImagesById.containsKey(pid)) {
      return _productImagesById[pid];
    }
    final raw = item.productName.trim().toLowerCase();
    if (_productImagesByName.containsKey(raw)) {
      return _productImagesByName[raw];
    }
    for (final prefix in const ['[pengganti] ', '[pengganti]', 'pengganti ']) {
      if (raw.startsWith(prefix)) {
        final cleaned = raw.substring(prefix.length).trim();
        if (_productImagesByName.containsKey(cleaned)) {
          return _productImagesByName[cleaned];
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final pendingPaidCount =
        _orders.where((o) => o.status == 'pending' && o.isPaid).length;
    final pendingUnpaidCount =
        _orders.where((o) => o.status == 'pending' && !o.isPaid).length;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FC),
      appBar: AppBar(
        title: const Text(
          'Pesanan Masuk',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFF1F5F9)),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Muat ulang pesanan',
            onPressed: _isLoading || _isMutating ? null : _loadOrders,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isMutating) const LinearProgressIndicator(minHeight: 3),
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB))),
            ),
            child: SizedBox(
              height: 52,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                scrollDirection: Axis.horizontal,
                itemCount: _statusOptions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final (code, label) = _statusOptions[index];
                  final selected = _selectedStatus == code;
                  return InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {
                      if (_selectedStatus == code) return;
                      setState(() => _selectedStatus = code);
                      _loadOrders();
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
                              : const Color(0xFFE5E7EB),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected
                              ? const Color(0xFF2563EB)
                              : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          Expanded(child: _buildBody(pendingPaidCount, pendingUnpaidCount)),
        ],
      ),
    );
  }

  Widget _buildBody(int pendingPaidCount, int pendingUnpaidCount) {
    if (_isLoading) {
      return const PenjualLoadingState(message: 'Memuat pesanan masuk...');
    }
    if (_errorMessage != null) {
      return PenjualErrorState(
        message: _errorMessage!,
        onRetry: _loadOrders,
      );
    }
    if (_orders.isEmpty) {
      return const PenjualEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'Belum Ada Pesanan',
        subtitle:
            'Pesanan pembeli yang masuk untuk produk toko Anda akan muncul di sini.',
      );
    }

    return RefreshIndicator(
      onRefresh: _loadOrders,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (pendingPaidCount > 0) ...[
            PenjualAlertBanner(
              message:
                  'Ada $pendingPaidCount pesanan sudah dibayar yang menunggu konfirmasi Anda.',
            ),
            const SizedBox(height: 12),
          ] else if (pendingUnpaidCount > 0) ...[
            PenjualAlertBanner(
              message:
                  'Ada $pendingUnpaidCount pesanan menunggu pembayaran dari pembeli.',
            ),
            const SizedBox(height: 12),
          ],
          ..._orders.map(
            (order) => Card(
              color: Colors.white,
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: penjualBorderColor),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _openOrderDetail(order),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Pesanan #${order.id}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: penjualInkColor,
                              ),
                            ),
                          ),
                          _OrderStatusBadge(
                    status: order.status,
                    isPaid: order.isPaid,
                  ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Pembeli: ${order.buyerName ?? order.buyerId}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: penjualMutedColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${order.items.length} item • ${formatDateTimeShort(order.createdAt)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: penjualMutedColor,
                        ),
                      ),
                      if (order.items.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        ...order.items.take(2).map((item) {
                          final imgUrl = _resolveProductImage(item);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: (imgUrl != null && imgUrl.isNotEmpty)
                                      ? Image.network(
                                          imgUrl,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const Icon(
                                            Icons.inventory_2_outlined,
                                            size: 20,
                                            color: penjualPrimaryColor,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.inventory_2_outlined,
                                          size: 20,
                                          color: penjualPrimaryColor,
                                        ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.productName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: penjualInkColor,
                                        ),
                                      ),
                                      Text(
                                        '${item.quantity} × ${formatRupiah(item.unitPrice)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: penjualMutedColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        if (order.items.length > 2)
                          Text(
                            '+${order.items.length - 2} produk lainnya',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: penjualMutedColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                      if (order.paymentProofUrl != null) ...[
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: () =>
                              _openPaymentProofDialog(order.paymentProofUrl!),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.receipt_long_outlined,
                                  size: 14,
                                  color: Color(0xFF166534),
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'Lihat Bukti Transfer',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF166534),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      if (order.trackingNumber != null &&
                          order.trackingNumber!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5F3FF),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFFDDD6FE),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.local_shipping_outlined,
                                size: 15,
                                color: Color(0xFF6D28D9),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${order.courier ?? 'Kurir'} • Resi: ${order.trackingNumber}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF5B21B6),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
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
                                      content: Text(
                                        'Nomor resi berhasil disalin.',
                                      ),
                                    ),
                                  );
                                },
                                child: const Padding(
                                  padding: EdgeInsets.all(2),
                                  child: Icon(
                                    Icons.copy_rounded,
                                    size: 14,
                                    color: Color(0xFF6D28D9),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const Divider(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            formatRupiah(order.total),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: penjualPrimaryColor,
                            ),
                          ),
                          if (order.status == 'pending')
                            order.isPaid
                                ? FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFF15803D),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: _isMutating
                                        ? null
                                        : () => _updateOrderStatus(
                                              order,
                                              'processing',
                                            ),
                                    child: const Text('Konfirmasi & Proses'),
                                  )
                                : const OutlinedButton(
                                    onPressed: null,
                                    child: Text('Menunggu Bayar'),
                                  )
                          else if (order.status == 'processing')
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: penjualPrimaryColor,
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: _isMutating
                                  ? null
                                  : () => _promptShipment(order),
                              child: const Text('Kirim'),
                            )
                          else if (order.status == 'shipped')
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: penjualPrimaryColor,
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () => showOrderTrackingSheet(
                                context,
                                orderId: order.id,
                                productName: order.items.isNotEmpty
                                    ? order.items
                                        .map((e) => e.productName)
                                        .join(', ')
                                    : 'Pesanan #${order.id}',
                                status: order.status,
                                isSeller: true,
                                courier: order.courier,
                                trackingNumber: order.trackingNumber,
                                shippingAddress: order.shippingAddress,
                              ),
                              icon: const Icon(
                                Icons.local_shipping_outlined,
                                size: 15,
                              ),
                              label: const Text('Update Lokasi'),
                            )
                          else if (order.status == 'completed')
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () => showOrderTrackingSheet(
                                context,
                                orderId: order.id,
                                productName: order.items.isNotEmpty
                                    ? order.items
                                        .map((e) => e.productName)
                                        .join(', ')
                                    : 'Pesanan #${order.id}',
                                status: order.status,
                                isSeller: true,
                                courier: order.courier,
                                trackingNumber: order.trackingNumber,
                                shippingAddress: order.shippingAddress,
                              ),
                              icon: const Icon(
                                Icons.local_shipping_outlined,
                                size: 15,
                              ),
                              label: const Text('Riwayat Kirim'),
                            )
                          else
                            const Text(
                              'Lihat detail',
                              style: TextStyle(
                                color: penjualMutedColor,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _statusLabel(String status, {bool isPaid = false}) {
  return switch (status) {
    'pending' => isPaid ? 'Sudah Dibayar' : 'Menunggu Bayar',
    'processing' => 'Diproses',
    'shipped' => 'Dikirim',
    'completed' => 'Selesai',
    'cancelled' => 'Dibatalkan',
    _ => status.toUpperCase(),
  };
}

class _OrderStatusBadge extends StatelessWidget {
  const _OrderStatusBadge({required this.status, this.isPaid = false});

  final String status;
  final bool isPaid;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (status) {
      'pending' => isPaid
          ? (const Color(0xFFDCFCE7), const Color(0xFF15803D))
          : (const Color(0xFFFEF3C7), const Color(0xFFB45309)),
      'processing' => (const Color(0xFFE8EDFD), penjualPrimaryColor),
      'shipped' => (const Color(0xFFE0F2FE), const Color(0xFF0369A1)),
      'completed' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
      'cancelled' => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
      _ => (const Color(0xFFF1F5F9), penjualMutedColor),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            _statusLabel(status, isPaid: isPaid),
            style: TextStyle(
              color: fg,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(color: penjualMutedColor, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: penjualInkColor,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShipmentDialog extends StatefulWidget {
  const _ShipmentDialog();

  @override
  State<_ShipmentDialog> createState() => _ShipmentDialogState();
}

class _ShipmentDialogState extends State<_ShipmentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _courierCtrl = TextEditingController(text: 'JNE');
  final _resiCtrl = TextEditingController();

  @override
  void dispose() {
    _courierCtrl.dispose();
    _resiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Input Pengiriman'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _courierCtrl,
              decoration: const InputDecoration(
                labelText: 'Kurir / Ekspedisi',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Nama kurir wajib diisi.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _resiCtrl,
              decoration: const InputDecoration(
                labelText: 'Nomor Resi',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v ?? '').trim().length < 4 ? 'Nomor resi minimal 4 karakter.' : null,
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
          style: FilledButton.styleFrom(backgroundColor: penjualPrimaryColor),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              (
                courier: _courierCtrl.text.trim(),
                trackingNumber: _resiCtrl.text.trim(),
              ),
            );
          },
          child: const Text('Kirim Pesanan'),
        ),
      ],
    );
  }
}

class _CancelOrderDialog extends StatefulWidget {
  const _CancelOrderDialog();

  @override
  State<_CancelOrderDialog> createState() => _CancelOrderDialogState();
}

class _CancelOrderDialogState extends State<_CancelOrderDialog> {
  final _reasonCtrl = TextEditingController();

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Batalkan Pesanan'),
      content: TextField(
        controller: _reasonCtrl,
        maxLines: 2,
        decoration: const InputDecoration(
          labelText: 'Alasan pembatalan (opsional)',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kembali'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFB91C1C),
          ),
          onPressed: () => Navigator.pop(context, _reasonCtrl.text.trim()),
          child: const Text('Batalkan Pesanan'),
        ),
      ],
    );
  }
}
