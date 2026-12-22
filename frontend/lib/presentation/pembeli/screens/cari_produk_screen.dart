import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../repositories/pembeli_repository.dart';
import 'pesanan_saya_screen.dart';

class CariProdukScreen extends StatefulWidget {
  final int initialTab;
  const CariProdukScreen({super.key, this.initialTab = 0});

  @override
  State<CariProdukScreen> createState() => _CariProdukScreenState();
}

class _CariProdukScreenState extends State<CariProdukScreen>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  final _repository = PembeliRepository();
  late TabController _tabController;

  // Pencarian & Filter Produk
  final _searchCtrl = TextEditingController();
  final _maxBudgetCtrl = TextEditingController();
  String _selectedCategory = 'Semua';
  late Future<List<Map<String, dynamic>>> _productsFuture;

  static const _categories = [
    'Semua',
    'Pertanian',
    'Perikanan',
    'UMKM',
    'Kerajinan',
    'Perdagangan',
    'Lainnya',
  ];

  // Form Permintaan Produk
  final _namaProdukCtrl = TextEditingController();
  final _kategoriCtrl = TextEditingController();
  final _jumlahCtrl = TextEditingController();
  final _lokasiCtrl = TextEditingController();
  final _anggaranCtrl = TextEditingController();
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    _productsFuture = _loadProducts();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    _maxBudgetCtrl.dispose();
    _namaProdukCtrl.dispose();
    _kategoriCtrl.dispose();
    _jumlahCtrl.dispose();
    _lokasiCtrl.dispose();
    _anggaranCtrl.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadProducts() async {
    final rows = await _supabase
        .from('products')
        .select()
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  void _refreshProducts() {
    setState(() {
      _productsFuture = _loadProducts();
    });
  }

  List<Map<String, dynamic>> _applyFilters(List<Map<String, dynamic>> items) {
    final query = _searchCtrl.text.trim().toLowerCase();
    final maxBudget = num.tryParse(_maxBudgetCtrl.text.trim());

    return items.where((p) {
      final isActive = p['is_active'];
      final status = (p['status'] ?? '').toString().toUpperCase();
      if (isActive == false || status == 'INACTIVE') {
        return false;
      }

      if (query.isNotEmpty) {
        final name = (p['name'] ?? '').toString().toLowerCase();
        final location = (p['location'] ?? '').toString().toLowerCase();
        final category = (p['category'] ?? '').toString().toLowerCase();
        final description = (p['description'] ?? '').toString().toLowerCase();
        if (!name.contains(query) &&
            !location.contains(query) &&
            !category.contains(query) &&
            !description.contains(query)) {
          return false;
        }
      }

      if (_selectedCategory != 'Semua') {
        final cat = (p['category'] ?? '').toString().toLowerCase();
        if (cat != _selectedCategory.toLowerCase()) {
          return false;
        }
      }

      if (maxBudget != null && maxBudget > 0) {
        final price = p['price'] is num
            ? p['price'] as num
            : num.tryParse('${p['price'] ?? 0}') ?? 0;
        if (price > maxBudget) {
          return false;
        }
      }

      return true;
    }).toList();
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

  Future<void> _openOrderSheet(Map<String, dynamic> product) async {
    final productId = '${product['id'] ?? ''}';
    final sellerId = (product['seller_id'] ?? '').toString().trim();
    final name = (product['name'] ?? 'Produk').toString();
    final location = (product['location'] ?? '-').toString();
    final unit = (product['unit'] ?? 'pcs').toString().trim();
    final quality = (product['quality'] ?? '').toString().trim();
    final rawDist = product['distribution_area'];
    final distributionArea = rawDist is List
        ? rawDist.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).join(', ')
        : (rawDist ?? '').toString().trim();
    final description = (product['description'] ?? '').toString();
    final imageUrl =
        (product['image_url'] ?? product['photo_url'] ?? '').toString().trim();
    final price = product['price'] is num
        ? (product['price'] as num).toInt()
        : int.tryParse('${product['price'] ?? 0}') ?? 0;
    final stock = product['stock'] is num
        ? (product['stock'] as num).toInt()
        : int.tryParse('${product['stock'] ?? 0}') ?? 0;

    final qtyCtrl = TextEditingController(text: '1');
    final addressCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    bool isOrdering = false;
    String? sheetError;

    Map<String, dynamic> bankInfo = const {};
    if (sellerId.isNotEmpty) {
      try {
        bankInfo = await _repository.fetchSellerBankAccount(sellerId);
      } catch (_) {
        // Abaikan jika gagal memuat rekening penjual
      }
    }
    if (!mounted) {
      qtyCtrl.dispose();
      addressCtrl.dispose();
      phoneCtrl.dispose();
      notesCtrl.dispose();
      return;
    }

    final bankName = (bankInfo['bank_name'] ?? '').toString().trim();
    final accountNumber = (bankInfo['account_number'] ?? '').toString().trim();
    final accountHolder = (bankInfo['account_holder'] ?? '').toString().trim();
    final hasBank = bankName.isNotEmpty && accountNumber.isNotEmpty;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final qty = int.tryParse(qtyCtrl.text.trim()) ?? 1;
            final safeQty = qty < 1 ? 1 : qty;
            final total = price * safeQty;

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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (imageUrl.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          imageUrl,
                          height: 160,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Rp ${_formatRupiah(price)}/${unit.isEmpty ? 'pcs' : unit}  •  Lokasi: $location  •  Stok: $stock ${unit.isEmpty ? 'pcs' : unit}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                      ),
                    ),
                    if (quality.isNotEmpty || distributionArea.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (quality.isNotEmpty) 'Kualitas: $quality',
                          if (distributionArea.isNotEmpty)
                            'Distribusi: $distributionArea',
                        ].join('  •  '),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(description, style: const TextStyle(fontSize: 13)),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: qtyCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setSheetState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Jumlah Beli (${unit.isEmpty ? 'pcs' : unit})',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: addressCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Alamat Pengiriman',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Nomor HP',
                        hintText: 'Contoh: 081234567890',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Catatan untuk penjual (opsional)',
                        border: OutlineInputBorder(),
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
                                const Text(
                                  'Rekening Tujuan Transfer Penjual',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.black54,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '$bankName • $accountNumber',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Salin no. rekening',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.copy, size: 18),
                                      onPressed: () {
                                        Clipboard.setData(
                                          ClipboardData(text: accountNumber),
                                        );
                                        setSheetState(() {
                                          sheetError = null;
                                        });
                                        ScaffoldMessenger.of(
                                          this.context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Nomor rekening disalin.',
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                                if (accountHolder.isNotEmpty)
                                  Text(
                                    'a.n. $accountHolder',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.black54,
                                    ),
                                  ),
                              ],
                            )
                          : const Text(
                              'Penjual belum mengisi nomor rekening (tetap bisa lanjut simulasi pembayaran).',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                    ),
                    if (sheetError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Text(
                          sheetError!,
                          style: const TextStyle(
                            color: Color(0xFFB91C1C),
                            fontSize: 12,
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
                          'Rp ${_formatRupiah(total)}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F4C81),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0F4C81),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: (isOrdering || stock <= 0)
                            ? null
                            : () async {
                                final parsedQty = int.tryParse(
                                  qtyCtrl.text.trim(),
                                );
                                if (parsedQty == null || parsedQty < 1) {
                                  setSheetState(
                                    () => sheetError = 'Jumlah minimal 1.',
                                  );
                                  return;
                                }
                                if (addressCtrl.text.trim().isEmpty) {
                                  setSheetState(
                                    () => sheetError =
                                        'Alamat pengiriman wajib diisi.',
                                  );
                                  return;
                                }
                                if (phoneCtrl.text.trim().isEmpty) {
                                  setSheetState(
                                    () => sheetError = 'Nomor HP wajib diisi.',
                                  );
                                  return;
                                }

                                setSheetState(() {
                                  isOrdering = true;
                                  sheetError = null;
                                });
                                try {
                                  await _repository.createDirectOrder(
                                    productId: productId,
                                    quantity: parsedQty,
                                    shippingAddress: addressCtrl.text.trim(),
                                    phone: phoneCtrl.text.trim(),
                                    notes: notesCtrl.text.trim(),
                                  );
                                  if (!mounted) return;
                                  if (sheetContext.mounted) {
                                    Navigator.pop(sheetContext);
                                  }
                                  await Navigator.push(
                                    this.context,
                                    MaterialPageRoute(
                                      builder: (_) => const PesananSayaScreen(),
                                    ),
                                  );
                                } catch (e) {
                                  if (!mounted) return;
                                  setSheetState(() {
                                    isOrdering = false;
                                    sheetError = 'Gagal membuat pesanan: $e';
                                  });
                                }
                              },
                        child: isOrdering
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(stock <= 0 ? 'Stok Habis' : 'Buat Pesanan'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    qtyCtrl.dispose();
    addressCtrl.dispose();
    phoneCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _kirimPermintaan() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    if (_namaProdukCtrl.text.trim().isEmpty || _jumlahCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama produk dan jumlah wajib diisi.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await _supabase.from('buyer_requests').insert({
        'buyer_id': user.id,
        'product_name': _namaProdukCtrl.text.trim(),
        'category': _kategoriCtrl.text.trim(),
        'quantity': int.tryParse(_jumlahCtrl.text.trim()) ?? 1,
        'location': _lokasiCtrl.text.trim(),
        'budget': num.tryParse(_anggaranCtrl.text.trim()) ?? 0,
        'status': 'OPEN',
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Permintaan dikirim! AI akan mencari penjual.'),
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim permintaan: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Produk & Permintaan'),
        backgroundColor: const Color(0xFF0F4C81),
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(text: 'Cari Produk'),
            Tab(text: 'Buat Permintaan'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: Cari Produk + Filter + Pesan Langsung
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Cari produk atau lokasi...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _searchCtrl.text.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() {});
                                  },
                                ),
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _maxBudgetCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Maks Rp',
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final cat = _categories[index];
                    return ChoiceChip(
                      label: Text(cat),
                      selected: _selectedCategory == cat,
                      onSelected: (_) =>
                          setState(() => _selectedCategory = cat),
                    );
                  },
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: FutureBuilder<List<Map<String, dynamic>>>(
                  future: _productsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Gagal memuat produk: ${snapshot.error}'),
                            const SizedBox(height: 8),
                            ElevatedButton(
                              onPressed: _refreshProducts,
                              child: const Text('Coba lagi'),
                            ),
                          ],
                        ),
                      );
                    }
                    final allItems = snapshot.data ?? [];
                    final items = _applyFilters(allItems);
                    if (items.isEmpty) {
                      return RefreshIndicator(
                        onRefresh: () async => _refreshProducts(),
                        child: ListView(
                          children: const [
                            SizedBox(height: 100),
                            Center(
                              child: Text(
                                'Produk tidak ditemukan. Coba ubah kata kunci atau filter.',
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    return RefreshIndicator(
                      onRefresh: () async => _refreshProducts(),
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final p = items[index];
                          final price = p['price'] is num
                              ? p['price'] as num
                              : num.tryParse('${p['price'] ?? 0}') ?? 0;
                          final stock = p['stock'] ?? 0;
                          final unit = (p['unit'] ?? 'pcs').toString().trim();
                          final unitLabel = unit.isEmpty ? 'pcs' : unit;
                          final category = (p['category'] ?? '').toString();
                          final imageUrl =
                              (p['image_url'] ?? p['photo_url'] ?? '')
                                  .toString()
                                  .trim();
                          final subtitleParts = [
                            'Lokasi: ${p['location'] ?? '-'}',
                            if (category.isNotEmpty) category,
                            'Stok: $stock $unitLabel',
                          ];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: ListTile(
                              onTap: () => _openOrderSheet(p),
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: imageUrl.isNotEmpty
                                    ? Image.network(
                                        imageUrl,
                                        width: 56,
                                        height: 56,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => Container(
                                          width: 56,
                                          height: 56,
                                          color: const Color(0xFFE2E8F0),
                                          child: const Icon(
                                            Icons.inventory_2_outlined,
                                            color: Colors.black45,
                                          ),
                                        ),
                                      )
                                    : Container(
                                        width: 56,
                                        height: 56,
                                        color: const Color(0xFFE2E8F0),
                                        child: const Icon(
                                          Icons.inventory_2_outlined,
                                          color: Colors.black45,
                                        ),
                                      ),
                              ),
                              title: Text(
                                p['name'] ?? 'Produk',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(subtitleParts.join(' • ')),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'Rp ${_formatRupiah(price)}/$unitLabel',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0F4C81),
                                    ),
                                  ),
                                  const Text(
                                    'Pesan ›',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),

          // Tab 2: Form Permintaan Pembeli
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _namaProdukCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Produk (contoh: Beras / Ikan)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _kategoriCtrl,
                decoration: const InputDecoration(
                  labelText: 'Kategori (Pertanian, Perikanan, UMKM, dll)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _jumlahCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Jumlah Kebutuhan',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _lokasiCtrl,
                decoration: const InputDecoration(
                  labelText: 'Lokasi / Wilayah (contoh: Bangka Tengah)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _anggaranCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Anggaran Maksimal (Rp)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F4C81),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _isSubmitting ? null : _kirimPermintaan,
                child: _isSubmitting
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Kirim Permintaan ke AI'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
