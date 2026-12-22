import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../shared/ai_chat_sheet.dart';
import 'ajukan_penjual_screen.dart';
import 'cari_produk_screen.dart';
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

  static const _bg = Color(0xFFF0F3F8);
  static const _primary = Color(0xFF456BE8);
  static const _ink = Color(0xFF1E293B);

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
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text('Dashboard Pembeli'),
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => _profileFuture = _loadProfile()),
          ),
          IconButton(
            tooltip: 'Keluar',
            icon: _isLoggingOut
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.logout),
            onPressed: _isLoggingOut ? null : _logout,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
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
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _profileFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final profile = snapshot.data;
          final fullName = profile?['full_name'] ?? 'Pembeli';
          final accountStatus = profile?['account_status'] ?? 'ACTIVE';
          final isSeller = profile?['is_seller'] == true;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Halo, $fullName',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Status akun: $accountStatus'),
                    Text('Role: Pembeli${isSeller ? ' • Penjual' : ''}'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.25,
                children: [
                  _MenuCard(
                    icon: Icons.search,
                    title: 'Cari Produk',
                    subtitle: 'Rekomendasi AI',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CariProdukScreen()),
                    ),
                  ),
                  _MenuCard(
                    icon: Icons.post_add,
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
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PesananSayaScreen(),
                      ),
                    ),
                  ),
                ],
              ),
              if (!isSeller) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _primary,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ingin mulai berjualan?',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Ajukan aktivasi mode penjual untuk diperiksa AI Admin.',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: _primary,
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
          );
        },
      ),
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
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: const Color(0xFF456BE8), size: 28),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}