import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/saved_location_loader.dart';
import '../../shared/ai_chat_sheet.dart';
import '../../shared/complaint_widgets.dart';
import '../../shared/customer_service_screen.dart';
import '../../shared/notification_bell_button.dart';
import '../../shared/user_profile_view.dart';
import 'ajukan_penjual_screen.dart';
import 'cari_produk_screen.dart';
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
  late Future<Map<String, dynamic>?> _profileFuture;
  bool _isLoggingOut = false;
  int _selectedTab = 0;

  static const _bg = Color(0xFFF4F7FC);
  static const _primary = Color(0xFF2563EB);
  static const _navy = Color(0xFF0F2D6B);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);

  @override
  void initState() {
    super.initState();
    _profileFuture = _loadProfile();
  }

  Future<Map<String, dynamic>?> _loadProfile() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return null;
    return _supabase.from('profiles').select().eq('id', user.id).maybeSingle();
  }

  void _refreshProfile() {
    setState(() => _profileFuture = _loadProfile());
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

    return Scaffold(
      backgroundColor: _bg,
      appBar: showOuterChrome
          ? AppBar(
              title: Text(_selectedTab == 0 ? 'Beranda Pembeli' : 'Profil Saya'),
              backgroundColor: _primary,
              foregroundColor: Colors.white,
              elevation: 0,
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(1),
                child: Divider(height: 1, color: _border),
              ),
              actions: [
                NotificationBellButton(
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
                  icon: const Icon(Icons.refresh),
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
                            color: _primary,
                          ),
                        )
                      : const Icon(Icons.logout),
                  onPressed: _isLoggingOut ? null : _logout,
                ),
              ],
            )
          : null,
      floatingActionButton: _selectedTab == 0
          ? FloatingActionButton.extended(
              backgroundColor: _primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.auto_awesome_outlined),
              label: const Text('Tanya AI'),
              onPressed: () => showAiAssistantBottomSheet(
                context,
                subtitle: 'AI Asisten Pembeli (Gemini)',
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFDBEAFE),
        onDestinationSelected: (idx) => setState(() => _selectedTab = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded, color: _primary),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront_rounded, color: _primary),
            label: 'Produk',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_bag_outlined),
            selectedIcon: Icon(Icons.shopping_bag_rounded, color: _primary),
            label: 'Pesanan',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded, color: _primary),
            label: 'Profil',
          ),
        ],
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

        return RefreshIndicator(
          onRefresh: () async => _refreshProfile(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              // Kartu Sapaan Minimalis Hitam-Putih dengan Avatar Orang Abu-Abu
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5E7EB),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFD1D5DB)),
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        color: Color(0xFF6B7280),
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Halo, $fullName',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _primary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Role: Pembeli${isSeller ? ' • Penjual' : ''}  •  $accountStatus',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: _muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Menu Utama',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _navy,
                ),
              ),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.25,
                children: [
                  _MenuCard(
                    icon: Icons.search_rounded,
                    title: 'Cari Produk',
                    subtitle: 'Rekomendasi AI',
                    onTap: () => setState(() => _selectedTab = 1),
                  ),
                  _MenuCard(
                    icon: Icons.post_add_rounded,
                    title: 'Buat Permintaan',
                    subtitle: 'Request ke AI Agent',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CariProdukScreen(initialTab: 1),
                      ),
                    ),
                  ),
                  _MenuCard(
                    icon: Icons.local_offer_outlined,
                    title: 'Penawaran Masuk',
                    subtitle: 'Timer 5 menit',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PenawaranMasukScreen(),
                      ),
                    ),
                  ),
                  _MenuCard(
                    icon: Icons.shopping_bag_outlined,
                    title: 'Pesanan Saya',
                    subtitle: 'Bayar & lacak resi',
                    onTap: () => setState(() => _selectedTab = 2),
                  ),
                  _MenuCard(
                    icon: Icons.support_agent_outlined,
                    title: 'Komplain Saya',
                    subtitle: 'Kelola & pantau tiket',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const KomplainPembeliScreen(),
                      ),
                    ),
                  ),
                ],
              ),
              if (!isSeller) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.storefront_outlined, color: _primary),
                          SizedBox(width: 8),
                          Text(
                            'Ingin mulai berjualan?',
                            style: TextStyle(
                              color: _navy,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Ajukan aktivasi mode penjual untuk diverifikasi oleh Super Admin.',
                        style: TextStyle(color: _muted, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AjukanPenjualScreen(),
                          ),
                        ),
                        child: const Text('Aktifkan Mode Penjual'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _MenuCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MenuCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: const Color(0xFF2563EB), size: 22),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: Color(0xFF2563EB),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
            ),
          ],
        ),
      ),
    );
  }
}
