import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/saved_location_loader.dart';
import '../../shared/direct_chat_screen.dart';
import '../../shared/use_current_location_button.dart';
import '../repositories/pembeli_repository.dart';
import 'pesanan_saya_screen.dart';

class DetailProdukScreen extends StatefulWidget {
  const DetailProdukScreen({
    super.key,
    required this.product,
    required this.repository,
  });

  final Map<String, dynamic> product;
  final PembeliRepository repository;

  @override
  State<DetailProdukScreen> createState() => _DetailProdukScreenState();
}

class _DetailProdukScreenState extends State<DetailProdukScreen> {
  static const _primary = Color(0xFF2563EB);
  static const _navy = Color(0xFF0F2D6B);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);
  static const _bg = Color(0xFFF4F7FC);

  Map<String, dynamic> _bankInfo = const {};
  bool _loadingBank = true;
  String _defaultAddress = '';
  String _defaultPhone = '';
  double? _defaultLatitude;
  double? _defaultLongitude;
  DateTime? _defaultLocationUpdatedAt;

  @override
  void initState() {
    super.initState();
    _loadExtras();
  }

  Future<void> _loadExtras() async {
    final sellerId = (widget.product['seller_id'] ?? '').toString().trim();
    if (sellerId.isNotEmpty) {
      try {
        _bankInfo = await widget.repository.fetchSellerBankAccount(sellerId);
      } catch (_) {}
    }

    final savedLocation = await loadSavedProfileLocation();
    _defaultAddress = savedLocation.address;
    _defaultPhone = savedLocation.phone;
    _defaultLatitude = savedLocation.latitude;
    _defaultLongitude = savedLocation.longitude;
    _defaultLocationUpdatedAt = savedLocation.updatedAt;

    if (mounted) {
      setState(() => _loadingBank = false);
    }
  }

  String _formatRupiah(num amount) {
    final raw = amount.toInt().toString();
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

  Future<void> _openNegotiateSheet() async {
    final p = widget.product;
    final name = (p['name'] ?? 'Produk').toString();
    final category = (p['category'] ?? 'Umum').toString().trim();
    final unit = (p['unit'] ?? 'pcs').toString().trim();
    final unitLabel = unit.isEmpty ? 'pcs' : unit;
    final catalogPrice = p['price'] is num
        ? (p['price'] as num).toInt()
        : int.tryParse('${p['price'] ?? 0}') ?? 0;
    final storeName = (p['_store_name'] ?? '').toString().trim();
    final fallbackLoc = (p['location'] ?? '').toString().trim();

    final qtyCtrl = TextEditingController(text: '1');
    final suggestedPrice = catalogPrice > 0
        ? ((catalogPrice * 0.9) / 1000).round() * 1000
        : 0;
    final bidCtrl = TextEditingController(
      text: suggestedPrice > 0 ? '$suggestedPrice' : '',
    );
    final locCtrl = TextEditingController(
      text: _defaultAddress.isNotEmpty ? _defaultAddress : fallbackLoc,
    );
    bool isSubmitting = false;
    String? sheetError;

    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final qty = int.tryParse(qtyCtrl.text.trim()) ?? 1;
          final safeQty = qty < 1 ? 1 : qty;
          final bidUnit = int.tryParse(bidCtrl.text.trim()) ?? 0;
          final totalBid = bidUnit * safeQty;
          final totalCatalog = catalogPrice * safeQty;
          final saving = totalCatalog - totalBid;

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.viewInsetsOf(ctx).bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.local_offer_outlined,
                          color: Color(0xFF16A34A),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Tawar Harga Produk',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: _navy,
                              ),
                            ),
                            Text(
                              '$name${storeName.isNotEmpty ? ' • $storeName' : ''}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: _muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Harga Katalog',
                          style: TextStyle(fontSize: 12.5, color: _muted),
                        ),
                        Text(
                          'Rp ${_formatRupiah(catalogPrice)}/$unitLabel',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: _navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: qtyCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setSheetState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Jumlah ($unitLabel)',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: bidCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setSheetState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Harga Tawar / $unitLabel',
                            prefixText: 'Rp ',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: locCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Lokasi Pengiriman',
                      hintText: 'Contoh: Pangkalpinang',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (bidUnit > 0) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Total Tawaran',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF166534),
                                ),
                              ),
                              Text(
                                'Rp ${_formatRupiah(totalBid)}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF16A34A),
                                ),
                              ),
                            ],
                          ),
                          if (saving > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF16A34A),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Hemat Rp ${_formatRupiah(saving)}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (sheetError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      sheetError!,
                      style: const TextStyle(
                        color: Color(0xFFB91C1C),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              final user =
                                  Supabase.instance.client.auth.currentUser;
                              if (user == null) {
                                setSheetState(
                                  () => sheetError =
                                      'Silakan login terlebih dahulu.',
                                );
                                return;
                              }
                              if (safeQty < 1 || bidUnit <= 0) {
                                setSheetState(
                                  () => sheetError =
                                      'Masukkan jumlah dan harga tawar yang valid.',
                                );
                                return;
                              }
                              if (locCtrl.text.trim().length < 2) {
                                setSheetState(
                                  () => sheetError =
                                      'Lokasi pengiriman wajib diisi.',
                                );
                                return;
                              }
                              setSheetState(() {
                                isSubmitting = true;
                                sheetError = null;
                              });
                              try {
                                await Supabase.instance.client
                                    .from('buyer_requests')
                                    .insert({
                                      'buyer_id': user.id,
                                      'product_name': name,
                                      'category':
                                          category.isEmpty ? 'Umum' : category,
                                      'quantity': safeQty,
                                      'location': locCtrl.text.trim(),
                                      'budget': totalBid,
                                      'status': 'OPEN',
                                    });
                                if (sheetCtx.mounted) {
                                  Navigator.pop(sheetCtx, true);
                                }
                              } catch (e) {
                                setSheetState(() {
                                  isSubmitting = false;
                                  sheetError = 'Gagal mengirim tawaran: $e';
                                });
                              }
                            },
                      icon: isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 18),
                      label: Text(
                        isSubmitting ? 'Mengirim...' : 'Kirim Tawaran Harga',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Tawaran dikirim ke Penjual lewat menu Penawaran Aktif. Balasan akan muncul di Penawaran Masuk (timer 5 menit).',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: _muted),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    qtyCtrl.dispose();
    bidCtrl.dispose();
    locCtrl.dispose();

    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tawaran terkirim! Cek balasan penjual di menu Penawaran Masuk.',
          ),
        ),
      );
    }
  }

  Future<void> _openCheckoutSheet() async {
    final p = widget.product;
    final productId = '${p['id'] ?? ''}';
    final name = (p['name'] ?? 'Produk').toString();
    final unit = (p['unit'] ?? 'pcs').toString().trim();
    final unitLabel = unit.isEmpty ? 'pcs' : unit;
    final price = p['price'] is num
        ? (p['price'] as num).toInt()
        : int.tryParse('${p['price'] ?? 0}') ?? 0;
    final stock = p['stock'] is num
        ? (p['stock'] as num).toInt()
        : int.tryParse('${p['stock'] ?? 0}') ?? 0;

    final bankName = (_bankInfo['bank_name'] ?? '').toString().trim();
    final accountNumber = (_bankInfo['account_number'] ?? '').toString().trim();
    final accountHolder = (_bankInfo['account_holder'] ?? '').toString().trim();
    final hasBank = bankName.isNotEmpty && accountNumber.isNotEmpty;

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _ProductCheckoutSheet(
        productId: productId,
        name: name,
        unitLabel: unitLabel,
        price: price,
        stock: stock,
        initialAddress: _defaultAddress,
        initialPhone: _defaultPhone,
        initialLatitude: _defaultLatitude,
        initialLongitude: _defaultLongitude,
        initialLocationUpdatedAt: _defaultLocationUpdatedAt,
        bankName: bankName,
        accountNumber: accountNumber,
        accountHolder: accountHolder,
        hasBank: hasBank,
        repository: widget.repository,
        formatRupiah: _formatRupiah,
      ),
    );

    if (created == true && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PesananSayaScreen(repository: widget.repository),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final name = (p['name'] ?? 'Produk').toString();
    final storeName = (p['_store_name'] ?? 'Toko Lokal Nusaniaga')
        .toString()
        .trim();
    final category = (p['category'] ?? 'Umum').toString().trim();
    final location = (p['location'] ?? '-').toString().trim();
    final unit = (p['unit'] ?? 'pcs').toString().trim();
    final unitLabel = unit.isEmpty ? 'pcs' : unit;
    final quality = (p['quality'] ?? '').toString().trim();
    final rawDist = p['distribution_area'];
    final distributionArea = rawDist is List
        ? rawDist
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .join(', ')
        : (rawDist ?? '').toString().trim();
    final description = (p['description'] ?? '').toString().trim();
    final imageUrl =
        (p['image_url'] ?? p['photo_url'] ?? '').toString().trim();
    final price = p['price'] is num
        ? (p['price'] as num).toInt()
        : int.tryParse('${p['price'] ?? 0}') ?? 0;
    final stock = p['stock'] is num
        ? (p['stock'] as num).toInt()
        : int.tryParse('${p['stock'] ?? 0}') ?? 0;

    final bankName = (_bankInfo['bank_name'] ?? '').toString().trim();
    final accountNumber = (_bankInfo['account_number'] ?? '').toString().trim();

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'Detail Produk',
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
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          // Foto produk besar
          Container(
            color: Colors.white,
            child: imageUrl.isNotEmpty
                ? Image.network(
                    imageUrl,
                    height: 260,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _imagePlaceholder(),
                  )
                : _imagePlaceholder(),
          ),
          // Kartu Harga & Judul
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Rp ${_formatRupiah(price)} / $unitLabel',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: _primary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _TagChip(
                      icon: Icons.category_outlined,
                      label: category,
                      bg: const Color(0xFFEFF6FF),
                      fg: _primary,
                    ),
                    _TagChip(
                      icon: Icons.inventory_2_outlined,
                      label: stock > 0 ? 'Stok: $stock $unitLabel' : 'Stok Habis',
                      bg: stock > 0
                          ? const Color(0xFFDCFCE7)
                          : const Color(0xFFFEE2E2),
                      fg: stock > 0
                          ? const Color(0xFF166534)
                          : const Color(0xFF991B1B),
                    ),
                    if (quality.isNotEmpty)
                      _TagChip(
                        icon: Icons.verified_outlined,
                        label: 'Kualitas: $quality',
                        bg: const Color(0xFFFEF3C7),
                        fg: const Color(0xFF92400E),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Kartu Informasi Toko
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const CircleAvatar(
                      radius: 22,
                      backgroundColor: Color(0xFFEFF6FF),
                      child: Icon(Icons.storefront_rounded, color: _primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            storeName.isEmpty
                                ? 'Toko Lokal Nusaniaga'
                                : storeName,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _navy,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 14,
                                color: _muted,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  location,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: _muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (distributionArea.isNotEmpty) ...[
                  const Divider(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.local_shipping_outlined,
                        size: 16,
                        color: _muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Wilayah Distribusi: $distributionArea',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (!_loadingBank &&
                    bankName.isNotEmpty &&
                    accountNumber.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.account_balance_outlined,
                        size: 16,
                        color: Color(0xFF16A34A),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Pembayaran: Transfer $bankName tersedia',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF166534),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Kartu Deskripsi Produk
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Deskripsi Produk',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  description.isEmpty
                      ? 'Produk lokal berkualitas langsung dari pelaku usaha di wilayah $location.'
                      : description,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: Color(0xFF334155),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: _border)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 46,
                height: 46,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: const Color(0xFFEFF6FF),
                    foregroundColor: _primary,
                    side: const BorderSide(color: Color(0xFFBFDBFE)),
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => DirectChatHelper.openProductChat(
                    context,
                    product: p,
                  ),
                  child: const Tooltip(
                    message: 'Chat Penjual',
                    child: Icon(Icons.chat_bubble_outline_rounded, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 4,
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF16A34A),
                      side: const BorderSide(color: Color(0xFF86EFAC)),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: stock > 0 ? _openNegotiateSheet : null,
                    icon: const Icon(Icons.local_offer_outlined, size: 17),
                    label: const Text(
                      'Tawar',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _primary,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: stock > 0 ? _openCheckoutSheet : null,
                    icon: const Icon(
                      Icons.shopping_cart_checkout_rounded,
                      size: 18,
                    ),
                    label: Text(
                      stock > 0 ? 'Pesan' : 'Stok Habis',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _imagePlaceholder() {
    return Container(
      height: 220,
      width: double.infinity,
      color: const Color(0xFFEFF6FF),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inventory_2_outlined, size: 54, color: _primary),
          SizedBox(height: 8),
          Text(
            'Foto produk belum tersedia',
            style: TextStyle(color: _muted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _ProductCheckoutSheet extends StatefulWidget {
  const _ProductCheckoutSheet({
    required this.productId,
    required this.name,
    required this.unitLabel,
    required this.price,
    required this.stock,
    required this.initialAddress,
    required this.initialPhone,
    this.initialLatitude,
    this.initialLongitude,
    this.initialLocationUpdatedAt,
    required this.bankName,
    required this.accountNumber,
    required this.accountHolder,
    required this.hasBank,
    required this.repository,
    required this.formatRupiah,
  });

  final String productId;
  final String name;
  final String unitLabel;
  final int price;
  final int stock;
  final String initialAddress;
  final String initialPhone;
  final double? initialLatitude;
  final double? initialLongitude;
  final DateTime? initialLocationUpdatedAt;
  final String bankName;
  final String accountNumber;
  final String accountHolder;
  final bool hasBank;
  final PembeliRepository repository;
  final String Function(num amount) formatRupiah;

  @override
  State<_ProductCheckoutSheet> createState() => _ProductCheckoutSheetState();
}

class _ProductCheckoutSheetState extends State<_ProductCheckoutSheet> {
  static const _primary = Color(0xFF2563EB);
  static const _navy = Color(0xFF0F2D6B);
  static const _muted = Color(0xFF64748B);

  late final TextEditingController _qtyCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _notesCtrl;
  double? _shippingLat;
  double? _shippingLng;
  DateTime? _shippingLocUpdatedAt;
  bool _isOrdering = false;
  String? _sheetError;

  @override
  void initState() {
    super.initState();
    _qtyCtrl = TextEditingController(text: '1');
    _addressCtrl = TextEditingController(text: widget.initialAddress);
    _phoneCtrl = TextEditingController(text: widget.initialPhone);
    _notesCtrl = TextEditingController();
    _shippingLat = widget.initialLatitude;
    _shippingLng = widget.initialLongitude;
    _shippingLocUpdatedAt = widget.initialLocationUpdatedAt;
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final parsedQty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (parsedQty < 1) {
      setState(() => _sheetError = 'Jumlah minimal 1.');
      return;
    }
    if (widget.stock > 0 && parsedQty > widget.stock) {
      setState(
        () => _sheetError =
            'Jumlah melebihi stok tersedia (${widget.stock} ${widget.unitLabel}).',
      );
      return;
    }
    if (_addressCtrl.text.trim().isEmpty) {
      setState(() => _sheetError = 'Alamat pengiriman wajib diisi.');
      return;
    }
    if (_phoneCtrl.text.trim().isEmpty) {
      setState(() => _sheetError = 'Nomor HP wajib diisi.');
      return;
    }

    setState(() {
      _isOrdering = true;
      _sheetError = null;
    });
    try {
      await widget.repository.createDirectOrder(
        productId: widget.productId,
        quantity: parsedQty,
        shippingAddress: _addressCtrl.text.trim(),
        shippingLatitude: _shippingLat,
        shippingLongitude: _shippingLng,
        shippingLocationUpdatedAt: _shippingLocUpdatedAt,
        phone: _phoneCtrl.text.trim(),
        notes: _notesCtrl.text.trim(),
      );
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isOrdering = false;
        _sheetError = 'Gagal membuat pesanan: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 1;
    final safeQty = qty < 1 ? 1 : qty;
    final total = widget.price * safeQty;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Pesan ${widget.name}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _navy,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Rp ${widget.formatRupiah(widget.price)} / ${widget.unitLabel}  •  Stok tersedia: ${widget.stock} ${widget.unitLabel}',
              style: const TextStyle(fontSize: 13, color: _muted),
            ),
            const SizedBox(height: 14),
            if (widget.hasBank)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.account_balance_outlined,
                      color: _primary,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Transfer ke ${widget.bankName} ${widget.accountNumber}\na.n. ${widget.accountHolder}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _navy,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Salin nomor rekening',
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: widget.accountNumber),
                        );
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          const SnackBar(
                            content: Text('Nomor rekening disalin.'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 18),
                    ),
                  ],
                ),
              ),
            TextField(
              controller: _qtyCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Jumlah (${widget.unitLabel})',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _addressCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alamat Pengiriman',
                hintText: 'Masukkan alamat lengkap penerima',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                UseCurrentLocationButton(
                  compact: true,
                  onLocationPicked: (loc) {
                    setState(() {
                      _addressCtrl.text = loc.address;
                      _shippingLat = loc.latitude;
                      _shippingLng = loc.longitude;
                      _shippingLocUpdatedAt = loc.updatedAt;
                      _sheetError = null;
                    });
                  },
                  onError: (err) {
                    setState(() => _sheetError = err.message);
                  },
                ),
                if (_shippingLat != null && _shippingLng != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_shippingLat!.toStringAsFixed(4)}, ${_shippingLng!.toStringAsFixed(4)}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF059669),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Nomor HP / WhatsApp',
                hintText: 'Contoh: 081234567890',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesCtrl,
              decoration: const InputDecoration(
                labelText: 'Catatan untuk Penjual (opsional)',
                border: OutlineInputBorder(),
              ),
            ),
            if (_sheetError != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Text(
                  _sheetError!,
                  style: const TextStyle(
                    color: Color(0xFFB91C1C),
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total Pembayaran',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  'Rp ${widget.formatRupiah(total)}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _isOrdering ? null : _submit,
                child: _isOrdering
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Buat Pesanan',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
