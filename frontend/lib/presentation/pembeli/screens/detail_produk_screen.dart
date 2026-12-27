import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/utils/saved_location_loader.dart';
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
        title: const Text('Detail Produk'),
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        elevation: 0,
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
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: _border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Harga Satuan',
                      style: TextStyle(fontSize: 11.5, color: _muted),
                    ),
                    Text(
                      'Rp ${_formatRupiah(price)}/$unitLabel',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: stock > 0 ? _openCheckoutSheet : null,
                    icon: const Icon(Icons.shopping_cart_checkout_rounded, size: 18),
                    label: Text(
                      stock > 0 ? 'Pesan Sekarang' : 'Stok Habis',
                      style: const TextStyle(fontWeight: FontWeight.w700),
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
