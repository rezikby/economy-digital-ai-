import 'package:flutter/material.dart';

<<<<<<< Updated upstream
import '../../../data/models/complaint_models.dart';
import '../../../data/repositories/complaint_repository.dart';
import '../../shared/complaint_widgets.dart';
=======
import '../controllers/admin_complaints_controller.dart';
import '../repositories/admin_complaints_repository.dart';
import '../views/superadmin_complaints_view.dart';
>>>>>>> Stashed changes

class SuperAdminComplaintsScreen extends StatefulWidget {
  const SuperAdminComplaintsScreen({
    super.key,
<<<<<<< Updated upstream
    this.backendApiUrl = const String.fromEnvironment(
      'BACKEND_API_URL',
      defaultValue: 'http://127.0.0.1:8000',
    ),
    this.accessTokenProvider,
=======
    required this.backendApiUrl,
    required this.accessTokenProvider,
>>>>>>> Stashed changes
    this.repository,
  });

  final String backendApiUrl;
<<<<<<< Updated upstream
  final String? Function()? accessTokenProvider;
  final ComplaintRepository? repository;

  @override
  State<SuperAdminComplaintsScreen> createState() =>
      _SuperAdminComplaintsScreenState();
}

class _SuperAdminComplaintsScreenState
    extends State<SuperAdminComplaintsScreen> {
  static const _navy = Color(0xFF003399);
  static const _textPrimary = Color(0xFF172033);
  static const _textSecondary = Color(0xFF64748B);
  static const _border = Color(0xFFE5EAF3);
  static const _pageSize = 20;

  static const _statuses = <(String, String)>[
    ('ALL', 'Semua'),
    ('OPEN', 'OPEN'),
    ('WAITING_SELLER', 'WAITING_SELLER'),
    ('WAITING_BUYER', 'WAITING_BUYER'),
    ('UNDER_REVIEW', 'UNDER_REVIEW'),
    ('RESOLVED', 'RESOLVED'),
    ('REJECTED', 'REJECTED'),
    ('CLOSED', 'CLOSED'),
  ];

  late final ComplaintRepository _repository;
  final _searchCtrl = TextEditingController();
  AdminComplaintsPage? _page;
  String _selectedStatus = 'ALL';
  String _selectedCategory = 'ALL';
  int _offset = 0;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ??
        ComplaintRepository(
          backendApiUrl: widget.backendApiUrl,
          accessTokenProvider: widget.accessTokenProvider,
        );
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({int? offset}) async {
    if (offset != null) _offset = offset;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final page = await _repository.fetchAdminComplaints(
        status: _selectedStatus,
        category: _selectedCategory,
        search: _searchCtrl.text.trim(),
        limit: _pageSize,
        offset: _offset,
      );
      if (!mounted) return;
      setState(() {
        _page = page;
        _offset = page.offset;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _openDetail(ComplaintItem item) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ComplaintThreadScreen(
          complaintId: item.id,
          role: 'superadmin',
          repository: _repository,
          accentColor: _navy,
        ),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Manajemen Komplain & Mediasi',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Pantau tiket komplain, catat pesan internal, moderasi bukti, dan putuskan penyelesaian.',
                      style: TextStyle(fontSize: 13.5, color: _textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang',
                onPressed: _isLoading ? null : () => _load(),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        if (page != null) _buildSummaryStrip(page.summary),
        _buildFilterBar(),
        if (_isLoading && page != null) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: _isLoading && page == null
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => _load(),
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : page == null || page.items.isEmpty
              ? const Center(
                  child: Text(
                    'Tidak ada komplain sesuai filter.',
                    style: TextStyle(color: _textSecondary),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  itemCount: page.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) =>
                      _buildComplaintCard(page.items[index]),
                ),
        ),
        if (page != null && page.total > _pageSize) _buildPagination(page),
      ],
    );
  }

  Widget _buildSummaryStrip(Map<String, int> summary) {
    final cards = [
      ('OPEN', 'Dibuka', summary['OPEN'] ?? 0),
      ('WAITING_SELLER', 'Tunggu Penjual', summary['WAITING_SELLER'] ?? 0),
      ('WAITING_BUYER', 'Tunggu Pembeli', summary['WAITING_BUYER'] ?? 0),
      ('UNDER_REVIEW', 'Ditinjau Admin', summary['UNDER_REVIEW'] ?? 0),
      ('RESOLVED', 'Selesai', summary['RESOLVED'] ?? 0),
      ('REJECTED', 'Ditolak', summary['REJECTED'] ?? 0),
      ('CLOSED', 'Ditutup', summary['CLOSED'] ?? 0),
    ];
    return SizedBox(
      height: 76,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
        scrollDirection: Axis.horizontal,
        itemCount: cards.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final (statusCode, label, count) = cards[index];
          final color = complaintStatusColor(statusCode);
          return InkWell(
            onTap: () {
              setState(() => _selectedStatus = statusCode);
              _load(offset: 0);
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 132,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _selectedStatus == statusCode ? color : _border,
                  width: _selectedStatus == statusCode ? 1.5 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: _textSecondary),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilterBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 240,
            child: TextField(
              controller: _searchCtrl,
              onSubmitted: (_) => _load(offset: 0),
              decoration: InputDecoration(
                hintText: 'Cari tiket / judul komplain...',
                isDense: true,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search, size: 18),
                  onPressed: () => _load(offset: 0),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 190,
            child: DropdownButtonFormField<String>(
              initialValue: _selectedStatus,
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(
                labelText: 'Status',
                border: OutlineInputBorder(),
              ),
              items: _statuses
                  .map(
                    (s) => DropdownMenuItem(
                      value: s.$1,
                      child: Text(s.$2, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() => _selectedStatus = v);
                  _load(offset: 0);
                }
              },
            ),
          ),
          SizedBox(
            width: 220,
            child: DropdownButtonFormField<String>(
              initialValue: _selectedCategory,
              isExpanded: true,
              isDense: true,
              decoration: const InputDecoration(
                labelText: 'Kategori',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(
                  value: 'ALL',
                  child: Text('Semua Kategori', overflow: TextOverflow.ellipsis),
                ),
                ...complaintCategoryLabels.entries.map(
                  (e) => DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() => _selectedCategory = v);
                  _load(offset: 0);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComplaintCard(ComplaintItem item) {
    return InkWell(
      onTap: () => _openDetail(item),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        item.ticketNumber,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _navy,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ComplaintStatusBadge(status: item.status),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: _textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Pembeli: ${item.buyerName}  →  Penjual: ${item.sellerName}  •  ${item.categoryLabel}',
                    style: const TextStyle(fontSize: 12.5, color: _textSecondary),
                  ),
                  if (item.decisionResolutionType != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Keputusan: ${resolutionTypeLabel(item.decisionResolutionType!)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatComplaintDateTime(item.updatedAt ?? item.createdAt),
                  style: const TextStyle(fontSize: 11.5, color: _textSecondary),
                ),
                const SizedBox(height: 8),
                const Icon(Icons.chevron_right, color: _textSecondary),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPagination(AdminComplaintsPage page) {
    final hasPrev = page.offset > 0;
    final hasNext = page.offset + page.items.length < page.total;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(
            'Menampilkan ${page.offset + 1}-${page.offset + page.items.length} dari ${page.total}',
            style: const TextStyle(fontSize: 12.5, color: _textSecondary),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            onPressed: hasPrev
                ? () => _load(offset: (page.offset - _pageSize).clamp(0, page.total))
                : null,
            child: const Text('Sebelumnya'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: hasNext ? () => _load(offset: page.offset + _pageSize) : null,
            child: const Text('Berikutnya'),
          ),
        ],
      ),
    );
  }
=======
  final String? Function() accessTokenProvider;
  final AdminComplaintsRepository? repository;

  @override
  State<SuperAdminComplaintsScreen> createState() =>
      _SuperAdminComplaintsScreenState();
}

class _SuperAdminComplaintsScreenState
    extends State<SuperAdminComplaintsScreen> {
  late final AdminComplaintsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AdminComplaintsController(
      repository:
          widget.repository ??
          AdminComplaintsRepository(
            backendApiUrl: widget.backendApiUrl,
            accessTokenProvider: widget.accessTokenProvider,
          ),
    )..initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => SuperAdminComplaintsView(controller: _controller),
  );
>>>>>>> Stashed changes
}
