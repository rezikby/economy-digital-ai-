import 'package:flutter/material.dart';

import '../models/penjual_models.dart';
import '../repositories/penjual_repository.dart';
import '../widgets/penjual_state_widgets.dart';

class StatistikTokoScreen extends StatefulWidget {
  const StatistikTokoScreen({super.key, this.repository});

  final PenjualRepository? repository;

  @override
  State<StatistikTokoScreen> createState() => _StatistikTokoScreenState();
}

class _StatistikTokoScreenState extends State<StatistikTokoScreen> {
  late final PenjualRepository _repository;
  SellerStoreStats? _stats;
  bool _isLoading = true;
  String? _errorMessage;
  int _selectedDays = 30;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PenjualRepository();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final stats = await _repository.fetchStatistics(days: _selectedDays);
      if (!mounted) return;
      setState(() {
        _stats = stats;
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
        _errorMessage = 'Terjadi kesalahan saat memuat statistik toko.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: penjualBgColor,
      appBar: AppBar(
        title: const Text(
          'Statistik Toko',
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
            tooltip: 'Muat ulang statistik',
            onPressed: _isLoading ? null : _loadStats,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const PenjualLoadingState(message: 'Menghitung statistik toko...');
    }
    if (_errorMessage != null) {
      return PenjualErrorState(
        message: _errorMessage!,
        onRetry: _loadStats,
      );
    }

    final stats = _stats;
    if (stats == null ||
        (stats.totalProducts == 0 && stats.totalOrders == 0)) {
      return const PenjualEmptyState(
        icon: Icons.bar_chart_outlined,
        title: 'Belum Ada Data Statistik',
        subtitle:
            'Tambahkan produk dan selesaikan pesanan untuk melihat performa penjualan toko Anda.',
      );
    }

    return RefreshIndicator(
      onRefresh: _loadStats,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              const Text(
                'Periode:',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: penjualInkColor,
                ),
              ),
              const SizedBox(width: 10),
              for (final days in const [7, 30, 90]) ...[
                ChoiceChip(
                  label: Text('$days Hari'),
                  selected: _selectedDays == days,
                  selectedColor: const Color(0xFFE8EDFD),
                  labelStyle: TextStyle(
                    color: _selectedDays == days
                        ? penjualPrimaryColor
                        : penjualInkColor,
                    fontWeight: _selectedDays == days
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                  onSelected: (_) {
                    if (_selectedDays == days) return;
                    setState(() => _selectedDays = days);
                    _loadStats();
                  },
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.5,
            children: [
              _StatCard(
                label: 'Pendapatan Total',
                value: formatRupiah(stats.totalRevenue),
                subtitle:
                    '$_selectedDays hari: ${formatRupiah(stats.periodRevenue)}',
                icon: Icons.payments_outlined,
              ),
              _StatCard(
                label: 'Pesanan Selesai',
                value: '${stats.ordersCompleted} / ${stats.totalOrders}',
                subtitle:
                    'Penyelesaian ${stats.completionRate.toStringAsFixed(1)}%',
                icon: Icons.check_circle_outline,
              ),
              _StatCard(
                label: 'Produk Aktif',
                value: '${stats.activeProducts} / ${stats.totalProducts}',
                subtitle: 'Stok habis: ${stats.outOfStockProducts}',
                icon: Icons.inventory_2_outlined,
              ),
              _StatCard(
                label: 'Penawaran Aktif',
                value: '${stats.activeOffersCount}',
                subtitle:
                    'Potensi: ${formatRupiah(stats.pendingRevenue)}',
                icon: Icons.local_offer_outlined,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SectionCard(
            title: 'Ringkasan Status Pesanan',
            child: Column(
              children: [
                _OrderBreakdownRow(
                  label: 'Menunggu',
                  count: stats.ordersPending,
                  total: stats.totalOrders,
                  color: const Color(0xFFD97706),
                ),
                _OrderBreakdownRow(
                  label: 'Diproses',
                  count: stats.ordersProcessing,
                  total: stats.totalOrders,
                  color: penjualPrimaryColor,
                ),
                _OrderBreakdownRow(
                  label: 'Dikirim',
                  count: stats.ordersShipped,
                  total: stats.totalOrders,
                  color: const Color(0xFF0284C7),
                ),
                _OrderBreakdownRow(
                  label: 'Selesai',
                  count: stats.ordersCompleted,
                  total: stats.totalOrders,
                  color: const Color(0xFF15803D),
                ),
                _OrderBreakdownRow(
                  label: 'Dibatalkan',
                  count: stats.ordersCancelled,
                  total: stats.totalOrders,
                  color: const Color(0xFFDC2626),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            title: 'Tren Penjualan Harian',
            child: stats.dailySales.isEmpty
                ? const Text(
                    'Belum ada transaksi selesai pada periode ini.',
                    style: TextStyle(color: penjualMutedColor),
                  )
                : _DailySalesBars(points: stats.dailySales),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            title: 'Produk Terlaris',
            child: stats.topProducts.isEmpty
                ? const Text(
                    'Belum ada produk terjual.',
                    style: TextStyle(color: penjualMutedColor),
                  )
                : Column(
                    children: stats.topProducts
                        .map(
                          (item) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.productName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: penjualInkColor,
                                        ),
                                      ),
                                      Text(
                                        '${item.unitsSold} unit terjual',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: penjualMutedColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  formatRupiah(item.revenue),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: penjualPrimaryColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
  });

  final String label;
  final String value;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: penjualBorderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: penjualPrimaryColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: penjualMutedColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: penjualInkColor,
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: penjualMutedColor),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: penjualBorderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: penjualInkColor,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _OrderBreakdownRow extends StatelessWidget {
  const _OrderBreakdownRow({
    required this.label,
    required this.count,
    required this.total,
    required this.color,
  });

  final String label;
  final int count;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : count / total;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontSize: 13)),
              Text(
                '$count',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: const Color(0xFFF1F5F9),
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _DailySalesBars extends StatelessWidget {
  const _DailySalesBars({required this.points});

  final List<DailySalesPoint> points;

  @override
  Widget build(BuildContext context) {
    final maxRevenue = points.fold<int>(
      0,
      (best, item) => item.revenue > best ? item.revenue : best,
    );
    return Column(
      children: points.map((point) {
        final ratio = maxRevenue == 0 ? 0.0 : point.revenue / maxRevenue;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              SizedBox(
                width: 82,
                child: Text(
                  point.date,
                  style: const TextStyle(
                    fontSize: 12,
                    color: penjualMutedColor,
                  ),
                ),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 10,
                    backgroundColor: const Color(0xFFF1F5F9),
                    color: penjualPrimaryColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 96,
                child: Text(
                  formatRupiah(point.revenue),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
