import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/local_notification_service.dart';
import '../../../core/utils/saved_location_loader.dart';
import '../../shared/ai_chat_sheet.dart';
import '../../shared/complaint_widgets.dart';
import '../../shared/customer_service_screen.dart';
import '../../shared/direct_chat_screen.dart';
import '../../shared/notification_bell_button.dart';
import '../../shared/user_profile_view.dart';
import '../repositories/pembeli_repository.dart';
import 'ajukan_penjual_screen.dart';
import 'cari_produk_screen.dart';
import 'detail_produk_screen.dart';
import 'komplain_pembeli_screen.dart';
import 'penawaran_masuk_screen.dart';
import 'pesanan_saya_screen.dart';

class DashboardPembeliScreen extends StatefulWidget {
  const DashboardPembeliScreen({super.key});

  @override
  State<DashboardPembeliScreen> createState() => _DashboardPembeliScreenState();
}

class _DashboardPembeliScreenState extends State<DashboardPembeliScreen> {
  final _supabase = Supabase.instance.client;
  final _pembeliRepo = PembeliRepository();
  late Future<Map<String, dynamic>?> _profileFuture;
  late Future<List<Map<String, dynamic>>> _productsFuture;
  bool _isLoggingOut = false;
  int _selectedTab = 0;
  String _selectedCategory = 'Semua';
  int _pendingOffersCount = 0;

  static const _categories = [
    'Semua',
    'Pertanian',
    'Perikanan',
    'UMKM',
    'Kerajinan',
    'Perdagangan',
  ];

  static const _bg = Color(0xFFF4F7FC);
  static const _primary = Color(0xFF2563EB);
  static const _emerald = Color(0xFF16A34A);
  static const _emeraldSoft = Color(0xFFDCFCE7);
  static const _slate = Color(0xFF1E293B);
  static const _navy = Color(0xFF0F2D6B);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE5E7EB);

  @override
  void initState() {
    super.initState();
    _profileFuture = _loadProfile();
    _productsFuture = _loadLatestProducts();
    _loadPendingOffersCount();
    LocalNotificationService.instance.start();
  }

  Future<void> _loadPendingOffersCount() async {
    try {
      final offers = await _pembeliRepo.fetchOffers(status: 'PENDING');
      if (!mounted) return;
      final now = DateTime.now();
      final activeCount = offers
          .where((o) => o.isPending && !o.isExpiredAt(now))
          .length;
      setState(() => _pendingOffersCount = activeCount);
    } catch (_) {
      // Abaikan jika gagal memuat badge penawaran
    }
  }

  Future<Map<String, dynamic>?> _loadProfile() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return null;
    return _supabase.from('profiles').select().eq('id', user.id).maybeSingle();
  }

  Future<List<Map<String, dynamic>>> _loadLatestProducts() async {
    try {
      final rows = await _supabase
          .from('products')
          .select()
          .order('created_at', ascending: false)
          .limit(8);

      final list = (rows as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      try {
        final bizRows = await _supabase
            .from('businesses')
            .select('id, owner_id, name, address');
        final byId = <String, Map<String, dynamic>>{};
        final byOwner = <String, Map<String, dynamic>>{};
        for (final b in (bizRows as List)) {
          final bm = Map<String, dynamic>.from(b as Map);
          final id = bm['id']?.toString() ?? '';
          final oid = bm['owner_id']?.toString() ?? '';
          if (id.isNotEmpty) byId[id] = bm;
          if (oid.isNotEmpty) byOwner[oid] = bm;
        }
        for (final p in list) {
          final biz =
              byId[p['business_id']?.toString() ?? ''] ??
              byOwner[p['seller_id']?.toString() ?? ''];
          if (biz != null) {
            p['_store_name'] = biz['name'];
            p['_store_address'] = biz['address'];
          }
        }
      } catch (_) {}

      return list;
    } catch (_) {
      return const [];
    }
  }

  void _refreshProfile() {
    setState(() {
      _profileFuture = _loadProfile();
      _productsFuture = _loadLatestProducts();
    });
    _loadPendingOffersCount();
  }

  String _formatRupiah(dynamic rawPrice) {
    final numVal = rawPrice is num
        ? rawPrice.round()
        : (double.tryParse(rawPrice?.toString() ?? '')?.round() ?? 0);
    final digits = numVal.abs().toString();
    final buf = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      final posFromRight = digits.length - i;
      buf.write(digits[i]);
      if (posFromRight > 1 && posFromRight % 3 == 1) {
        buf.write('.');
      }
    }
    return 'Rp ${numVal < 0 ? '-' : ''}${buf.toString()}';
  }

  Future<void> _logout() async {
    if (_isLoggingOut) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar Akun'),
        content: const Text('Apakah Anda yakin ingin keluar dari akun ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isLoggingOut = true);
    try {
      LocalNotificationService.instance.reset();
      await _supabase.auth.signOut();
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal keluar: $e')),
      );
    } finally {
      if (mounted) setState(() => _isLoggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final showOuterChrome = _selectedTab == 0 || _selectedTab == 3;
    final isHome = _selectedTab == 0;

    return Scaffold(
      backgroundColor: _bg,
      appBar: showOuterChrome
          ? AppBar(
              titleSpacing: 12,
              title: isHome
                  ? Image.asset(
                      'assets/images/logo_nusaniaga.png',
                      height: 36,
                      fit: BoxFit.contain,
                    )
                  : const Text(
                      'Profil Saya',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
              backgroundColor: Colors.white,
              foregroundColor: _slate,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(1),
                child: Divider(height: 1, color: Color(0xFFF1F5F9)),
              ),
              actions: [
                const Padding(
                  padding: EdgeInsets.only(right: 2),
                  child: Tooltip(
                    message: 'Indonesia',
                    child: _IndonesiaFlagBadge(),
                  ),
                ),
                const DirectChatIconButton(iconColor: _slate),
                NotificationBellButton(
                  iconColor: _slate,
                  onOpenComplaint: (complaintId) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ComplaintThreadScreen(
                          complaintId: complaintId,
                          role: 'pembeli',
                          accentColor: _primary,
                        ),
                      ),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Muat ulang',
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: _refreshProfile,
                ),
                IconButton(
                  tooltip: 'Keluar',
                  icon: _isLoggingOut
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _slate,
                          ),
                        )
                      : const Icon(Icons.logout_rounded),
                  onPressed: _isLoggingOut ? null : _logout,
                ),
              ],
            )
          : null,
      floatingActionButton: _selectedTab == 0
          ? FloatingActionButton.extended(
              backgroundColor: _primary,
              foregroundColor: Colors.white,
              elevation: 4,
              extendedPadding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              icon: const Icon(Icons.forum_rounded, size: 19),
              label: const Text(
                'Tanya AI',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              onPressed: () => showAiAssistantBottomSheet(
                context,
                subtitle: 'Asisten Pembeli Nusaniaga',
                welcomeMessage:
                    'Halo! Saya bisa membantu mencarikan produk lokal sesuai lokasi/anggaran, '
                    'atau mengecek status pesanan dan permintaanmu.',
                quickPrompts: const [
                  'Produk apa saja yang tersedia?',
                  'Cek status pesanan saya',
                  'Cari ikan segar',
                ],
                headerColor: _primary,
              ),
            )
          : null,
      body: _buildTabBody(),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
        ),
        child: NavigationBar(
          selectedIndex: _selectedTab,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          indicatorColor: _emeraldSoft,
          onDestinationSelected: (idx) => setState(() => _selectedTab = idx),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined, color: Color(0xFF475569)),
              selectedIcon: Icon(Icons.home_rounded, color: _emerald),
              label: 'Beranda',
            ),
            NavigationDestination(
              icon: Icon(Icons.storefront_outlined, color: Color(0xFF475569)),
              selectedIcon: Icon(Icons.storefront_rounded, color: _emerald),
              label: 'Produk',
            ),
            NavigationDestination(
              icon: Icon(Icons.shopping_bag_outlined, color: Color(0xFF475569)),
              selectedIcon: Icon(Icons.shopping_bag_rounded, color: _emerald),
              label: 'Pesanan',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded, color: Color(0xFF475569)),
              selectedIcon: Icon(Icons.person_rounded, color: _emerald),
              label: 'Profil',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabBody() {
    if (_selectedTab == 1) {
      return const CariProdukScreen();
    }
    if (_selectedTab == 2) {
      return const PesananSayaScreen();
    }

    return FutureBuilder<Map<String, dynamic>?>(
      future: _profileFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final profile = snapshot.data;
        final fullName = (profile?['full_name'] ?? 'Pembeli').toString();
        final email =
            (profile?['email'] ?? _supabase.auth.currentUser?.email ?? '')
                .toString();
        final phone = profile?['phone']?.toString();
        final accountStatus = (profile?['account_status'] ?? 'ACTIVE').toString();
        final isSeller = profile?['is_seller'] == true;

        if (_selectedTab == 3) {
          final savedLocation = savedLocationFromMaps(
            profile: profile,
            metadata: _supabase.auth.currentUser?.userMetadata,
          );
          return UserProfileView(
            userId: _supabase.auth.currentUser?.id,
            roleLabel: isSeller ? 'Pembeli • Penjual' : 'Pembeli',
            displayName: fullName,
            email: email,
            avatarUrl: profile?['avatar_url']?.toString(),
            phone: phone,
            defaultAddress: savedLocation.address,
            latitude: savedLocation.latitude,
            longitude: savedLocation.longitude,
            locationUpdatedAt: savedLocation.updatedAt,
            showDefaultAddress: true,
            accountStatus: accountStatus,
            accentColor: _primary,
            onProfileUpdated: _refreshProfile,
            onLogout: _logout,
            extraActions: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: Color(0xFFEFF6FF),
                      child: Icon(Icons.headset_mic_outlined, color: _primary),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Customer Service (CS)',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _navy,
                            ),
                          ),
                          Text(
                            'Ajukan pertanyaan atau kendala langsung ke Admin.',
                            style: TextStyle(fontSize: 12, color: _muted),
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: _primary),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              const CustomerServiceScreen(isAdmin: false),
                        ),
                      ),
                      child: const Text('Buka'),
                    ),
                  ],
                ),
              ),
              if (!isSeller) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: Color(0xFFEFF6FF),
                        child: Icon(Icons.storefront_outlined, color: _primary),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mulai Berjualan',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _navy,
                              ),
                            ),
                            Text(
                              'Aktifkan mode penjual untuk buka toko lokal.',
                              style: TextStyle(fontSize: 12, color: _muted),
                            ),
                          ],
                        ),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: _primary),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AjukanPenjualScreen(),
                          ),
                        ),
                        child: const Text('Ajukan'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        }

        final avatarUrl = (profile?['avatar_url'] ?? '').toString().trim();
        final savedLocation = savedLocationFromMaps(
          profile: profile,
          metadata: _supabase.auth.currentUser?.userMetadata,
        );
        final shortLocation = savedLocation.address.trim();

        return RefreshIndicator(
          onRefresh: () async => _refreshProfile(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              // Sapaan Nama User (Pembeli)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      padding: const EdgeInsets.all(1),
                      decoration: const BoxDecoration(
                        color: Color(0xFFD1D5DB),
                        shape: BoxShape.circle,
                      ),
                      child: ClipOval(
                        child: SizedBox.expand(
                          child: ColoredBox(
                            color: const Color(0xFFE5E7EB),
                            child: avatarUrl.isNotEmpty
                                ? Image.network(
                                    avatarUrl,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                    errorBuilder: (_, _, _) => const Center(
                                      child: Icon(
                                        Icons.person_rounded,
                                        color: Color(0xFF6B7280),
                                        size: 22,
                                      ),
                                    ),
                                  )
                                : const Center(
                                    child: Icon(
                                      Icons.person_rounded,
                                      color: Color(0xFF6B7280),
                                      size: 22,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Halo, $fullName',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: _slate,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (shortLocation.isNotEmpty)
                            Row(
                              children: [
                                const Icon(
                                  Icons.location_on_rounded,
                                  size: 12.5,
                                  color: _emerald,
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    shortLocation,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: _muted,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            )
                          else
                            const Text(
                              'Belanja produk lokal langsung dari sumbernya',
                              style: TextStyle(fontSize: 11.5, color: _muted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _emerald,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'Pembeli',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Search Bar
              InkWell(
                onTap: () => setState(() => _selectedTab = 1),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.search_rounded, color: _muted, size: 22),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Cari hasil panen, ikan segar, atau UMKM...',
                          style: TextStyle(color: _muted, fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // Banner Foto Real Perdagangan Lokal ala Shopee
              _LocalTradeBannerCarousel(
                accentColor: _primary,
                slides: [
                  _BannerSlideData(
                    imagePath: 'assets/images/banner_pasar_lokal.jpg',
                    badge: 'Pasar Lokal Nusantara',
                    title: 'Hasil Panen & Produk Segar Langsung dari Daerah',
                    subtitle: 'Belanja langsung dari petani, nelayan, dan pedagang lokal.',
                    onTap: () => setState(() => _selectedTab = 1),
                  ),
                  _BannerSlideData(
                    imagePath: 'assets/images/banner_umkm.jpg',
                    badge: 'Grosir & Eceran UMKM',
                    title: 'Cari Kebutuhan Bahan Pokok Harga Bersahabat',
                    subtitle: 'Buat permintaan khusus dan dapatkan penawaran terbaik.',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CariProdukScreen(initialTab: 1),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // 4 Horizontal Quick Menu Card
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFEEF2F6)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _QuickActionTile(
                      icon: Icons.storefront_rounded,
                      label: 'Katalog',
                      onTap: () => setState(() => _selectedTab = 1),
                    ),
                    _QuickActionTile(
                      icon: Icons.description_rounded,
                      label: 'Request AI',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const CariProdukScreen(initialTab: 1),
                        ),
                      ),
                    ),
                    _QuickActionTile(
                      icon: Icons.local_offer_rounded,
                      label: 'Penawaran',
                      badgeCount: _pendingOffersCount,
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const PenawaranMasukScreen(),
                          ),
                        );
                        _loadPendingOffersCount();
                      },
                    ),
                    _QuickActionTile(
                      icon: Icons.live_help_rounded,
                      label: 'Komplain',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const KomplainPembeliScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!isSeller) ...[
                const SizedBox(height: 14),
                // CTA Banner Buka Toko
                Container(
                  padding: const EdgeInsets.all(14),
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
                          color: _emerald,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.store_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Punya hasil panen atau produk UMKM?',
                              style: TextStyle(
                                color: _slate,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Aktifkan mode penjual untuk mulai berjualan.',
                              style: TextStyle(
                                color: _muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 38),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AjukanPenjualScreen(),
                          ),
                        ),
                        child: const Text(
                          'Buka Toko',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              // Section Header Produk Lokal Terbaru
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Produk Lokal Terbaru',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _slate,
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _selectedTab = 1),
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Text(
                        'Lihat Semua',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Filter Kategori Cepat
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final cat = _categories[index];
                    final selected = _selectedCategory == cat;
                    return InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() => _selectedCategory = cat),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: selected ? _emerald : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: selected ? _emerald : _border,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          cat,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? Colors.white
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              // 2-Column Product Grid
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _productsFuture,
                builder: (context, prodSnap) {
                  if (prodSnap.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final allProducts = prodSnap.data ?? const [];
                  final products = _selectedCategory == 'Semua'
                      ? allProducts
                      : allProducts.where((p) {
                          final cat = (p['category'] ?? '')
                              .toString()
                              .toLowerCase();
                          return cat.contains(_selectedCategory.toLowerCase());
                        }).toList();
                  if (products.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _border),
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.inventory_2_outlined,
                            color: _muted,
                            size: 36,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _selectedCategory == 'Semua'
                                ? 'Belum ada produk lokal tersedia.'
                                : 'Belum ada produk di kategori $_selectedCategory.',
                            style: const TextStyle(color: _muted, fontSize: 13),
                          ),
                        ],
                      ),
                    );
                  }
                  return GridView.builder(
                    itemCount: products.length,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.72,
                        ),
                    itemBuilder: (context, index) {
                      final p = products[index];
                      final name = (p['name'] ?? 'Produk').toString();
                      final unit = (p['unit'] ?? 'kg').toString();
                      final priceText =
                          '${_formatRupiah(p['price'])}/$unit';
                      final location =
                          (p['location'] ??
                                  p['_store_address'] ??
                                  p['_store_name'] ??
                                  'Lokal')
                              .toString()
                              .trim();
                      final imageUrl = (p['image_url'] ?? '').toString().trim();

                      return _ProductGridCard(
                        name: name,
                        priceText: priceText,
                        location: location.isEmpty ? 'Lokal' : location,
                        imageUrl: imageUrl,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DetailProdukScreen(
                              product: p,
                              repository: _pembeliRepo,
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badgeCount;

  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: const Color(0xFF1E293B), size: 22),
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -5,
                      top: -5,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 18,
                          minHeight: 18,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDC2626),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF374151),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductGridCard extends StatelessWidget {
  final String name;
  final String priceText;
  final String location;
  final String imageUrl;
  final VoidCallback onTap;

  const _ProductGridCard({
    required this.name,
    required this.priceText,
    required this.location,
    required this.imageUrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFEEF2F6)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                color: const Color(0xFFF1F5F9),
                child: imageUrl.isNotEmpty
                    ? Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Center(
                          child: Icon(
                            Icons.image_not_supported_outlined,
                            color: Color(0xFF94A3B8),
                            size: 32,
                          ),
                        ),
                      )
                    : const Center(
                        child: Icon(
                          Icons.storefront_outlined,
                          color: Color(0xFF94A3B8),
                          size: 32,
                        ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1E293B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    priceText,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF16A34A),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        size: 13,
                        color: Color(0xFF64748B),
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          location,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BannerSlideData {
  const _BannerSlideData({
    required this.imagePath,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String imagePath;
  final String badge;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

class _LocalTradeBannerCarousel extends StatefulWidget {
  const _LocalTradeBannerCarousel({
    required this.slides,
    required this.accentColor,
  });

  final List<_BannerSlideData> slides;
  final Color accentColor;

  @override
  State<_LocalTradeBannerCarousel> createState() =>
      _LocalTradeBannerCarouselState();
}

class _LocalTradeBannerCarouselState extends State<_LocalTradeBannerCarousel> {
  final _pageController = PageController();
  Timer? _autoSlideTimer;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    if (widget.slides.length > 1) {
      _autoSlideTimer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (!mounted || !_pageController.hasClients) return;
        final nextIndex = (_currentIndex + 1) % widget.slides.length;
        _pageController.animateToPage(
          nextIndex,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut,
        );
      });
    }
  }

  @override
  void dispose() {
    _autoSlideTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 148,
          child: PageView.builder(
            controller: _pageController,
            itemCount: widget.slides.length,
            onPageChanged: (index) => setState(() => _currentIndex = index),
            itemBuilder: (context, index) {
              final slide = widget.slides[index];
              return GestureDetector(
                onTap: slide.onTap,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(slide.imagePath, fit: BoxFit.cover),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.12),
                              const Color(0xFF0F172A).withValues(alpha: 0.84),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: widget.accentColor,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                slide.badge,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              slide.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              slide.subtitle,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.88),
                                fontSize: 11.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.slides.length, (index) {
            final active = index == _currentIndex;
            return GestureDetector(
              onTap: () => _pageController.animateToPage(
                index,
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeInOut,
              ),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: active
                      ? widget.accentColor
                      : const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _IndonesiaFlagBadge extends StatelessWidget {
  const _IndonesiaFlagBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 16,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: ColoredBox(color: Color(0xFFE50914))),
          Expanded(child: ColoredBox(color: Colors.white)),
        ],
      ),
    );
  }
}
