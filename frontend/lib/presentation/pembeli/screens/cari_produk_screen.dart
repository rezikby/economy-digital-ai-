import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/saved_location_loader.dart';
import '../../shared/use_current_location_button.dart';
import '../repositories/pembeli_repository.dart';
import 'detail_produk_screen.dart';
import 'pesanan_saya_screen.dart';

class CariProdukScreen extends StatefulWidget {
  final int initialTab;
  final PembeliRepository? repository;
  final Future<List<Map<String, dynamic>>> Function()? productsLoader;

  const CariProdukScreen({
    super.key,
    this.initialTab = 0,
    this.repository,
    this.productsLoader,
  });

  @override
  State<CariProdukScreen> createState() => _CariProdukScreenState();
}

class _CariProdukScreenState extends State<CariProdukScreen>
    with SingleTickerProviderStateMixin {
  late final PembeliRepository _repository;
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
    _repository = widget.repository ?? PembeliRepository();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    _productsFuture = _loadProducts();
    _prefillDefaultLocation();
  }

  Future<void> _prefillDefaultLocation() async {
    final saved = await loadSavedProfileLocation();
    if (!mounted) return;
    if (saved.address.isNotEmpty && _lokasiCtrl.text.trim().isEmpty) {
      _lokasiCtrl.text = saved.address;
    }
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
    if (widget.productsLoader != null) {
      return widget.productsLoader!();
    }
    final client = Supabase.instance.client;
    final rows = await client
        .from('products')
        .select()
        .order('created_at', ascending: false);
    final items = List<Map<String, dynamic>>.from(rows);

    try {
      final bizRows = await client
          .from('businesses')
          .select('id, owner_id, name');
      final byId = <String, String>{};
      final byOwner = <String, String>{};
      for (final b in bizRows) {
        final name = (b['name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final id = b['id']?.toString() ?? '';
        final owner = b['owner_id']?.toString() ?? '';
        if (id.isNotEmpty) byId[id] = name;
        if (owner.isNotEmpty) byOwner[owner] = name;
      }
      for (final item in items) {
        final bid = item['business_id']?.toString() ?? '';
        final sid = item['seller_id']?.toString() ?? '';
        final store = byId[bid] ?? byOwner[sid] ?? '';
        if (store.isNotEmpty) {
          item['_store_name'] = store;
        }
      }
    } catch (_) {
      // Tetap tampilkan produk meski nama toko gagal dimuat
    }
    return items;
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
        ? rawDist
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .join(', ')
        : (rawDist ?? '').toString().trim();
    final description = (product['description'] ?? '').toString();
    final imageUrl = (product['image_url'] ?? product['photo_url'] ?? '')
        .toString()
        .trim();
    final price = product['price'] is num
        ? (product['price'] as num).toInt()
        : int.tryParse('${product['price'] ?? 0}') ?? 0;
    final stock = product['stock'] is num
        ? (product['stock'] as num).toInt()
        : int.tryParse('${product['stock'] ?? 0}') ?? 0;

    Map<String, dynamic> bankInfo = const {};
    if (sellerId.isNotEmpty) {
      try {
        bankInfo = await _repository.fetchSellerBankAccount(sellerId);
      } catch (_) {
        // Abaikan jika gagal memuat rekening penjual
      }
    }
    if (!mounted) return;

    final orderCreated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _DirectOrderSheet(
        productId: productId,
        name: name,
        storeName: (product['_store_name'] ?? '').toString().trim(),
        location: location,
        unit: unit,
        quality: quality,
        distributionArea: distributionArea,
        description: description,
        imageUrl: imageUrl,
        price: price,
        stock: stock,
        bankInfo: bankInfo,
        repository: _repository,
        formatRupiah: _formatRupiah,
      ),
    );

    if (orderCreated == true && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PesananSayaScreen(repository: _repository),
        ),
      );
    }
  }

  Future<void> _kirimPermintaan() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    if (_namaProdukCtrl.text.trim().isEmpty || _jumlahCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama produk dan jumlah wajib diisi.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await supabase.from('buyer_requests').insert({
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
    const bg = Color(0xFFF4F7FC);
    const slate = Color(0xFF1E293B);
    const discordBlue = Color(0xFF2563EB);
    const discordSoft = Color(0xFFEFF6FF);
    const discordBorder = Color(0xFFBFDBFE);
    const muted = Color(0xFF64748B);
    const border = Color(0xFFE5E7EB);

    InputDecoration modernInput({
      required String label,
      required String hint,
      required IconData icon,
    }) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: muted, fontSize: 13.5),
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
        prefixIcon: Icon(icon, color: muted, size: 20),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: discordBlue, width: 1.5),
        ),
      );
    }

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: const Text(
          'Produk & Permintaan',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        backgroundColor: Colors.white,
        foregroundColor: slate,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB))),
            ),
            child: TabBar(
              controller: _tabController,
              labelColor: discordBlue,
              unselectedLabelColor: muted,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 13.5,
              ),
              indicatorColor: discordBlue,
              indicatorWeight: 2.5,
              tabs: const [
                Tab(text: 'Cari Produk'),
                Tab(text: 'Buat Permintaan'),
              ],
            ),
          ),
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
                          hintStyle: const TextStyle(color: muted, fontSize: 13.5),
                          prefixIcon: const Icon(Icons.search_rounded, color: muted),
                          suffixIcon: _searchCtrl.text.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.clear_rounded, color: muted),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() {});
                                  },
                                ),
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: discordBlue,
                              width: 1.4,
                            ),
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
                          hintStyle: const TextStyle(color: muted, fontSize: 13.5),
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: discordBlue,
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: UseCurrentLocationButton(
                    compact: true,
                    onLocationPicked: (loc) {
                      setState(() {
                        _searchCtrl.text = loc.shortLocation;
                      });
                    },
                  ),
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
                    final selected = _selectedCategory == cat;
                    return ChoiceChip(
                      label: Text(
                        cat,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected ? discordBlue : slate,
                        ),
                      ),
                      selected: selected,
                      backgroundColor: Colors.white,
                      selectedColor: discordSoft,
                      checkmarkColor: discordBlue,
                      side: BorderSide(
                        color: selected ? discordBorder : border,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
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
                          final storeName = (p['_store_name'] ?? '')
                              .toString()
                              .trim();
                          final subtitleParts = [
                            if (storeName.isNotEmpty) 'Toko: $storeName',
                            'Lokasi: ${p['location'] ?? '-'}',
                            if (category.isNotEmpty) category,
                            'Stok: $stock $unitLabel',
                          ];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: ListTile(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DetailProdukScreen(
                                    product: p,
                                    repository: _repository,
                                  ),
                                ),
                              ),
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
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
            children: [
              // Card Info Permintaan (bersih tanpa gambar)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFEEF2F6)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: discordSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.shopping_basket_outlined,
                        color: discordBlue,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cari Produk Sesuai Kebutuhanmu',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: slate,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Tulis spesifikasi produk, penjual lokal akan langsung mengirim penawaran terbaik.',
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Card Form Permintaan
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFEEF2F6)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0A0F172A),
                      blurRadius: 16,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Detail Permintaan',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: slate,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Lengkapi data produk yang ingin kamu cari.',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _namaProdukCtrl,
                      decoration: modernInput(
                        label: 'Nama Produk',
                        hint: 'Contoh: Beras organik, Ikan tenggiri, Cabe merah',
                        icon: Icons.shopping_bag_outlined,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _kategoriCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: modernInput(
                        label: 'Kategori',
                        hint: 'Pilih chip di bawah atau ketik kategori',
                        icon: Icons.grid_view_rounded,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _categories
                          .where((c) => c != 'Semua')
                          .map((cat) {
                            final isPicked =
                                _kategoriCtrl.text.trim().toLowerCase() ==
                                cat.toLowerCase();
                            return ChoiceChip(
                              label: Text(
                                cat,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isPicked ? discordBlue : slate,
                                ),
                              ),
                              selected: isPicked,
                              backgroundColor: const Color(0xFFF8FAFC),
                              selectedColor: discordSoft,
                              checkmarkColor: discordBlue,
                              side: BorderSide(
                                color: isPicked ? discordBorder : border,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              onSelected: (_) {
                                setState(() => _kategoriCtrl.text = cat);
                              },
                            );
                          })
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _jumlahCtrl,
                            keyboardType: TextInputType.number,
                            decoration: modernInput(
                              label: 'Jumlah',
                              hint: 'Contoh: 10',
                              icon: Icons.inventory_2_outlined,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _anggaranCtrl,
                            keyboardType: TextInputType.number,
                            decoration: modernInput(
                              label: 'Anggaran (Rp)',
                              hint: 'Contoh: 150000',
                              icon: Icons.payments_outlined,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _lokasiCtrl,
                      decoration: modernInput(
                        label: 'Lokasi / Wilayah',
                        hint: 'Contoh: Bangka Tengah, Pangkalpinang',
                        icon: Icons.location_on_outlined,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: UseCurrentLocationButton(
                        compact: true,
                        onLocationPicked: (loc) {
                          setState(() {
                            _lokasiCtrl.text = loc.address;
                          });
                        },
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 50,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: discordBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _isSubmitting ? null : _kirimPermintaan,
                        icon: _isSubmitting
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
                          _isSubmitting
                              ? 'Mengirim Permintaan...'
                              : 'Kirim Permintaan',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DirectOrderSheet extends StatefulWidget {
  const _DirectOrderSheet({
    required this.productId,
    required this.name,
    this.storeName = '',
    required this.location,
    required this.unit,
    required this.quality,
    required this.distributionArea,
    required this.description,
    required this.imageUrl,
    required this.price,
    required this.stock,
    required this.bankInfo,
    required this.repository,
    required this.formatRupiah,
  });

  final String productId;
  final String name;
  final String storeName;
  final String location;
  final String unit;
  final String quality;
  final String distributionArea;
  final String description;
  final String imageUrl;
  final int price;
  final int stock;
  final Map<String, dynamic> bankInfo;
  final PembeliRepository repository;
  final String Function(num amount) formatRupiah;

  @override
  State<_DirectOrderSheet> createState() => _DirectOrderSheetState();
}

class _DirectOrderSheetState extends State<_DirectOrderSheet> {
  final _qtyCtrl = TextEditingController(text: '1');
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  double? _shippingLatitude;
  double? _shippingLongitude;
  DateTime? _shippingLocationUpdatedAt;
  bool _isOrdering = false;
  String? _sheetError;

  @override
  void initState() {
    super.initState();
    _prefillSavedLocation();
  }

  Future<void> _prefillSavedLocation() async {
    final saved = await loadSavedProfileLocation();
    if (!mounted) return;
    setState(() {
      if (_addressCtrl.text.trim().isEmpty && saved.address.isNotEmpty) {
        _addressCtrl.text = saved.address;
      }
      if (_phoneCtrl.text.trim().isEmpty && saved.phone.isNotEmpty) {
        _phoneCtrl.text = saved.phone;
      }
      _shippingLatitude ??= saved.latitude;
      _shippingLongitude ??= saved.longitude;
      _shippingLocationUpdatedAt ??= saved.updatedAt;
    });
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitOrder() async {
    final parsedQty = int.tryParse(_qtyCtrl.text.trim());
    if (parsedQty == null || parsedQty < 1) {
      setState(() => _sheetError = 'Jumlah minimal 1.');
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
        shippingLatitude: _shippingLatitude,
        shippingLongitude: _shippingLongitude,
        shippingLocationUpdatedAt: _shippingLocationUpdatedAt,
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
    final unitLabel = widget.unit.isEmpty ? 'pcs' : widget.unit;
    final bankName = (widget.bankInfo['bank_name'] ?? '').toString().trim();
    final accountNumber =
        (widget.bankInfo['account_number'] ?? '').toString().trim();
    final accountHolder =
        (widget.bankInfo['account_holder'] ?? '').toString().trim();
    final hasBank = bankName.isNotEmpty && accountNumber.isNotEmpty;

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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.imageUrl.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  widget.imageUrl,
                  height: 160,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              widget.name,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (widget.storeName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.storefront_outlined,
                    size: 15,
                    color: Color(0xFF0F4C81),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    widget.storeName,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0F4C81),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 4),
            Text(
              'Rp ${widget.formatRupiah(widget.price)}/$unitLabel  •  Lokasi: ${widget.location}  •  Stok: ${widget.stock} $unitLabel',
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
            if (widget.quality.isNotEmpty ||
                widget.distributionArea.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                [
                  if (widget.quality.isNotEmpty) 'Kualitas: ${widget.quality}',
                  if (widget.distributionArea.isNotEmpty)
                    'Distribusi: ${widget.distributionArea}',
                ].join('  •  '),
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
            if (widget.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(widget.description, style: const TextStyle(fontSize: 13)),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _qtyCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Jumlah Beli ($unitLabel)',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _addressCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alamat Pengiriman',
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
                      _shippingLatitude = loc.latitude;
                      _shippingLongitude = loc.longitude;
                      _shippingLocationUpdatedAt = loc.updatedAt;
                      _sheetError = null;
                    });
                  },
                  onError: (err) {
                    setState(() => _sheetError = err.message);
                  },
                ),
                if (_shippingLatitude != null &&
                    _shippingLongitude != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_shippingLatitude!.toStringAsFixed(4)}, ${_shippingLongitude!.toStringAsFixed(4)}',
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
                labelText: 'Nomor HP',
                hintText: 'Contoh: 081234567890',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesCtrl,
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
                          style: TextStyle(fontSize: 12, color: Colors.black54),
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
                                setState(() {
                                  _sheetError = null;
                                });
                                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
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
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
            ),
            if (_sheetError != null) ...[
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
                  _sheetError!,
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
                  'Rp ${widget.formatRupiah(total)}',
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
                onPressed: (_isOrdering || widget.stock <= 0)
                    ? null
                    : _submitOrder,
                child: _isOrdering
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(widget.stock <= 0 ? 'Stok Habis' : 'Buat Pesanan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
