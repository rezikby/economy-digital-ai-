import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/penjual_models.dart';
import '../repositories/penjual_repository.dart';
import '../widgets/penjual_state_widgets.dart';

class KelolaProdukScreen extends StatefulWidget {
  const KelolaProdukScreen({super.key, this.repository});

  final PenjualRepository? repository;

  @override
  State<KelolaProdukScreen> createState() => _KelolaProdukScreenState();
}

enum _ProductFilter { all, active, inactive, lowStock }

class _KelolaProdukScreenState extends State<KelolaProdukScreen> {
  late final PenjualRepository _repository;
  final _searchController = TextEditingController();

  List<SellerProduct> _products = const [];
  bool _isLoading = true;
  bool _isMutating = false;
  String? _errorMessage;
  _ProductFilter _filter = _ProductFilter.all;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PenjualRepository();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final items = await _repository.fetchProducts();
      if (!mounted) return;
      setState(() {
        _products = items;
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
        _errorMessage = 'Terjadi kesalahan saat memuat produk.';
        _isLoading = false;
      });
    }
  }

  List<SellerProduct> get _filteredProducts {
    final query = _searchQuery.trim().toLowerCase();
    return _products.where((product) {
      final matchesFilter = switch (_filter) {
        _ProductFilter.all => true,
        _ProductFilter.active => product.isActive,
        _ProductFilter.inactive => !product.isActive,
        _ProductFilter.lowStock => product.stock <= 5,
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      return product.name.toLowerCase().contains(query) ||
          (product.category ?? '').toLowerCase().contains(query) ||
          (product.location ?? '').toLowerCase().contains(query);
    }).toList(growable: false);
  }

  Future<void> _openProductForm({SellerProduct? existing}) async {
    final result = await showDialog<_ProductFormResult>(
      context: context,
      builder: (_) => _ProductFormDialog(existing: existing),
    );
    if (result == null || !mounted) return;

    setState(() => _isMutating = true);
    try {
      // Unggah foto dulu (kalau penjual memilih foto baru)
      String? imageUrl;
      if (result.imageBytes != null) {
        imageUrl = await _repository.uploadProductImage(
          bytes: result.imageBytes!,
          fileName: result.imageName ?? 'foto.jpg',
          contentType: result.imageContentType ?? 'image/jpeg',
        );
      }

      if (existing == null) {
        await _repository.createProduct(
          name: result.name,
          description: result.description,
          price: result.price,
          stock: result.stock,
          category: result.category,
          location: result.location,
          unit: result.unit,
          minPrice: result.minPrice,
          quality: result.quality,
          distributionArea: result.distributionArea,
          imageUrl: imageUrl,
          isActive: result.isActive,
        );
        if (!mounted) return;
        showPenjualNotification(
          context,
          'Produk "${result.name}" berhasil ditambahkan.',
          type: PenjualNotificationType.success,
        );
      } else {
        await _repository.updateProduct(
          productId: existing.id,
          name: result.name,
          description: result.description,
          price: result.price,
          stock: result.stock,
          category: result.category,
          location: result.location,
          unit: result.unit,
          minPrice: result.minPrice,
          quality: result.quality,
          distributionArea: result.distributionArea,
          imageUrl: imageUrl,
          isActive: result.isActive,
        );
        if (!mounted) return;
        showPenjualNotification(
          context,
          'Produk "${result.name}" berhasil diperbarui.',
          type: PenjualNotificationType.success,
        );
      }
      await _loadProducts();
    } on PenjualApiException catch (error) {
      if (!mounted) return;
      showPenjualNotification(
        context,
        error.message,
        type: PenjualNotificationType.error,
      );
    } on FormatException catch (error) {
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

  Future<void> _toggleProductStatus(SellerProduct product, bool nextActive) async {
    setState(() => _isMutating = true);
    try {
      await _repository.updateProduct(
        productId: product.id,
        isActive: nextActive,
      );
      if (!mounted) return;
      showPenjualNotification(
        context,
        nextActive
            ? 'Produk "${product.name}" diaktifkan.'
            : 'Produk "${product.name}" dinonaktifkan.',
        type: PenjualNotificationType.info,
      );
      await _loadProducts();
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

  Future<void> _confirmDeleteProduct(SellerProduct product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus Produk'),
        content: Text(
          'Hapus "${product.name}" dari katalog toko? Tindakan ini tidak dapat dibatalkan.',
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
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isMutating = true);
    try {
      await _repository.deleteProduct(product.id);
      if (!mounted) return;
      showPenjualNotification(
        context,
        'Produk "${product.name}" berhasil dihapus.',
        type: PenjualNotificationType.success,
      );
      await _loadProducts();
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
    final lowStockCount = _products.where((p) => p.stock <= 5).length;

    return Scaffold(
      backgroundColor: penjualBgColor,
      appBar: AppBar(
        title: const Text(
          'Kelola Produk',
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
            tooltip: 'Muat ulang produk',
            onPressed: _isLoading || _isMutating ? null : _loadProducts,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: penjualPrimaryColor,
        foregroundColor: Colors.white,
        onPressed: _isMutating ? null : () => _openProductForm(),
        icon: const Icon(Icons.add),
        label: const Text('Tambah Produk'),
      ),
      body: Column(
        children: [
          if (_isMutating) const LinearProgressIndicator(minHeight: 3),
          Expanded(child: _buildBody(lowStockCount)),
        ],
      ),
    );
  }

  Widget _buildBody(int lowStockCount) {
    if (_isLoading) {
      return const PenjualLoadingState(message: 'Memuat katalog produk...');
    }
    if (_errorMessage != null) {
      return PenjualErrorState(
        message: _errorMessage!,
        onRetry: _loadProducts,
      );
    }
    if (_products.isEmpty) {
      return PenjualEmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'Belum Ada Produk',
        subtitle:
            'Tambahkan produk pertama Anda agar pembeli dapat menemukan dagangan toko Anda.',
        actionLabel: 'Tambah Produk',
        onAction: () => _openProductForm(),
      );
    }

    final filtered = _filteredProducts;

    return RefreshIndicator(
      onRefresh: _loadProducts,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (lowStockCount > 0) ...[
            PenjualAlertBanner(
              icon: Icons.warning_amber_rounded,
              message:
                  '$lowStockCount produk memiliki stok menipis atau habis (<= 5).',
              actionLabel: 'Lihat',
              onAction: () => setState(() => _filter = _ProductFilter.lowStock),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Cari nama produk, kategori, atau lokasi...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (value) => setState(() => _searchQuery = value),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChipItem(
                  label: 'Semua (${_products.length})',
                  selected: _filter == _ProductFilter.all,
                  onTap: () => setState(() => _filter = _ProductFilter.all),
                ),
                const SizedBox(width: 8),
                _FilterChipItem(
                  label:
                      'Aktif (${_products.where((p) => p.isActive).length})',
                  selected: _filter == _ProductFilter.active,
                  onTap: () => setState(() => _filter = _ProductFilter.active),
                ),
                const SizedBox(width: 8),
                _FilterChipItem(
                  label:
                      'Nonaktif (${_products.where((p) => !p.isActive).length})',
                  selected: _filter == _ProductFilter.inactive,
                  onTap: () =>
                      setState(() => _filter = _ProductFilter.inactive),
                ),
                const SizedBox(width: 8),
                _FilterChipItem(
                  label: 'Stok Menipis ($lowStockCount)',
                  selected: _filter == _ProductFilter.lowStock,
                  onTap: () =>
                      setState(() => _filter = _ProductFilter.lowStock),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (filtered.isEmpty)
            const PenjualEmptyState(
              icon: Icons.filter_alt_off_outlined,
              title: 'Produk Tidak Ditemukan',
              subtitle:
                  'Tidak ada produk yang cocok dengan filter atau kata kunci pencarian.',
            )
          else
            ...filtered.map(
              (product) => _ProductCard(
                product: product,
                onEdit: () => _openProductForm(existing: product),
                onDelete: () => _confirmDeleteProduct(product),
                onToggleActive: (value) =>
                    _toggleProductStatus(product, value),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterChipItem extends StatelessWidget {
  const _FilterChipItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: const Color(0xFFE8EDFD),
      labelStyle: TextStyle(
        color: selected ? penjualPrimaryColor : penjualInkColor,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleActive,
  });

  final SellerProduct product;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<bool> onToggleActive;

  @override
  Widget build(BuildContext context) {
    final isOutOfStock = product.stock == 0;
    final isLowStock = product.stock > 0 && product.stock <= 5;
    final imageUrl = product.imageUrl;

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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (imageUrl != null && imageUrl.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      imageUrl,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 64,
                        height: 64,
                        color: const Color(0xFFF1F5F9),
                        child: const Icon(
                          Icons.image_not_supported_outlined,
                          size: 24,
                          color: penjualMutedColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: penjualInkColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatRupiah(product.price),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: penjualPrimaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: product.isActive,
                  activeTrackColor: penjualPrimaryColor,
                  onChanged: onToggleActive,
                ),
              ],
            ),
            if (product.description != null &&
                product.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                product.description!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: penjualMutedColor, fontSize: 13),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _Badge(
                  label: isOutOfStock
                      ? 'Stok Habis'
                      : 'Stok: ${product.stock}',
                  bgColor: isOutOfStock
                      ? const Color(0xFFFEE2E2)
                      : isLowStock
                      ? const Color(0xFFFEF3C7)
                      : const Color(0xFFDCFCE7),
                  textColor: isOutOfStock
                      ? const Color(0xFFB91C1C)
                      : isLowStock
                      ? const Color(0xFFB45309)
                      : const Color(0xFF15803D),
                ),
                _Badge(
                  label: product.isActive ? 'Aktif' : 'Nonaktif',
                  bgColor: product.isActive
                      ? const Color(0xFFE8EDFD)
                      : const Color(0xFFF1F5F9),
                  textColor: product.isActive
                      ? penjualPrimaryColor
                      : penjualMutedColor,
                ),
                if (product.category != null && product.category!.isNotEmpty)
                  _Badge(
                    label: product.category!,
                    bgColor: const Color(0xFFF1F5F9),
                    textColor: penjualInkColor,
                  ),
                if (product.location != null && product.location!.isNotEmpty)
                  _Badge(
                    label: product.location!,
                    bgColor: const Color(0xFFF1F5F9),
                    textColor: penjualMutedColor,
                  ),
              ],
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFB91C1C),
                  ),
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Hapus'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.bgColor,
    required this.textColor,
  });

  final String label;
  final Color bgColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ProductFormResult {
  const _ProductFormResult({
    required this.name,
    required this.price,
    required this.stock,
    this.description,
    this.category,
    this.location,
    this.unit,
    this.minPrice,
    this.quality,
    this.distributionArea,
    this.imageBytes,
    this.imageName,
    this.imageContentType,
    required this.isActive,
  });

  final String name;
  final int price;
  final int stock;
  final String? description;
  final String? category;
  final String? location;
  final String? unit;
  final int? minPrice;
  final String? quality;
  final String? distributionArea;
  final Uint8List? imageBytes;
  final String? imageName;
  final String? imageContentType;
  final bool isActive;
}

class _ProductFormDialog extends StatefulWidget {
  const _ProductFormDialog({this.existing});

  final SellerProduct? existing;

  @override
  State<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<_ProductFormDialog> {
  static const _maxImageBytes = 2 * 1024 * 1024;

  static const _unitOptions = [
    'kg',
    'gram',
    'pcs',
    'ikat',
    'karung',
    'liter',
    'box',
    'lusin',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _minPriceCtrl;
  late final TextEditingController _stockCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _qualityCtrl;
  late final TextEditingController _distributionAreaCtrl;
  late final TextEditingController _descCtrl;
  late String _unit;
  late bool _isActive;

  Uint8List? _imageBytes;
  String? _imageName;
  String? _imageContentType;
  String? _imageError;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _priceCtrl = TextEditingController(
      text: existing != null ? '${existing.price}' : '',
    );
    _minPriceCtrl = TextEditingController(
      text: existing?.minPrice != null ? '${existing!.minPrice}' : '',
    );
    _stockCtrl = TextEditingController(
      text: existing != null ? '${existing.stock}' : '1',
    );
    _categoryCtrl = TextEditingController(text: existing?.category ?? '');
    _locationCtrl = TextEditingController(text: existing?.location ?? '');
    _qualityCtrl = TextEditingController(text: existing?.quality ?? '');
    _distributionAreaCtrl = TextEditingController(
      text: existing?.distributionArea ?? '',
    );
    _descCtrl = TextEditingController(text: existing?.description ?? '');
    final existingUnit = (existing?.unit ?? 'kg').trim().toLowerCase();
    _unit = _unitOptions.contains(existingUnit) ? existingUnit : 'kg';
    _isActive = existing?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _minPriceCtrl.dispose();
    _stockCtrl.dispose();
    _categoryCtrl.dispose();
    _locationCtrl.dispose();
    _qualityCtrl.dispose();
    _distributionAreaCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;

    final name = picked.name;
    final lower = name.toLowerCase();
    final String contentType;
    if (lower.endsWith('.png')) {
      contentType = 'image/png';
    } else if (lower.endsWith('.webp')) {
      contentType = 'image/webp';
    } else if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      contentType = 'image/jpeg';
    } else {
      if (!mounted) return;
      setState(() => _imageError = 'Format foto harus JPG, PNG, atau WEBP.');
      return;
    }

    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    if (bytes.length > _maxImageBytes) {
      setState(() => _imageError = 'Ukuran foto maksimal 2 MB.');
      return;
    }

    setState(() {
      _imageBytes = bytes;
      _imageName = name;
      _imageContentType = contentType;
      _imageError = null;
    });
  }

  Widget _buildImagePreview() {
    final existingUrl = widget.existing?.imageUrl;
    final Widget content;
    if (_imageBytes != null) {
      content = Image.memory(
        _imageBytes!,
        width: double.infinity,
        height: 150,
        fit: BoxFit.cover,
      );
    } else if (existingUrl != null && existingUrl.isNotEmpty) {
      content = Image.network(
        existingUrl,
        width: double.infinity,
        height: 150,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _imagePlaceholder(),
      );
    } else {
      content = _imagePlaceholder();
    }

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _pickImage,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: content,
      ),
    );
  }

  Widget _imagePlaceholder() {
    return Container(
      width: double.infinity,
      height: 150,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        border: Border.all(color: penjualBorderColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add_photo_alternate_outlined, size: 36, color: penjualMutedColor),
          SizedBox(height: 6),
          Text(
            'Tambah Foto Produk',
            style: TextStyle(color: penjualMutedColor, fontSize: 13),
          ),
          Text(
            'JPG, PNG, atau WEBP, maks 2 MB',
            style: TextStyle(color: penjualMutedColor, fontSize: 11),
          ),
        ],
      ),
    );
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _ProductFormResult(
        name: _nameCtrl.text.trim(),
        price: int.parse(_priceCtrl.text.trim()),
        minPrice: int.tryParse(_minPriceCtrl.text.trim()),
        stock: int.parse(_stockCtrl.text.trim()),
        unit: _unit,
        category: _categoryCtrl.text.trim(),
        location: _locationCtrl.text.trim(),
        quality: _qualityCtrl.text.trim(),
        distributionArea: _distributionAreaCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        imageBytes: _imageBytes,
        imageName: _imageName,
        imageContentType: _imageContentType,
        isActive: _isActive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit Produk' : 'Tambah Produk'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildImagePreview(),
                if (_imageError != null) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _imageError!,
                      style: const TextStyle(
                        color: Color(0xFFB91C1C),
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Produk',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    if ((v ?? '').trim().length < 2) {
                      return 'Nama produk minimal 2 karakter.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Harga Jual (Rp)',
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
                        controller: _minPriceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Harga Minimum (Rp)',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final raw = (v ?? '').trim();
                          if (raw.isEmpty) return null;
                          final parsed = int.tryParse(raw);
                          if (parsed == null || parsed <= 0) {
                            return 'Harus > 0.';
                          }
                          final sell = int.tryParse(_priceCtrl.text.trim());
                          if (sell != null && parsed > sell) {
                            return '≤ Harga jual.';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _stockCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Jumlah Stok',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final parsed = int.tryParse((v ?? '').trim());
                          if (parsed == null || parsed < 0) {
                            return 'Stok minimal 0.';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _unit,
                        decoration: const InputDecoration(
                          labelText: 'Satuan',
                          border: OutlineInputBorder(),
                        ),
                        items: _unitOptions
                            .map(
                              (u) => DropdownMenuItem(value: u, child: Text(u)),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _unit = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _categoryCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Kategori (Pertanian, Perikanan, UMKM, dll)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _qualityCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Kualitas / Kondisi (contoh: Segar, Grade A)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _locationCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Lokasi Produk / Toko',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _distributionAreaCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Wilayah Distribusi (contoh: Bangka Belitung)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Deskripsi Produk (opsional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tampilkan di katalog (Aktif)'),
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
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
          onPressed: _submit,
          child: Text(isEdit ? 'Simpan' : 'Tambah'),
        ),
      ],
    );
  }
}