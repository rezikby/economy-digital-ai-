import 'package:flutter/material.dart';

import '../models/penjual_models.dart';
import '../../shared/direct_chat_screen.dart';
import '../repositories/penjual_repository.dart';
import '../widgets/penjual_state_widgets.dart';

class PenawaranAktifScreen extends StatefulWidget {
  const PenawaranAktifScreen({super.key, this.repository});

  final PenjualRepository? repository;

  @override
  State<PenawaranAktifScreen> createState() => _PenawaranAktifScreenState();
}

class _PenawaranAktifScreenState extends State<PenawaranAktifScreen>
    with SingleTickerProviderStateMixin {
  late final PenjualRepository _repository;
  late final TabController _tabController;

  SellerOffersBundle? _bundle;
  List<SellerProduct> _products = const [];
  bool _isLoading = true;
  bool _isMutating = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PenjualRepository();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final results = await Future.wait([
        _repository.fetchOffers(),
        _repository.fetchProducts(),
      ]);
      if (!mounted) return;
      setState(() {
        _bundle = results[0] as SellerOffersBundle;
        _products = results[1] as List<SellerProduct>;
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
        _errorMessage = 'Terjadi kesalahan saat memuat penawaran aktif.';
        _isLoading = false;
      });
    }
  }

  Future<void> _openOfferDialog({
    required BuyerRequestItem? request,
    SellerOffer? existingOffer,
  }) async {
    final result = await showDialog<_OfferFormResult>(
      context: context,
      builder: (_) => _OfferFormDialog(
        request: request,
        existingOffer: existingOffer,
        products: _products.where((p) => p.isActive).toList(growable: false),
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _isMutating = true);
    try {
      if (existingOffer == null && request != null) {
        await _repository.createOffer(
          requestId: request.id,
          productId: result.productId,
          offeredPrice: result.price,
          offeredQuantity: result.quantity,
          message: result.message,
          validMinutes: result.validMinutes,
        );
        if (!mounted) return;
        showPenjualNotification(
          context,
          'Penawaran untuk "${request.productName}" berhasil dikirim.',
          type: PenjualNotificationType.success,
        );
        _tabController.animateTo(1);
      } else if (existingOffer != null) {
        await _repository.updateOffer(
          offerId: existingOffer.id,
          offeredPrice: result.price,
          offeredQuantity: result.quantity,
          message: result.message,
        );
        if (!mounted) return;
        showPenjualNotification(
          context,
          'Penawaran berhasil diperbarui.',
          type: PenjualNotificationType.success,
        );
      }
      await _loadData();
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

  Future<void> _withdrawOffer(SellerOffer offer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tarik Penawaran'),
        content: const Text(
          'Yakin ingin menarik penawaran ini sebelum pembeli merespons?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Tarik Penawaran'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isMutating = true);
    try {
      await _repository.updateOffer(
        offerId: offer.id,
        status: 'WITHDRAWN',
      );
      if (!mounted) return;
      showPenjualNotification(
        context,
        'Penawaran berhasil ditarik.',
        type: PenjualNotificationType.info,
      );
      await _loadData();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: penjualBgColor,
      appBar: AppBar(
        title: const Text(
          'Penawaran Aktif',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Muat ulang penawaran',
            onPressed: _isLoading || _isMutating ? null : _loadData,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB))),
            ),
            child: TabBar(
              controller: _tabController,
              labelColor: penjualPrimaryColor,
              unselectedLabelColor: const Color(0xFF64748B),
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 13.5,
              ),
              indicatorColor: penjualPrimaryColor,
              indicatorWeight: 2.5,
              tabs: [
                Tab(
                  text:
                      'Permintaan Pembeli (${_bundle?.requests.length ?? 0})',
                ),
                Tab(text: 'Penawaran Saya (${_bundle?.offers.length ?? 0})'),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          if (_isMutating) const LinearProgressIndicator(minHeight: 3),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const PenjualLoadingState(
        message: 'Memuat permintaan pembeli dan penawaran...',
      );
    }
    if (_errorMessage != null) {
      return PenjualErrorState(
        message: _errorMessage!,
        onRetry: _loadData,
      );
    }

    final bundle = _bundle ?? const SellerOffersBundle(requests: [], offers: []);

    return TabBarView(
      controller: _tabController,
      children: [
        _buildRequestsTab(bundle.requests, bundle.offers),
        _buildOffersTab(bundle.offers),
      ],
    );
  }

  Widget _buildRequestsTab(
    List<BuyerRequestItem> requests,
    List<SellerOffer> myOffers,
  ) {
    if (requests.isEmpty) {
      return const PenjualEmptyState(
        icon: Icons.campaign_outlined,
        title: 'Belum Ada Permintaan Pembeli',
        subtitle:
            'Permintaan produk dari pembeli akan muncul di sini untuk Anda ajukan penawaran harga.',
      );
    }

    final offeredRequestIds = myOffers
        .where((offer) => offer.status == 'PENDING' || offer.status == 'ACCEPTED')
        .map((offer) => offer.requestId)
        .toSet();

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const PenjualAlertBanner(
            icon: Icons.handshake_outlined,
            message:
                'Negosiasi Pembeli: ajukan harga terbaik untuk permintaan yang sesuai stok toko Anda.',
          ),
          const SizedBox(height: 12),
          ...requests.map((req) {
            final alreadyOffered = offeredRequestIds.contains(req.id);
            return Card(
              color: Colors.white,
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: penjualBorderColor),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            req.productName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: penjualInkColor,
                            ),
                          ),
                        ),
                        _OfferStatusBadge(status: req.status),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Kebutuhan: ${req.quantity} unit • Anggaran: '
                      '${req.budget > 0 ? formatRupiah(req.budget) : 'Fleksibel'}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: penjualPrimaryColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Kategori: ${req.category} • Lokasi: ${req.location}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: penjualMutedColor,
                      ),
                    ),
                    if (req.notes != null && req.notes!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        req.notes!,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: penjualPrimaryColor,
                            side: const BorderSide(color: Color(0xFFBFDBFE)),
                          ),
                          onPressed: () => DirectChatHelper.openDirectChat(
                            context,
                            buyerId: req.buyerId,
                            buyerName: req.buyerName,
                            requestId: req.id,
                            productName: req.productName,
                            productPrice: req.budget,
                          ),
                          icon: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 16,
                          ),
                          label: const Text('Chat'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: penjualPrimaryColor,
                          ),
                          onPressed: alreadyOffered || _isMutating
                              ? null
                              : () => _openOfferDialog(request: req),
                          icon: const Icon(Icons.local_offer_outlined, size: 18),
                          label: Text(
                            alreadyOffered
                                ? 'Sudah Diajukan'
                                : 'Ajukan Penawaran',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildOffersTab(List<SellerOffer> offers) {
    if (offers.isEmpty) {
      return PenjualEmptyState(
        icon: Icons.local_offer_outlined,
        title: 'Belum Ada Penawaran Dikirim',
        subtitle:
            'Pilih permintaan pembeli di tab sebelah untuk mulai bernegosiasi.',
        actionLabel: 'Lihat Permintaan',
        onAction: () => _tabController.animateTo(0),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: offers.map((offer) {
          final isPending = offer.status == 'PENDING';
          return Card(
            color: Colors.white,
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: penjualBorderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          offer.requestProductName ??
                              'Permintaan #${offer.requestId}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: penjualInkColor,
                          ),
                        ),
                      ),
                      _OfferStatusBadge(status: offer.status),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Penawaran Anda: ${formatRupiah(offer.offeredPrice)} '
                    '(${offer.offeredQuantity} unit)',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: penjualPrimaryColor,
                    ),
                  ),
                  if (offer.productName != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Produk terkait: ${offer.productName}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: penjualMutedColor,
                      ),
                    ),
                  ],
                  if (offer.message.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      offer.message,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                  if (offer.expiresAt != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Berlaku s.d. ${formatDateTimeShort(offer.expiresAt)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: penjualMutedColor,
                      ),
                    ),
                  ],
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: penjualPrimaryColor,
                          side: const BorderSide(color: Color(0xFFBFDBFE)),
                        ),
                        onPressed: () {
                          BuyerRequestItem? matchedReq;
                          for (final r
                              in _bundle?.requests ?? const <BuyerRequestItem>[]) {
                            if (r.id == offer.requestId) {
                              matchedReq = r;
                              break;
                            }
                          }
                          DirectChatHelper.openDirectChat(
                            context,
                            buyerId: matchedReq?.buyerId,
                            buyerName: matchedReq?.buyerName,
                            requestId: offer.requestId,
                            offerId: offer.id,
                            productId: offer.productId,
                            productName: offer.productName ??
                                offer.requestProductName ??
                                'Produk',
                            productPrice: offer.offeredPrice,
                          );
                        },
                        icon: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 16,
                        ),
                        label: const Text('Chat Pembeli'),
                      ),
                      if (isPending) ...[
                        const Spacer(),
                        TextButton(
                          onPressed: _isMutating
                              ? null
                              : () => _openOfferDialog(
                                  request: null,
                                  existingOffer: offer,
                                ),
                          child: const Text('Ubah Harga'),
                        ),
                        const SizedBox(width: 4),
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFB91C1C),
                          ),
                          onPressed: _isMutating
                              ? null
                              : () => _withdrawOffer(offer),
                          child: const Text('Tarik'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _OfferStatusBadge extends StatelessWidget {
  const _OfferStatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalized = status.toUpperCase();
    final (Color bg, Color fg) = switch (normalized) {
      'OPEN' || 'PENDING' => (
        const Color(0xFFE8EDFD),
        penjualPrimaryColor,
      ),
      'NEGOTIATING' => (
        const Color(0xFFFEF3C7),
        const Color(0xFFB45309),
      ),
      'ACCEPTED' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
      'REJECTED' || 'WITHDRAWN' || 'EXPIRED' => (
        const Color(0xFFFEE2E2),
        const Color(0xFFB91C1C),
      ),
      _ => (const Color(0xFFF1F5F9), penjualMutedColor),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        normalized,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _OfferFormResult {
  const _OfferFormResult({
    required this.price,
    required this.quantity,
    required this.message,
    required this.validMinutes,
    this.productId,
  });

  final int price;
  final int quantity;
  final String message;
  final int validMinutes;
  final String? productId;
}

class _OfferFormDialog extends StatefulWidget {
  const _OfferFormDialog({
    required this.request,
    required this.products,
    this.existingOffer,
  });

  final BuyerRequestItem? request;
  final SellerOffer? existingOffer;
  final List<SellerProduct> products;

  @override
  State<_OfferFormDialog> createState() => _OfferFormDialogState();
}

class _OfferFormDialogState extends State<_OfferFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _priceCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _msgCtrl;
  String? _selectedProductId;
  int _validMinutes = 5;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingOffer;
    final req = widget.request;
    _priceCtrl = TextEditingController(
      text: existing != null
          ? '${existing.offeredPrice}'
          : (req != null && req.budget > 0 ? '${req.budget}' : ''),
    );
    _qtyCtrl = TextEditingController(
      text: existing != null
          ? '${existing.offeredQuantity}'
          : '${req?.quantity ?? 1}',
    );
    _msgCtrl = TextEditingController(text: existing?.message ?? '');
    _selectedProductId = existing?.productId;
  }

  @override
  void dispose() {
    _priceCtrl.dispose();
    _qtyCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingOffer != null;
    return AlertDialog(
      title: Text(isEdit ? 'Ubah Penawaran' : 'Ajukan Penawaran'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.request != null) ...[
                  Text(
                    'Permintaan: ${widget.request!.productName}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                ],
                if (!isEdit && widget.products.isNotEmpty) ...[
                  DropdownButtonFormField<String?>(
                    initialValue: _selectedProductId,
                    decoration: const InputDecoration(
                      labelText: 'Tautkan Produk Toko (opsional)',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Tanpa tautan produk'),
                      ),
                      ...widget.products.map(
                        (p) => DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text('${p.name} (${formatRupiah(p.price)})'),
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() => _selectedProductId = value);
                      if (value != null) {
                        final selected = widget.products.firstWhere(
                          (p) => p.id == value,
                        );
                        if (_priceCtrl.text.trim().isEmpty) {
                          _priceCtrl.text = '${selected.price}';
                        }
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Harga Penawaran (Rp)',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final parsed = int.tryParse((v ?? '').trim());
                          if (parsed == null || parsed <= 0) {
                            return 'Harga harus > 0.';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _qtyCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Jumlah',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final parsed = int.tryParse((v ?? '').trim());
                          if (parsed == null || parsed <= 0) {
                            return 'Jumlah harus > 0.';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (!isEdit) ...[
                  DropdownButtonFormField<int>(
                    initialValue: _validMinutes,
                    decoration: const InputDecoration(
                      labelText: 'Masa Berlaku Penawaran',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 5, child: Text('5 menit')),
                      DropdownMenuItem(value: 15, child: Text('15 menit')),
                      DropdownMenuItem(value: 60, child: Text('1 jam')),
                      DropdownMenuItem(value: 1440, child: Text('24 jam')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _validMinutes = v);
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _msgCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Catatan Negosiasi',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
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
              _OfferFormResult(
                productId: _selectedProductId,
                price: int.parse(_priceCtrl.text.trim()),
                quantity: int.parse(_qtyCtrl.text.trim()),
                message: _msgCtrl.text.trim(),
                validMinutes: _validMinutes,
              ),
            );
          },
          child: Text(isEdit ? 'Simpan' : 'Kirim Penawaran'),
        ),
      ],
    );
  }
}
