part of '../../screens/superadmin_dashboard_screen.dart';

class _DashboardTopBar extends StatelessWidget {
  const _DashboardTopBar({
    required this.email,
    required this.onProfileTap,
    this.notificationBell,
  });

  final String email;
  final VoidCallback onProfileTap;
  final Widget? notificationBell;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: const BoxDecoration(
        color: _background,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          const Text(
            'Super Admin',
            style: TextStyle(
              color: _textSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          ?notificationBell,
          const SizedBox(width: 6),
          InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onProfileTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: _surface,
                    child: Text(
                      email.isEmpty ? 'A' : email.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: _navy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardNavigation extends StatelessWidget {
  const _DashboardNavigation({
    required this.identity,
    required this.isSigningOut,
    required this.selectedSection,
    required this.isCollapsed,
    required this.showCollapseButton,
    required this.onToggleCollapse,
    required this.onSelectSection,
    required this.onSignOut,
  });

  final AuthIdentity identity;
  final bool isSigningOut;
  final String selectedSection;
  final bool isCollapsed;
  final bool showCollapseButton;
  final VoidCallback onToggleCollapse;
  final ValueChanged<String> onSelectSection;
  final VoidCallback onSignOut;

  static const _items = <(String, IconData)>[
    ('Pengguna', Icons.people_outline),
    ('Pengajuan Seller', Icons.storefront_outlined),
    ('Transaksi', Icons.receipt_long_outlined),
    ('Komplain', Icons.support_agent_outlined),
    ('Monitoring AI', Icons.monitor_heart_outlined),
    ('Persetujuan AI', Icons.fact_check_outlined),
    ('Kebijakan AI', Icons.tune_outlined),
    ('Audit Log', Icons.history_outlined),
    ('Kesehatan Sistem', Icons.monitor_outlined),
    ('Profil', Icons.person_outline_rounded),
  ];

  static IconData iconFor(String section) {
    for (final item in _items) {
      if (item.$1 == section) return item.$2;
    }
    return Icons.dashboard_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: isCollapsed ? 76 : 260,
      decoration: const BoxDecoration(
        color: _navy,
        border: Border(right: BorderSide(color: Color(0xFF002B82))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              isCollapsed ? 8 : 20,
              16,
              isCollapsed ? 8 : 12,
              18,
            ),
            child: Row(
              mainAxisAlignment: isCollapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.spaceBetween,
              children: [
                if (!isCollapsed)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Image.asset(
                          'assets/images/logo_nusaniaga.png',
                          key: const ValueKey('superadmin_sidebar_logo'),
                          width: 150,
                          height: 92,
                          fit: BoxFit.contain,
                          alignment: Alignment.centerLeft,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'SUPER ADMIN',
                          style: TextStyle(
                            color: Color(0xFFCCD8F3),
                            fontSize: 10,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (showCollapseButton)
                  IconButton(
                    tooltip: isCollapsed
                        ? 'Perluas sidebar'
                        : 'Ciutkan sidebar',
                    onPressed: onToggleCollapse,
                    color: Colors.white,
                    icon: Icon(
                      isCollapsed ? Icons.chevron_right : Icons.chevron_left,
                    ),
                  ),
              ],
            ),
          ),
          if (!isCollapsed)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 16, 8),
              child: Text(
                'MENU UTAMA',
                style: TextStyle(
                  color: Color(0xFFCCD8F3),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          _NavigationItem(
            label: 'Dashboard',
            icon: Icons.dashboard_outlined,
            selected: selectedSection == 'Dashboard',
            isCollapsed: isCollapsed,
            onTap: () => onSelectSection('Dashboard'),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final item in _items)
                  _NavigationItem(
                    label: item.$1,
                    icon: item.$2,
                    selected: selectedSection == item.$1,
                    isCollapsed: isCollapsed,
                    onTap: () => onSelectSection(item.$1),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0x44FFFFFF)),
          Padding(
            padding: EdgeInsets.fromLTRB(
              isCollapsed ? 8 : 16,
              12,
              isCollapsed ? 8 : 16,
              18,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isCollapsed) ...[
                  Text(
                    identity.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFCCD8F3),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (isCollapsed)
                  IconButton(
                    tooltip: 'Keluar',
                    onPressed: isSigningOut ? null : onSignOut,
                    color: Colors.white,
                    style: IconButton.styleFrom(
                      backgroundColor: _dangerRed,
                      foregroundColor: Colors.white,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(4)),
                      ),
                    ),
                    icon: isSigningOut
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.logout),
                  )
                else
                  FilledButton.icon(
                    onPressed: isSigningOut ? null : onSignOut,
                    icon: isSigningOut
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.logout, size: 18),
                    label: const Text('Keluar'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _dangerRed,
                      foregroundColor: Colors.white,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(4)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.isCollapsed,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool isCollapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: isCollapsed ? label : '',
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 0, vertical: 2),
        child: Material(
          color: selected ? Colors.white : Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: const BorderRadius.all(Radius.circular(4)),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isCollapsed ? 0 : 20,
                vertical: 11,
              ),
              child: Row(
                mainAxisAlignment: isCollapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Icon(
                    icon,
                    size: 19,
                    color: selected ? _navy : const Color(0xFFDCE6FB),
                  ),
                  if (!isCollapsed) ...[
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: selected ? _navy : const Color(0xFFDCE6FB),
                          fontSize: 13,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardOverview extends StatelessWidget {
  const _DashboardOverview({required this.data, required this.identityName});

  final AdminDashboardData data;
  final String identityName;

  @override
  Widget build(BuildContext context) {
    final greeting = identityName.trim().isEmpty
        ? 'Selamat datang'
        : 'Selamat datang, $identityName';
    final databaseIsLocal = data.system.databaseEngine == 'sqlite';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          greeting,
          style: const TextStyle(
            color: _textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 16),
        if (databaseIsLocal) ...[
          const _NoticeBanner(
            icon: Icons.info_outline,
            color: Color(0xFF9A6700),
            background: Color(0xFFFFF8E1),
            message:
                'Backend saat ini memakai SQLite lokal. Data dashboard bukan dari Supabase PostgreSQL.',
          ),
          const SizedBox(height: 18),
        ],
        _MetricGrid(metrics: data.metrics),
        const SizedBox(height: 22),
        _TrendCard(points: data.trend),
        const SizedBox(height: 18),
        _SystemStatusCard(status: data.system),
        if (data.unavailable.isNotEmpty) ...[
          const SizedBox(height: 18),
          _UnavailableModulesCard(modules: data.unavailable),
        ],
      ],
    );
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.metrics});

  final Map<String, int> metrics;

  @override
  Widget build(BuildContext context) {
    final items = <_Metric>[
      _Metric(
        label: 'Total Pengguna',
        value: metrics['users_total'],
        detail:
            '${metrics['buyers_total'] ?? 0} Buyer · ${metrics['sellers_total'] ?? 0} Seller',
        icon: Icons.people_outline,
        color: _navy,
      ),
      _Metric(
        label: 'Total Produk',
        value: metrics['products_total'],
        detail:
            metrics['products_in_stock'] == null ||
                metrics['products_out_of_stock'] == null
            ? 'Rincian stok belum tersedia dari backend'
            : '${metrics['products_in_stock']} tersedia · ${metrics['products_out_of_stock']} stok habis',
        icon: Icons.inventory_2_outlined,
        color: _blue,
      ),
      _Metric(
        label: 'Total Transaksi',
        value: metrics['orders_total'],
        detail: '${metrics['orders_today'] ?? 0} dibuat hari ini',
        icon: Icons.receipt_long_outlined,
        color: const Color(0xFF16835D),
      ),
      _Metric(
        label: 'Transaksi Pending',
        value: metrics['orders_pending'],
        detail: 'Menunggu diproses',
        icon: Icons.pending_actions_outlined,
        color: const Color(0xFFB76E00),
      ),
      _Metric(
        label: 'Transaksi Selesai',
        value: metrics['orders_completed'],
        detail: 'Status completed',
        icon: Icons.task_alt_outlined,
        color: const Color(0xFF16835D),
      ),
      _Metric(
        label: 'Transaksi Dibatalkan',
        value: metrics['orders_cancelled'],
        detail: 'Status cancelled',
        icon: Icons.cancel_outlined,
        color: const Color(0xFFB54747),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1250
            ? 3
            : constraints.maxWidth >= 620
            ? 2
            : 1;
        const spacing = 14.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: _MetricCard(metric: item),
              ),
          ],
        );
      },
    );
  }
}

class _Metric {
  const _Metric({
    required this.label,
    required this.value,
    required this.detail,
    required this.icon,
    required this.color,
  });

  final String label;
  final int? value;
  final String detail;
  final IconData icon;
  final Color color;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric});

  final _Metric metric;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 126),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: _background,
        border: Border.all(color: _border),
        borderRadius: const BorderRadius.all(Radius.circular(7)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08003399),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  metric.label,
                  style: const TextStyle(
                    color: _textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Icon(metric.icon, size: 19, color: metric.color),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            metric.value?.toString() ?? '—',
            style: const TextStyle(
              color: _textPrimary,
              fontSize: 28,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            metric.detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.points});

  final List<DashboardTrendPoint> points;

  @override
  Widget build(BuildContext context) {
    final hasData = points.any(
      (point) => point.users > 0 || point.products > 0 || point.orders > 0,
    );
    return _Panel(
      title: 'Aktivitas 7 Hari Terakhir',
      subtitle: 'Jumlah pengguna, produk, dan transaksi baru per hari',
      child: Column(
        children: [
          const Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              _Legend(color: _navy, label: 'Pengguna'),
              _Legend(color: _blue, label: 'Produk'),
              _Legend(color: Color(0xFF16835D), label: 'Transaksi'),
            ],
          ),
          const SizedBox(height: 16),
          if (hasData)
            SizedBox(
              height: 180,
              width: double.infinity,
              child: CustomPaint(painter: _TrendChartPainter(points)),
            )
          else
            const SizedBox(
              height: 180,
              child: Center(
                child: Text(
                  'Data tren belum tersedia dari backend.',
                  style: TextStyle(color: _textSecondary, fontSize: 13),
                ),
              ),
            ),
          if (points.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                for (final point in points)
                  Expanded(
                    child: Text(
                      '${point.date.day}/${point.date.month}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 10,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TrendChartPainter extends CustomPainter {
  const _TrendChartPainter(this.points);

  final List<DashboardTrendPoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const left = 26.0;
    const right = 8.0;
    const top = 8.0;
    const bottom = 10.0;
    final chart = Rect.fromLTRB(
      left,
      top,
      math.max(left, size.width - right),
      math.max(top, size.height - bottom),
    );
    final maxValue = math.max(
      1,
      points.fold<int>(
        0,
        (maximum, point) => math.max(
          maximum,
          math.max(point.users, math.max(point.products, point.orders)),
        ),
      ),
    );
    final gridPaint = Paint()
      ..color = _border
      ..strokeWidth = 1;
    for (var index = 0; index < 4; index++) {
      final y = chart.top + chart.height * index / 3;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), gridPaint);
    }

    _drawSeries(
      canvas,
      chart,
      points.map((point) => point.users).toList(),
      maxValue,
      _navy,
    );
    _drawSeries(
      canvas,
      chart,
      points.map((point) => point.products).toList(),
      maxValue,
      _blue,
    );
    _drawSeries(
      canvas,
      chart,
      points.map((point) => point.orders).toList(),
      maxValue,
      const Color(0xFF16835D),
    );
  }

  void _drawSeries(
    Canvas canvas,
    Rect chart,
    List<int> values,
    int maxValue,
    Color color,
  ) {
    if (values.isEmpty) return;
    final path = Path();
    for (var index = 0; index < values.length; index++) {
      final x = values.length == 1
          ? chart.center.dx
          : chart.left + chart.width * index / (values.length - 1);
      final y = chart.bottom - chart.height * values[index] / maxValue;
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, linePaint);
    final dotPaint = Paint()..color = color;
    for (var index = 0; index < values.length; index++) {
      final x = values.length == 1
          ? chart.center.dx
          : chart.left + chart.width * index / (values.length - 1);
      final y = chart.bottom - chart.height * values[index] / maxValue;
      canvas.drawCircle(Offset(x, y), 3, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) => true;
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.all(Radius.circular(4)),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(color: _textSecondary, fontSize: 11),
        ),
      ],
    );
  }
}

class _SystemStatusCard extends StatelessWidget {
  const _SystemStatusCard({required this.status});

  final DashboardSystemStatus status;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: 'Status Sistem',
      subtitle: 'Status berasal dari pemeriksaan backend pada permintaan ini',
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          _StatusPill(label: 'API', value: status.api),
          _StatusPill(label: 'Supabase Auth', value: status.supabaseAuth),
          _StatusPill(
            label: 'Database · ${status.databaseEngine}',
            value: status.databaseStatus,
          ),
          _StatusPill(label: 'Ollama', value: status.ollama),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final isHealthy = value == 'healthy';
    final isUnavailable = value == 'not_configured';
    final color = isHealthy
        ? const Color(0xFF16835D)
        : isUnavailable
        ? _textSecondary
        : const Color(0xFFB54747);
    final displayValue = isUnavailable ? 'belum dikonfigurasi' : value;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: isHealthy ? const Color(0xFFEAF7F1) : _surface,
        border: Border.all(
          color: isHealthy ? const Color(0xFFC8EBDD) : _border,
        ),
        borderRadius: const BorderRadius.all(Radius.circular(5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.all(Radius.circular(4)),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            '$label: $displayValue',
            style: TextStyle(color: color, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _UnavailableModulesCard extends StatelessWidget {
  const _UnavailableModulesCard({required this.modules});

  final List<String> modules;

  static const _labels = <String, String>{
    'seller_applications': 'Pengajuan Seller',
    'product_moderation_status': 'Moderasi produk',
    'payments': 'Pembayaran dan penjualan',
    'complaints': 'Komplain',
    'ai_agents': 'AI Agent dan task',
    'ai_approvals': 'Persetujuan AI',
    'audit_logs': 'Audit log',
  };

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: 'Modul Belum Terhubung',
      subtitle:
          'Statistik berikut tidak ditampilkan karena belum tersedia di backend/database.',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final module in modules)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: _surface,
                border: Border.all(color: _border),
                borderRadius: const BorderRadius.all(Radius.circular(4)),
              ),
              child: Text(
                _labels[module] ?? module,
                style: const TextStyle(color: _textSecondary, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _background,
        border: Border.all(color: _border),
        borderRadius: const BorderRadius.all(Radius.circular(7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: _textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(color: _textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({
    required this.icon,
    required this.color,
    required this.background,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: background,
        border: Border.all(color: color.withValues(alpha: 0.25)),
        borderRadius: const BorderRadius.all(Radius.circular(5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 12, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F0),
        border: Border.all(color: const Color(0xFFF0C7C4)),
        borderRadius: const BorderRadius.all(Radius.circular(5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFB54747), size: 18),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Color(0xFF9D3737), fontSize: 12),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    );
  }
}

class _DashboardSkeleton extends StatelessWidget {
  const _DashboardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 620 ? 2 : 1;
            final width = (constraints.maxWidth - 14 * (columns - 1)) / columns;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (var index = 0; index < 6; index++)
                  Container(
                    width: width,
                    height: 126,
                    decoration: BoxDecoration(
                      color: _surface,
                      border: Border.all(color: _border),
                      borderRadius: const BorderRadius.all(Radius.circular(7)),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Container(
          height: 260,
          decoration: BoxDecoration(
            color: _surface,
            border: Border.all(color: _border),
            borderRadius: const BorderRadius.all(Radius.circular(7)),
          ),
        ),
      ],
    );
  }
}

class _NoDashboardData extends StatelessWidget {
  const _NoDashboardData({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 44),
        child: Column(
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              color: _textSecondary,
              size: 36,
            ),
            const SizedBox(height: 10),
            const Text(
              'Data dashboard belum dapat dimuat.',
              style: TextStyle(
                color: _textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Periksa koneksi backend, lalu coba lagi.',
              style: TextStyle(color: _textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Muat ulang')),
          ],
        ),
      ),
    );
  }
}
