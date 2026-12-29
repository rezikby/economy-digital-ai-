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
import '../../shared/use_current_location_button.dart';
import '../../shared/user_profile_view.dart';
import '../models/penjual_models.dart';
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

  static const _bg = Color(0xFFF4F7FC);
  static const _primary = Color(0xFF2563EB);
  static const _ink = penjualInkColor;
  static const _navy = Color(0xFF0F2D6B);
  static const _slate = Color(0xFF1E293B);
  static const _blueSoft = Color(0xFFDBEAFE);
  static const _blueTint = Color(0xFFEFF6FF);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE5E7EB);

  @override
  void initState() {
    super.initState();
    _repository = widget.repository;
    _dashboardFuture = _loadDashboard();
    if (widget.profileLoader == null) {
      LocalNotificationService.instance.start();
    }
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
    var products = <SellerProduct>[];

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
        products = await _resolveRepository().fetchProducts();
      } catch (_) {
        // Fallback jika gagal memuat produk toko
      }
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
      products: products,
    );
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
    const quickBanks = [
      'BCA',
      'BRI',
      'BNI',
      'Mandiri',
      'DANA',
      'GoPay',
      'OVO',
      'ShopeePay',
    ];
    bool isSaving = false;
    String? inlineError;

    InputDecoration fieldDecoration({
      required String hintText,
      required IconData icon,
    }) {
      return InputDecoration(
        hintText: hintText,
        hintStyle: const TextStyle(fontSize: 13.5, color: Color(0xFF94A3B8)),
        prefixIcon: Icon(icon, size: 19, color: _muted),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _primary, width: 1.5),
        ),
      );
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final previewBank = bankCtrl.text.trim().isEmpty
              ? 'NAMA BANK / E-WALLET'
              : bankCtrl.text.trim().toUpperCase();
          final previewNumber = numberCtrl.text.trim().isEmpty
              ? '•••• •••• ••••'
              : numberCtrl.text.trim();
          final previewHolder = holderCtrl.text.trim().isEmpty
              ? 'Nama Pemilik Rekening'
              : holderCtrl.text.trim().toUpperCase();

          return Dialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _blueTint,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: const Icon(
                            Icons.account_balance_wallet_rounded,
                            color: _primary,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Rekening Pembayaran Toko',
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: _slate,
                                ),
                              ),
                              SizedBox(height: 1),
                              Text(
                                'Tujuan transfer dari pembeli',
                                style: TextStyle(fontSize: 12, color: _muted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Tutup',
                          visualDensity: VisualDensity.compact,
                          onPressed: isSaving
                              ? null
                              : () => Navigator.pop(dialogContext),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: _muted,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Preview Kartu Rekening Live
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF1D4ED8), Color(0xFF0F2D6B)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x221D4ED8),
                            blurRadius: 12,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  previewBank,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Icon(
                                Icons.verified_user_outlined,
                                color: Colors.white.withValues(alpha: 0.78),
                                size: 18,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            previewNumber,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  previewHolder,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.88),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.4,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                'NUSANIAGA',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.55),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Pilih Cepat Bank / E-Wallet
                    const Text(
                      'Pilih Cepat Bank / E-Wallet',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _slate,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: quickBanks.map((bank) {
                        final selected =
                            bankCtrl.text.trim().toLowerCase() ==
                            bank.toLowerCase();
                        return InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setDialogState(() {
                            bankCtrl.text = bank;
                            inlineError = null;
                          }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: selected ? _primary : Colors.white,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: selected
                                    ? _primary
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              bank,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: selected ? Colors.white : _slate,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),

                    // Form Input
                    const Text(
                      'Nama Bank / E-Wallet',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _slate,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: bankCtrl,
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) => setDialogState(() => inlineError = null),
                      decoration: fieldDecoration(
                        hintText: 'Contoh: BCA, BRI, DANA, GoPay',
                        icon: Icons.account_balance_rounded,
                      ),
                    ),
                    const SizedBox(height: 12),

                    const Text(
                      'Nomor Rekening / No. E-Wallet',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _slate,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: numberCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setDialogState(() => inlineError = null),
                      decoration: fieldDecoration(
                        hintText: 'Contoh: 1234567890',
                        icon: Icons.numbers_rounded,
                      ),
                    ),
                    const SizedBox(height: 12),

                    const Text(
                      'Atas Nama Pemilik Rekening',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _slate,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: holderCtrl,
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) => setDialogState(() => inlineError = null),
                      decoration: fieldDecoration(
                        hintText: 'Sesuai buku tabungan / akun e-wallet',
                        icon: Icons.person_outline_rounded,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Info Keamanan
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: _muted,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Pastikan nomor & nama pemilik benar. Pembeli akan melihat detail ini saat checkout transfer.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: _muted,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (inlineError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 16,
                              color: Color(0xFFDC2626),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                inlineError!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFB91C1C),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 44,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _slate,
                                side: const BorderSide(
                                  color: Color(0xFFCBD5E1),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: isSaving
                                  ? null
                                  : () => Navigator.pop(dialogContext),
                              child: const Text(
                                'Batal',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            height: 44,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: _primary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: isSaving
                                  ? null
                                  : () async {
                                      if (bankCtrl.text.trim().length < 2 ||
                                          numberCtrl.text.trim().length < 4 ||
                                          holderCtrl.text.trim().length < 2) {
                                        setDialogState(
                                          () => inlineError =
                                              'Nama bank, nomor rekening, dan atas nama wajib diisi dengan lengkap.',
                                        );
                                        return;
                                      }
                                      setDialogState(() {
                                        isSaving = true;
                                        inlineError = null;
                                      });
                                      try {
                                        await _resolveRepository()
                                            .saveBankAccount(
                                              bankName: bankCtrl.text.trim(),
                                              accountNumber: numberCtrl.text
                                                  .trim(),
                                              accountHolder: holderCtrl.text
                                                  .trim(),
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
                                        setDialogState(() {
                                          isSaving = false;
                                          inlineError =
                                              'Gagal menyimpan rekening: $e';
                                        });
                                      }
                                    },
                              icon: isSaving
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.check_rounded,
                                      size: 18,
                                    ),
                              label: Text(
                                isSaving ? 'Menyimpan...' : 'Simpan Rekening',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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
      LocalNotificationService.instance.reset();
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
                          'Profil Penjual',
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
                        child: _SellerIndonesiaFlagBadge(),
                      ),
                    ),
                    const DirectChatIconButton(iconColor: _slate),
                    NotificationBellButton(
                      iconColor: _slate,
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
                      icon: const Icon(Icons.refresh_rounded),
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
                                color: _slate,
                              ),
                            )
                          : const Icon(Icons.logout_rounded),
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
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  icon: const Icon(Icons.chat_rounded, size: 20),
                  label: const Text(
                    'AI Bisnis',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onPressed: () => showAiAssistantBottomSheet(
                    context,
                    subtitle: 'Asisten Bisnis Penjual',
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
          bottomNavigationBar: Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
            ),
            child: NavigationBar(
              selectedIndex: _selectedTab,
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              indicatorColor: _blueSoft,
              onDestinationSelected: (idx) =>
                  setState(() => _selectedTab = idx),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.storefront_outlined, color: Color(0xFF475569)),
                  selectedIcon: Icon(Icons.storefront_rounded, color: _primary),
                  label: 'Beranda',
                ),
                NavigationDestination(
                  icon: Icon(Icons.inventory_2_outlined, color: Color(0xFF475569)),
                  selectedIcon: Icon(Icons.inventory_2_rounded, color: _primary),
                  label: 'Produk',
                ),
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined, color: Color(0xFF475569)),
                  selectedIcon: Icon(Icons.receipt_long_rounded, color: _primary),
                  label: 'Pesanan',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline_rounded, color: Color(0xFF475569)),
                  selectedIcon: Icon(Icons.person_rounded, color: _primary),
                  label: 'Profil',
                ),
              ],
            ),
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
    final business = data?.business;
    final alerts = data?.alerts ?? const <_SellerAlertItem>[];
    final products = data?.products ?? const <SellerProduct>[];
    final fullName =
        (profile?['full_name'] ?? profile?['name'] ?? 'Penjual').toString();
    final avatarUrl = (profile?['avatar_url'] ?? '').toString().trim();
    final storeName = (business?['name'] ?? '').toString().trim();

    return RefreshIndicator(
      onRefresh: () async => _refreshDashboard(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          // Header Identitas Penjual (Beda warna biru dari Pembeli)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _blueTint,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(1.5),
                  decoration: const BoxDecoration(
                    color: Color(0xFF93C5FD),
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
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Halo, $fullName',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: _navy,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        storeName.isNotEmpty
                            ? '$storeName • ${products.length} produk'
                            : 'Kelola toko & pesanan • ${products.length} produk',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF1D4ED8),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Penjual',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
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
                      'Cari produk atau kelola stok toko...',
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
          // Banner Foto Real Perdagangan Lokal ala Shopee (Mode Penjual)
          _SellerBannerCarousel(
            accentColor: _primary,
            slides: [
              _SellerBannerData(
                imagePath: 'assets/images/banner_umkm.jpg',
                badge: 'Etalase Toko Lokal',
                title: 'Perbarui Stok & Foto Produk Daganganmu',
                subtitle: 'Foto produk asli membantu pembeli lebih cepat percaya.',
                onTap: () => setState(() => _selectedTab = 1),
              ),
              _SellerBannerData(
                imagePath: 'assets/images/banner_pasar_lokal.jpg',
                badge: 'Jaringan Pasar Daerah',
                title: 'Pantau Permintaan Pembeli & Performa Toko',
                subtitle: 'Cek statistik penjualan dan kirim penawaran ke pembeli.',
                onTap: () => _navigateTo(
                  PenjualRoutes.statistik,
                  (_) => StatistikTokoScreen(repository: widget.repository),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 4 Horizontal Quick Menu Card (identik dengan Beranda Pembeli)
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
                _SellerQuickActionTile(
                  icon: Icons.storefront_rounded,
                  label: 'Produk',
                  onTap: () => setState(() => _selectedTab = 1),
                ),
                _SellerQuickActionTile(
                  icon: Icons.local_offer_rounded,
                  label: 'Penawaran',
                  onTap: () => _navigateTo(
                    PenjualRoutes.penawaran,
                    (_) => PenawaranAktifScreen(repository: widget.repository),
                  ),
                ),
                _SellerQuickActionTile(
                  icon: Icons.bar_chart_rounded,
                  label: 'Statistik',
                  onTap: () => _navigateTo(
                    PenjualRoutes.statistik,
                    (_) => StatistikTokoScreen(repository: widget.repository),
                  ),
                ),
                _SellerQuickActionTile(
                  icon: Icons.live_help_rounded,
                  label: 'Komplain',
                  onTap: () => _navigateTo(
                    PenjualRoutes.komplain,
                    (_) => const KomplainTokoScreen(),
                  ),
                ),
              ],
            ),
          ),
          if (alerts.isNotEmpty) ...[
            const SizedBox(height: 14),
            PenjualAlertBanner(
              message: alerts.first.title,
              actionLabel: 'Buka',
              onAction: () => _navigateTo(
                alerts.first.routeName,
                alerts.first.fallbackBuilder,
              ),
            ),
          ],
          const SizedBox(height: 14),
          // CTA Banner Rekening Pembayaran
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
                    color: _blueTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.account_balance_rounded,
                    color: _primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rekening Pembayaran Toko',
                        style: TextStyle(
                          color: _slate,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Atur rekening bank / e-wallet untuk transfer pembeli.',
                        style: TextStyle(color: _muted, fontSize: 12),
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
                  onPressed: _openBankAccountDialog,
                  child: const Text(
                    'Atur',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // Section Header Produk Toko Saya
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Produk Toko Saya',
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
          const SizedBox(height: 12),
          if (products.isEmpty)
            Container(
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
                  const Text(
                    'Belum ada produk di toko Anda.',
                    style: TextStyle(color: _muted, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => setState(() => _selectedTab = 1),
                    child: const Text('Tambah Produk'),
                  ),
                ],
              ),
            )
          else
            GridView.builder(
              itemCount: products.length > 8 ? 8 : products.length,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.72,
              ),
              itemBuilder: (context, index) {
                final p = products[index];
                final unit = (p.unit != null && p.unit!.trim().isNotEmpty)
                    ? p.unit!.trim()
                    : 'kg';
                final priceText = '${_formatRupiah(p.price)}/$unit';
                final imageUrl = (p.imageUrl ?? '').trim();

                return _SellerProductGridCard(
                  name: p.name,
                  priceText: priceText,
                  stockText: 'Stok: ${p.stock} $unit',
                  imageUrl: imageUrl,
                  onTap: () => setState(() => _selectedTab = 1),
                );
              },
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
    this.products = const [],
  });

  final Map<String, dynamic>? profile;
  final List<_SellerAlertItem> alerts;
  final Map<String, dynamic>? business;
  final List<SellerProduct> products;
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

class _SellerQuickActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SellerQuickActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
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
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: const Color(0xFF1D4ED8), size: 22),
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

class _SellerProductGridCard extends StatelessWidget {
  final String name;
  final String priceText;
  final String stockText;
  final String imageUrl;
  final VoidCallback onTap;

  const _SellerProductGridCard({
    required this.name,
    required this.priceText,
    required this.stockText,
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
                          Icons.inventory_2_outlined,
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
                      color: Color(0xFF2563EB),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(
                        Icons.inventory_2_outlined,
                        size: 13,
                        color: Color(0xFF64748B),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          stockText,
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

class _SellerBannerData {
  const _SellerBannerData({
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

class _SellerBannerCarousel extends StatefulWidget {
  const _SellerBannerCarousel({
    required this.slides,
    required this.accentColor,
  });

  final List<_SellerBannerData> slides;
  final Color accentColor;

  @override
  State<_SellerBannerCarousel> createState() => _SellerBannerCarouselState();
}

class _SellerBannerCarouselState extends State<_SellerBannerCarousel> {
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
          height: 144,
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
                              Colors.black.withValues(alpha: 0.14),
                              const Color(0xFF0F2D6B).withValues(alpha: 0.86),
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

class _SellerIndonesiaFlagBadge extends StatelessWidget {
  const _SellerIndonesiaFlagBadge();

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
