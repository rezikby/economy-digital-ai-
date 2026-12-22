import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../penjual_routes.dart';
import '../repositories/penjual_repository.dart';
import '../widgets/penjual_state_widgets.dart';
import 'kelola_produk_screen.dart';
import 'penawaran_aktif_screen.dart';
import 'pesanan_masuk_screen.dart';
import 'statistik_toko_screen.dart';

typedef SellerProfileLoader = Future<Map<String, dynamic>?> Function();

class DashboardPenjualScreen extends StatefulWidget {
  const DashboardPenjualScreen({
    super.key,
    this.profileLoader,
    this.repository,
  });

  final SellerProfileLoader? profileLoader;
  final PenjualRepository? repository;

  @override
  State<DashboardPenjualScreen> createState() => _DashboardPenjualScreenState();
}

class _DashboardPenjualScreenState extends State<DashboardPenjualScreen> {
  late Future<_DashboardSnapshot> _dashboardFuture;
  PenjualRepository? _repository;

  static const _bg = penjualBgColor;
  static const _primary = penjualPrimaryColor;
  static const _ink = penjualInkColor;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository;
    _dashboardFuture = _loadDashboard();
  }

  PenjualRepository _resolveRepository() {
    return _repository ??= PenjualRepository();
  }

  Future<Map<String, dynamic>?> _defaultProfileLoader() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;
    if (user == null) return null;
    return supabase.from('profiles').select().eq('id', user.id).maybeSingle();
  }

  Future<_DashboardSnapshot> _loadDashboard() async {
    final profile = await (widget.profileLoader ?? _defaultProfileLoader)();
    final alerts = <_SellerAlertItem>[];

    final hasSession =
        widget.repository != null ||
        Supabase.instance.client.auth.currentSession != null;
    if (hasSession) {
      try {
        final stats = await _resolveRepository().fetchStatistics(days: 30);
        if (stats.ordersPending > 0) {
          alerts.add(
            _SellerAlertItem(
              title: '${stats.ordersPending} Pesanan Menunggu Konfirmasi',
              subtitle: 'Segera proses pesanan masuk agar tidak terlambat.',
              icon: Icons.receipt_long_outlined,
              routeName: PenjualRoutes.pesanan,
              fallbackBuilder: (_) =>
                  PesananMasukScreen(repository: widget.repository),
            ),
          );
        }
        if (stats.lowStockProducts > 0) {
          alerts.add(
            _SellerAlertItem(
              title: '${stats.lowStockProducts} Produk Stok Menipis',
              subtitle: 'Periksa stok di Kelola Produk sebelum habis.',
              icon: Icons.inventory_2_outlined,
              routeName: PenjualRoutes.produk,
              fallbackBuilder: (_) =>
                  KelolaProdukScreen(repository: widget.repository),
            ),
          );
        }
        if (stats.activeOffersCount > 0) {
          alerts.add(
            _SellerAlertItem(
              title: '${stats.activeOffersCount} Penawaran Negosiasi Aktif',
              subtitle: 'Pantau respons pembeli di Penawaran Aktif.',
              icon: Icons.local_offer_outlined,
              routeName: PenjualRoutes.penawaran,
              fallbackBuilder: (_) =>
                  PenawaranAktifScreen(repository: widget.repository),
            ),
          );
        }
      } catch (_) {
        // Biarkan dashboard tetap terbuka walau ringkasan notifikasi gagal dimuat.
      }
    }

    return _DashboardSnapshot(profile: profile, alerts: alerts);
  }

  void _refreshDashboard() {
    setState(() {
      _dashboardFuture = _loadDashboard();
    });
  }

  void _navigateTo(String routeName, WidgetBuilder fallbackBuilder) {
    final app = context.findAncestorWidgetOfExactType<MaterialApp>();
    final hasNamedRoute =
        app?.routes?.containsKey(routeName) == true ||
        app?.onGenerateRoute != null;
    if (hasNamedRoute) {
      Navigator.of(context).pushNamed(routeName);
    } else {
      Navigator.of(context).push(MaterialPageRoute(builder: fallbackBuilder));
    }
  }

  void _openNotificationsSheet(List<_SellerAlertItem> alerts) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Notifikasi Toko',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: _ink,
              ),
            ),
            const SizedBox(height: 12),
            if (alerts.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Tidak ada notifikasi baru saat ini.',
                  style: TextStyle(color: penjualMutedColor),
                ),
              )
            else
              ...alerts.map(
                (alert) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFFE8EDFD),
                    child: Icon(alert.icon, color: _primary, size: 20),
                  ),
                  title: Text(
                    alert.title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(alert.subtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _navigateTo(alert.routeName, alert.fallbackBuilder);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_DashboardSnapshot>(
      future: _dashboardFuture,
      builder: (context, snapshot) {
        final alerts = snapshot.data?.alerts ?? const <_SellerAlertItem>[];

        return Scaffold(
          backgroundColor: _bg,
          appBar: AppBar(
            title: const Text('Dashboard Penjual'),
            backgroundColor: _primary,
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: 'Notifikasi toko',
                onPressed: () => _openNotificationsSheet(alerts),
                icon: Badge(
                  isLabelVisible: alerts.isNotEmpty,
                  label: Text('${alerts.length}'),
                  child: const Icon(Icons.notifications_outlined),
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang dashboard',
                icon: const Icon(Icons.refresh),
                onPressed: _refreshDashboard,
              ),
            ],
          ),
          body: _buildBody(snapshot),
        );
      },
    );
  }

  Widget _buildBody(AsyncSnapshot<_DashboardSnapshot> snapshot) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const PenjualLoadingState(message: 'Memuat dashboard penjual...');
    }
    if (snapshot.hasError) {
      return PenjualErrorState(
        message: 'Profil penjual tidak dapat dimuat.',
        onRetry: _refreshDashboard,
      );
    }

    final data = snapshot.data;
    final profile = data?.profile;
    final alerts = data?.alerts ?? const <_SellerAlertItem>[];
    final fullName =
        profile?['full_name'] ?? profile?['name'] ?? 'Penjual';
    final accountStatus = profile?['account_status'] ?? 'ACTIVE';

    return RefreshIndicator(
      onRefresh: () async => _refreshDashboard(),
      child: ListView(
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
          if (alerts.isNotEmpty) ...[
            const SizedBox(height: 12),
            PenjualAlertBanner(
              message: alerts.first.title,
              actionLabel: 'Buka',
              onAction: () => _navigateTo(
                alerts.first.routeName,
                alerts.first.fallbackBuilder,
              ),
            ),
          ],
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
                onTap: () => _navigateTo(
                  PenjualRoutes.produk,
                  (_) => KelolaProdukScreen(repository: widget.repository),
                ),
              ),
              _MenuCard(
                icon: Icons.receipt_long_outlined,
                title: 'Pesanan Masuk',
                subtitle: 'Proses pesanan',
                onTap: () => _navigateTo(
                  PenjualRoutes.pesanan,
                  (_) => PesananMasukScreen(repository: widget.repository),
                ),
              ),
              _MenuCard(
                icon: Icons.local_offer_outlined,
                title: 'Penawaran Aktif',
                subtitle: 'Kelola permintaan',
                onTap: () => _navigateTo(
                  PenjualRoutes.penawaran,
                  (_) => PenawaranAktifScreen(repository: widget.repository),
                ),
              ),
              _MenuCard(
                icon: Icons.bar_chart_outlined,
                title: 'Statistik Toko',
                subtitle: 'Penjualan & performa',
                onTap: () => _navigateTo(
                  PenjualRoutes.statistik,
                  (_) => StatistikTokoScreen(repository: widget.repository),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DashboardSnapshot {
  const _DashboardSnapshot({required this.profile, required this.alerts});

  final Map<String, dynamic>? profile;
  final List<_SellerAlertItem> alerts;
}

class _SellerAlertItem {
  const _SellerAlertItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.routeName,
    required this.fallbackBuilder,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String routeName;
  final WidgetBuilder fallbackBuilder;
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
