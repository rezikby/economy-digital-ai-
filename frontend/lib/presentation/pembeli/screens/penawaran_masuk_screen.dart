import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/utils/saved_location_loader.dart';
import '../../shared/direct_chat_screen.dart';
import '../../shared/use_current_location_button.dart';
import '../repositories/pembeli_repository.dart';
import 'pesanan_saya_screen.dart';

class PenawaranMasukScreen extends StatefulWidget {
  const PenawaranMasukScreen({super.key, this.repository});

  final PembeliRepository? repository;

  @override
  State<PenawaranMasukScreen> createState() => _PenawaranMasukScreenState();
}

class _PenawaranMasukScreenState extends State<PenawaranMasukScreen> {
  static const _primary = Color(0xFF2563EB);
  static const _ink = Color(0xFF1E293B);

  late final PembeliRepository _repository;
  List<BuyerIncomingOffer> _offers = const [];
  bool _isLoading = true;
  String? _error;
  String _selectedStatus = 'all';
  String? _busyOfferId;
  Timer? _countdownTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PembeliRepository();
    _loadOffers();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadOffers() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await _repository.fetchOffers(status: _selectedStatus);
      if (!mounted) return;
      setState(() {
        _offers = data;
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

  Future<void> _acceptOffer(BuyerIncomingOffer offer) async {
    final savedLoc = await loadSavedProfileLocation();
    if (!mounted) return;
    final initialAddress =
        (offer.requestLocation != null &&
            offer.requestLocation!.trim().isNotEmpty)
        ? offer.requestLocation!.trim()
        : savedLoc.address;
    final addressCtrl = TextEditingController(text: initialAddress);
    final notesCtrl = TextEditingController();
    double? shippingLat = savedLoc.latitude;
    double? shippingLng = savedLoc.longitude;
    DateTime? shippingLocUpdatedAt = savedLoc.updatedAt;
    String? dialogError;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Terima Penawaran'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Produk: ${offer.requestProductName ?? 'Penawaran Penjual'}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  'Total: Rp ${_formatRupiah(offer.offeredPrice * offer.offeredQuantity)} '
                  '(${offer.offeredQuantity} × Rp ${_formatRupiah(offer.offeredPrice)})',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: addressCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Alamat Pengiriman',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    UseCurrentLocationButton(
                      compact: true,
                      onLocationPicked: (loc) {
                        setDialogState(() {
                          addressCtrl.text = loc.address;
                          shippingLat = loc.latitude;
                          shippingLng = loc.longitude;
                          shippingLocUpdatedAt = loc.updatedAt;
                          dialogError = null;
                        });
                      },
                      onError: (err) {
                        setDialogState(() => dialogError = err.message);
                      },
                    ),
                    if (shippingLat != null && shippingLng != null)
                      Text(
                        '${shippingLat!.toStringAsFixed(4)}, ${shippingLng!.toStringAsFixed(4)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF059669),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    dialogError!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFB91C1C),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (opsional)',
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
              style: FilledButton.styleFrom(backgroundColor: _primary),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Terima & Buat Pesanan'),
            ),
          ],
        ),
      ),
    );

    final address = addressCtrl.text.trim();
    final notes = notesCtrl.text.trim();
    addressCtrl.dispose();
    notesCtrl.dispose();

    if (confirmed != true || !mounted) return;

    setState(() => _busyOfferId = offer.id);
    try {
      await _repository.acceptOffer(
        offerId: offer.id,
        shippingAddress: address,
        shippingLatitude: shippingLat,
        shippingLongitude: shippingLng,
        shippingLocationUpdatedAt: shippingLocUpdatedAt,
        notes: notes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Penawaran diterima! Pesanan berhasil dibuat.'),
          action: SnackBarAction(
            label: 'Lihat Pesanan',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PesananSayaScreen()),
            ),
          ),
        ),
      );
      await _loadOffers();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menerima penawaran: $e')));
    } finally {
      if (mounted) setState(() => _busyOfferId = null);
    }
  }

  Future<void> _rejectOffer(BuyerIncomingOffer offer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tolak Penawaran'),
        content: const Text('Yakin ingin menolak penawaran dari penjual ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Tolak'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busyOfferId = offer.id);
    try {
      await _repository.rejectOffer(offer.id);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Penawaran ditolak.')));
      await _loadOffers();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menolak penawaran: $e')));
    } finally {
      if (mounted) setState(() => _busyOfferId = null);
    }
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (duration.inHours > 0) {
      return '${duration.inHours}:$minutes:$seconds';
    }
    return '$minutes:$seconds';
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
      ('PENDING', 'Menunggu'),
      ('ACCEPTED', 'Diterima'),
      ('REJECTED', 'Ditolak'),
      ('EXPIRED', 'Kedaluwarsa'),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FC),
      appBar: AppBar(
        title: const Text(
          'Penawaran Masuk',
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
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadOffers,
          ),
        ],
      ),
      body: Column(
        children: [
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
                        _loadOffers();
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
                onPressed: _loadOffers,
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      );
    }
    if (_offers.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadOffers,
        child: ListView(
          children: const [
            SizedBox(height: 120),
            Icon(Icons.local_offer_outlined, size: 48, color: Colors.black38),
            SizedBox(height: 12),
            Center(
              child: Text(
                'Belum ada penawaran masuk.',
                style: TextStyle(fontSize: 15, color: Colors.black54),
              ),
            ),
            SizedBox(height: 6),
            Center(
              child: Text(
                'Buat permintaan produk terlebih dahulu agar penjual bisa mengirim penawaran.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.black45),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadOffers,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: _offers.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) => _buildOfferCard(_offers[index]),
      ),
    );
  }

  Widget _buildOfferCard(BuyerIncomingOffer offer) {
    final expired = offer.isExpiredAt(_now);
    final effectiveStatus = offer.isPending && expired
        ? 'EXPIRED'
        : offer.status;
    final canRespond = offer.isPending && !expired;
    final remaining = offer.remainingTime(_now);
    final isBusy = _busyOfferId == offer.id;

    Color badgeColor;
    String badgeText;
    switch (effectiveStatus) {
      case 'PENDING':
        badgeColor = const Color(0xFFD97706);
        badgeText = 'MENUNGGU';
      case 'ACCEPTED':
        badgeColor = const Color(0xFF15803D);
        badgeText = 'DITERIMA';
      case 'REJECTED':
        badgeColor = const Color(0xFFB91C1C);
        badgeText = 'DITOLAK';
      case 'EXPIRED':
        badgeColor = Colors.grey.shade600;
        badgeText = 'EXPIRED';
      default:
        badgeColor = Colors.blueGrey;
        badgeText = effectiveStatus;
    }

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
                  offer.requestProductName ?? 'Penawaran Produk',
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
          const SizedBox(height: 8),
          Text(
            'Rp ${_formatRupiah(offer.offeredPrice)} × ${offer.offeredQuantity} '
            '= Rp ${_formatRupiah(offer.offeredPrice * offer.offeredQuantity)}',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: _primary,
            ),
          ),
          if (offer.requestLocation != null &&
              offer.requestLocation!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Lokasi: ${offer.requestLocation}',
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
          ],
          if (offer.message.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Pesan penjual: "${offer.message}"',
              style: const TextStyle(fontSize: 13, color: Colors.black87),
            ),
          ],
          if (canRespond && offer.expiresAt != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.timer_outlined,
                  size: 16,
                  color: Color(0xFFD97706),
                ),
                const SizedBox(width: 6),
                Text(
                  'Sisa waktu: ${_formatDuration(remaining)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFD97706),
                  ),
                ),
              ],
            ),
          ],
          if (canRespond) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                    ),
                    onPressed: isBusy ? null : () => _rejectOffer(offer),
                    child: const Text('Tolak'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _primary),
                    onPressed: isBusy ? null : () => _acceptOffer(offer),
                    child: isBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Terima'),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _primary,
                side: const BorderSide(color: Color(0xFFBFDBFE)),
                backgroundColor: const Color(0xFFEFF6FF),
              ),
              onPressed: () => DirectChatHelper.openDirectChat(
                context,
                sellerId: offer.sellerId,
                requestId: offer.requestId,
                offerId: offer.id,
                productId: offer.productId,
                productName: offer.requestProductName ?? 'Produk',
                productPrice: offer.offeredPrice,
              ),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 17),
              label: const Text('Chat Penjual'),
            ),
          ),
        ],
      ),
    );
  }
}
