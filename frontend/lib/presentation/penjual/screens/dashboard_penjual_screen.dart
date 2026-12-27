import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/saved_location_loader.dart';
import '../../shared/ai_chat_sheet.dart';
import '../../shared/complaint_widgets.dart';
import '../../shared/customer_service_screen.dart';
import '../../shared/notification_bell_button.dart';
import '../../shared/use_current_location_button.dart';
import '../../shared/user_profile_view.dart';
import '../penjual_routes.dart';
import '../repositories/penjual_repository.dart';
import '../widgets/penjual_state_widgets.dart';
import 'kelola_produk_screen.dart';
import 'komplain_toko_screen.dart';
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
  bool _isLoggingOut = false;
  int _selectedTab = 0;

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
    Map<String, dynamic>? business;

    final hasSession =
        widget.repository != null ||
        Supabase.instance.client.auth.currentSession != null;
    if (widget.profileLoader == null) {
      try {
        final user = Supabase.instance.client.auth.currentUser;
        if (user != null) {
          try {
            business = await Supabase.instance.client
                .from('businesses')
                .select(
                  'id, name, category, address, description, latitude, longitude, location_updated_at',
                )
                .eq('owner_id', user.id)
                .maybeSingle();
          } catch (_) {
            business = await Supabase.instance.client
                .from('businesses')
                .select('id, name, category, address, description')
                .eq('owner_id', user.id)
                .maybeSingle();
          }
        }
      } catch (_) {
        // Abaikan jika gagal memuat info toko
      }
    }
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

    return _DashboardSnapshot(
      profile: profile,
      alerts: alerts,
      business: business,
    );
  }

  void _refreshDashboard() {
    setState(() {
      _dashboardFuture = _loadDashboard();
    });
  }

  Future<void> _openBankAccountDialog() async {
    Map<String, dynamic> current = const {};
    try {
      current = await _resolveRepository().fetchBankAccount();
    } catch (_) {
      // Tetap buka dialog meski gagal memuat data awal
    }
    if (!mounted) return;

    final bankCtrl = TextEditingController(
      text: (current['bank_name'] ?? '').toString(),
    );
    final numberCtrl = TextEditingController(
      text: (current['account_number'] ?? '').toString(),
    );
    final holderCtrl = TextEditingController(
      text: (current['account_holder'] ?? '').toString(),
    );
    bool isSaving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Rekening Pembayaran Toko'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Pembeli akan melihat nomor rekening ini saat melakukan transfer pembayaran.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bankCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Bank / E-Wallet',
                    hintText: 'Contoh: BCA, BRI, DANA, GoPay',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: numberCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nomor Rekening / No. E-Wallet',
                    hintText: 'Contoh: 1234567890',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: holderCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Atas Nama Pemilik Rekening',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _primary),
              onPressed: isSaving
                  ? null
                  : () async {
                      if (bankCtrl.text.trim().length < 2 ||
                          numberCtrl.text.trim().length < 4 ||
                          holderCtrl.text.trim().length < 2) {
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Nama bank, nomor rekening, dan atas nama wajib diisi.',
                            ),
                          ),
                        );
                        return;
                      }
                      setDialogState(() => isSaving = true);
                      try {
                        await _resolveRepository().saveBankAccount(
                          bankName: bankCtrl.text.trim(),
                          accountNumber: numberCtrl.text.trim(),
                          accountHolder: holderCtrl.text.trim(),
                        );
                        if (!mounted) return;
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                        }
                        showPenjualNotification(
                          this.context,
                          'Rekening pembayaran berhasil disimpan.',
                          type: PenjualNotificationType.success,
                        );
                      } catch (e) {
                        if (!mounted) return;
                        setDialogState(() => isSaving = false);
                        showPenjualNotification(
                          this.context,
                          'Gagal menyimpan rekening: $e',
                          type: PenjualNotificationType.error,
                        );
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    bankCtrl.dispose();
    numberCtrl.dispose();
    holderCtrl.dispose();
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
      await Supabase.instance.client.auth.signOut();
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

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_DashboardSnapshot>(
      future: _dashboardFuture,
      builder: (context, snapshot) {
        final alerts = snapshot.data?.alerts ?? const <_SellerAlertItem>[];
        final showOuterChrome = _selectedTab == 0 || _selectedTab == 3;

        return Scaffold(
          backgroundColor: _bg,
          appBar: showOuterChrome
              ? AppBar(
                  title: Text(
                    _selectedTab == 0 ? 'Dashboard Penjual' : 'Profil Penjual',
                  ),
                  backgroundColor: _primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  actions: [
                    NotificationBellButton(
                      extraBadgeCount: alerts.length,
                      onOpenComplaint: (complaintId) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ComplaintThreadScreen(
                              complaintId: complaintId,
                              role: 'penjual',
                              accentColor: _primary,
                            ),
                          ),
                        );
                      },
                      extraHeaderBuilder: (sheetContext) => alerts.isEmpty
                          ? const SizedBox.shrink()
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Ringkasan Toko',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                ...alerts.map(
                                  (alert) => ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: CircleAvatar(
                                      backgroundColor: const Color(0xFFEFF6FF),
                                      child: Icon(
                                        alert.icon,
                                        color: _primary,
                                        size: 20,
                                      ),
                                    ),
                                    title: Text(
                                      alert.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(alert.subtitle),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () {
                                      Navigator.pop(sheetContext);
                                      _navigateTo(
                                        alert.routeName,
                                        alert.fallbackBuilder,
                                      );
                                    },
                                  ),
                                ),
                                const Divider(height: 20),
                              ],
                            ),
                    ),
                    IconButton(
                      tooltip: 'Muat ulang dashboard',
                      icon: const Icon(Icons.refresh),
                      onPressed: _refreshDashboard,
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
                )
              : null,
          body: _buildTabContent(snapshot),
          floatingActionButton: _selectedTab == 0
              ? FloatingActionButton.extended(
                  backgroundColor: _primary,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('AI Bisnis'),
                  onPressed: () => showAiAssistantBottomSheet(
                    context,
                    subtitle: 'AI Business Agent Penjual (Gemini)',
                    welcomeMessage:
                        'Halo Penjual! Saya bisa membantu cek stok produk tokomu, '
                        'pesanan masuk, dan permintaan pembeli yang cocok.',
                    quickPrompts: const [
                      'Carikan pembeli untuk produk saya',
                      'Cek stok produk toko saya',
                      'Ada pesanan masuk apa saja?',
                    ],
                    headerColor: _primary,
                  ),
                )
              : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedTab,
            backgroundColor: Colors.white,
            indicatorColor: const Color(0xFFDBEAFE),
            onDestinationSelected: (idx) => setState(() => _selectedTab = idx),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.storefront_outlined),
                selectedIcon: Icon(Icons.storefront_rounded, color: _primary),
                label: 'Beranda',
              ),
              NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2_rounded, color: _primary),
                label: 'Produk',
              ),
              NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long_rounded, color: _primary),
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
      },
    );
  }

  Widget _buildTabContent(AsyncSnapshot<_DashboardSnapshot> snapshot) {
    if (_selectedTab == 1) {
      return KelolaProdukScreen(repository: widget.repository);
    }
    if (_selectedTab == 2) {
      return PesananMasukScreen(repository: widget.repository);
    }
    if (_selectedTab == 3) {
      final profile = snapshot.data?.profile;
      final business = snapshot.data?.business;
      final fullName =
          (profile?['full_name'] ?? profile?['name'] ?? 'Penjual').toString();
      final email = (profile?['email'] ?? '').toString();
      final phone = profile?['phone']?.toString();
      final accountStatus = (profile?['account_status'] ?? 'ACTIVE').toString();
      final storeName = (business?['name'] ?? '').toString().trim();
      final storeCategory = (business?['category'] ?? '').toString().trim();
      final storeAddress = (business?['address'] ?? '').toString().trim();
      final storeLat = parseNullableDouble(business?['latitude']);
      final storeLng = parseNullableDouble(business?['longitude']);
      final storeLocUpdated = parseNullableDateTime(
        business?['location_updated_at'],
      );

      return UserProfileView(
        userId: profile?['id']?.toString() ??
            Supabase.instance.client.auth.currentUser?.id,
        roleLabel: 'Penjual',
        displayName: fullName,
        email: email,
        avatarUrl: profile?['avatar_url']?.toString(),
        phone: phone,
        accountStatus: accountStatus,
        accentColor: _primary,
        onProfileUpdated: _refreshDashboard,
        onLogout: _logout,
        extraActions: [
          if (storeName.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.storefront_rounded, color: _primary, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Informasi Toko',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: _ink,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _openEditStoreDialog(business),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Edit Toko'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    storeName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: _ink,
                    ),
                  ),
                  if (storeCategory.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Kategori: $storeCategory',
                      style: const TextStyle(fontSize: 13, color: Colors.black54),
                    ),
                  ],
                  if (storeAddress.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Alamat: $storeAddress',
                      style: const TextStyle(fontSize: 13, color: Colors.black54),
                    ),
                  ],
                  if (storeLat != null && storeLng != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        'GPS: ${storeLat.toStringAsFixed(6)}, ${storeLng.toStringAsFixed(6)}',
                        if (storeLocUpdated != null)
                          'Diperbarui ${formatLocationTimestamp(storeLocUpdated)}',
                      ].join(' • '),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF059669),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFFEFF6FF),
                  child: Icon(Icons.account_balance_outlined, color: _primary),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rekening Pembayaran',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      Text(
                        'Atur rekening bank / e-wallet untuk transfer pembeli.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _primary),
                  onPressed: _openBankAccountDialog,
                  child: const Text('Atur'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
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
                          color: _ink,
                        ),
                      ),
                      Text(
                        'Ajukan bantuan toko atau kendala ke Super Admin.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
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
        ],
      );
    }
    return _buildBody(snapshot);
  }

  Future<void> _openEditStoreDialog(Map<String, dynamic>? business) async {
    final nameCtrl = TextEditingController(
      text: (business?['name'] ?? '').toString(),
    );
    final categoryCtrl = TextEditingController(
      text: (business?['category'] ?? '').toString(),
    );
    final addressCtrl = TextEditingController(
      text: (business?['address'] ?? '').toString(),
    );
    double? storeLat = parseNullableDouble(business?['latitude']);
    double? storeLng = parseNullableDouble(business?['longitude']);
    DateTime? storeLocUpdatedAt = parseNullableDateTime(
      business?['location_updated_at'],
    );
    String? dialogError;
    bool isSaving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Edit Informasi Toko'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Toko / Usaha',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: categoryCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Kategori Usaha',
                    hintText: 'Contoh: Pertanian, Perikanan, UMKM',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: addressCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Alamat Toko',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: UseCurrentLocationButton(
                    compact: true,
                    onLocationPicked: (loc) {
                      setDialogState(() {
                        addressCtrl.text = loc.address;
                        storeLat = loc.latitude;
                        storeLng = loc.longitude;
                        storeLocUpdatedAt = loc.updatedAt;
                        dialogError = null;
                      });
                    },
                    onError: (err) {
                      setDialogState(() => dialogError = err.message);
                    },
                  ),
                ),
                if (storeLat != null && storeLng != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    [
                      'Koordinat: ${storeLat!.toStringAsFixed(6)}, ${storeLng!.toStringAsFixed(6)}',
                      if (storeLocUpdatedAt != null)
                        'Diperbarui ${formatLocationTimestamp(storeLocUpdatedAt!)}',
                    ].join(' • '),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF059669),
                    ),
                  ),
                ],
                if (dialogError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    dialogError!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFFB91C1C),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _primary),
              onPressed: isSaving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().length < 2) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Nama toko minimal 2 karakter.'),
                          ),
                        );
                        return;
                      }
                      setDialogState(() => isSaving = true);
                      try {
                        final client = Supabase.instance.client;
                        final user = client.auth.currentUser;
                        if (user == null) {
                          throw Exception('Sesi login tidak ditemukan.');
                        }
                        final bizId = business?['id']?.toString();
                        final basePayload = <String, dynamic>{
                          'name': nameCtrl.text.trim(),
                          'category': categoryCtrl.text.trim(),
                          'address': addressCtrl.text.trim(),
                        };
                        final fullPayload = <String, dynamic>{
                          ...basePayload,
                          if (storeLat != null && storeLng != null) ...{
                            'latitude': storeLat,
                            'longitude': storeLng,
                            'location_updated_at':
                                (storeLocUpdatedAt ?? DateTime.now())
                                    .toUtc()
                                    .toIso8601String(),
                          },
                        };
                        Future<void> runUpdate(Map<String, dynamic> data) {
                          if (bizId != null && bizId.isNotEmpty) {
                            return client
                                .from('businesses')
                                .update(data)
                                .eq('id', bizId);
                          }
                          return client
                              .from('businesses')
                              .update(data)
                              .eq('owner_id', user.id);
                        }

                        try {
                          await runUpdate(fullPayload);
                        } on PostgrestException catch (e) {
                          if (e.code == '42703' || e.code == 'PGRST204') {
                            await runUpdate(basePayload);
                          } else {
                            rethrow;
                          }
                        }
                        if (!mounted) return;
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                        }
                        showPenjualNotification(
                          context,
                          'Informasi toko berhasil diperbarui.',
                          type: PenjualNotificationType.success,
                        );
                        _refreshDashboard();
                      } catch (e) {
                        if (!mounted) return;
                        setDialogState(() => isSaving = false);
                        showPenjualNotification(
                          context,
                          'Gagal menyimpan info toko: $e',
                          type: PenjualNotificationType.error,
                        );
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    categoryCtrl.dispose();
    addressCtrl.dispose();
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
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _openBankAccountDialog,
                  icon: const Icon(Icons.account_balance_outlined, size: 18),
                  label: const Text('Atur Rekening Pembayaran'),
                ),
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
              _MenuCard(
                icon: Icons.support_agent_outlined,
                title: 'Komplain Toko',
                subtitle: 'Mediasi & penyelesaian',
                onTap: () => _navigateTo(
                  PenjualRoutes.komplain,
                  (_) => const KomplainTokoScreen(),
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
  const _DashboardSnapshot({
    required this.profile,
    required this.alerts,
    this.business,
  });

  final Map<String, dynamic>? profile;
  final List<_SellerAlertItem> alerts;
  final Map<String, dynamic>? business;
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
            Icon(icon, color: const Color(0xFF2563EB), size: 28),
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
