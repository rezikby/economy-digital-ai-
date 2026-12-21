import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DashboardPenjualScreen extends StatefulWidget {
  const DashboardPenjualScreen({super.key});

  @override
  State<DashboardPenjualScreen> createState() => _DashboardPenjualScreenState();
}

class _DashboardPenjualScreenState extends State<DashboardPenjualScreen> {
  final _supabase = Supabase.instance.client;
  late Future<Map<String, dynamic>?> _profileFuture;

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

  void _showComingSoon() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Segera hadir.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text('Dashboard Penjual'),
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => _profileFuture = _loadProfile()),
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _profileFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final profile = snapshot.data;
          final fullName = profile?['full_name'] ?? 'Penjual';
          final accountStatus = profile?['account_status'] ?? 'ACTIVE';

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
                    const Text('Role: Penjual'),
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
                    icon: Icons.inventory_2_outlined,
                    title: 'Kelola Produk',
                    subtitle: 'Tambah & edit produk',
                    onTap: _showComingSoon,
                  ),
                  _MenuCard(
                    icon: Icons.receipt_long_outlined,
                    title: 'Pesanan Masuk',
                    subtitle: 'Proses pesanan',
                    onTap: _showComingSoon,
                  ),
                  _MenuCard(
                    icon: Icons.local_offer_outlined,
                    title: 'Penawaran Aktif',
                    subtitle: 'Kelola permintaan',
                    onTap: _showComingSoon,
                  ),
                  _MenuCard(
                    icon: Icons.bar_chart_outlined,
                    title: 'Statistik Toko',
                    subtitle: 'Penjualan & performa',
                    onTap: _showComingSoon,
                  ),
                ],
              ),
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
