import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../repositories/pembeli_repository.dart';
import 'detail_produk_screen.dart';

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
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F7),
      appBar: AppBar(
        title: const Text('Produk & Permintaan'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF111827),
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          labelColor: const Color(0xFF111827),
          unselectedLabelColor: const Color(0xFF6B7280),
          indicatorColor: const Color(0xFF111827),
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
                                      color: Color(0xFF111827),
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
                  backgroundColor: const Color(0xFF111827),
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

