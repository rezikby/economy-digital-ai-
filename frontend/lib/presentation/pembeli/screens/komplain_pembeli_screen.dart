import 'package:flutter/material.dart';

import '../../../data/models/complaint_models.dart';
import '../../../data/repositories/complaint_repository.dart';
import '../../shared/complaint_widgets.dart';

class KomplainPembeliScreen extends StatefulWidget {
  const KomplainPembeliScreen({super.key, this.repository});

  final ComplaintRepository? repository;

  @override
  State<KomplainPembeliScreen> createState() => _KomplainPembeliScreenState();
}

class _KomplainPembeliScreenState extends State<KomplainPembeliScreen> {
  static const _bg = Color(0xFFF0F3F8);
  static const _primary = Color(0xFF2563EB);
  static const _ink = Color(0xFF0F2D6B);

  static const _filters = <(String, String)>[
    ('ALL', 'Semua'),
    ('OPEN', 'Dibuka'),
    ('WAITING_SELLER', 'Menunggu Penjual'),
    ('WAITING_BUYER', 'Menunggu Pembeli'),
    ('UNDER_REVIEW', 'Ditinjau Admin'),
    ('RESOLVED', 'Selesai'),
    ('REJECTED', 'Ditolak'),
    ('CLOSED', 'Ditutup'),
  ];

  late final ComplaintRepository _repository;
  List<ComplaintItem> _complaints = const [];
  String _selectedStatus = 'ALL';
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? ComplaintRepository();
    _loadComplaints();
  }

  Future<void> _loadComplaints() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final list = await _repository.fetchBuyerComplaints(
        status: _selectedStatus,
      );
      if (!mounted) return;
      setState(() {
        _complaints = list;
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
          role: 'pembeli',
          repository: _repository,
          accentColor: _primary,
        ),
      ),
    );
    _loadComplaints();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'Komplain Saya',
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
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _isLoading ? null : _loadComplaints,
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              scrollDirection: Axis.horizontal,
              itemCount: _filters.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final (code, label) = _filters[index];
                return ChoiceChip(
                  label: Text(label),
                  selected: _selectedStatus == code,
                  onSelected: (_) {
                    if (_selectedStatus != code) {
                      setState(() => _selectedStatus = code);
                      _loadComplaints();
                    }
                  },
                );
              },
            ),
          ),
          Expanded(
            child: _isLoading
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
                            onPressed: _loadComplaints,
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _complaints.isEmpty
                ? RefreshIndicator(
                    onRefresh: _loadComplaints,
                    child: ListView(
                      children: const [
                        SizedBox(height: 120),
                        Icon(
                          Icons.support_agent_outlined,
                          size: 48,
                          color: Colors.black38,
                        ),
                        SizedBox(height: 12),
                        Center(
                          child: Text(
                            'Belum ada komplain.\nAjukan komplain dari menu Pesanan Saya.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.black54),
                          ),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadComplaints,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _complaints.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = _complaints[index];
                        return InkWell(
                          onTap: () => _openDetail(item),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.ticketNumber,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                          color: _primary,
                                        ),
                                      ),
                                    ),
                                    ComplaintStatusBadge(status: item.status),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  item.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${item.categoryLabel} • Toko: ${item.sellerName}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                if (item.hasActiveProposal) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'Proposal solusi menunggu tanggapan Anda',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.blue.shade700,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
