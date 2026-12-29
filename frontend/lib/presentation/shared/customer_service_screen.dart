import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

const _defaultBackendUrl = String.fromEnvironment(
  'BACKEND_API_URL',
  defaultValue: 'https://nusaniaga-api.vercel.app',
);

const _csCategories = [
  'Pesanan & Pengiriman',
  'Pengajuan Seller',
  'Akun & Login',
  'Pembayaran',
  'Kendala Aplikasi',
  'Lainnya',
];

String _csStatusLabel(String status) {
  return switch (status.toUpperCase()) {
    'OPEN' => 'Menunggu',
    'IN_PROGRESS' => 'Ditangani',
    'RESOLVED' => 'Selesai',
    'CLOSED' => 'Ditutup',
    _ => status,
  };
}

(Color, Color) _csStatusColors(String status) {
  return switch (status.toUpperCase()) {
    'OPEN' => (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
    'IN_PROGRESS' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
    'RESOLVED' => (const Color(0xFFDCFCE7), const Color(0xFF166534)),
    'CLOSED' => (const Color(0xFFF1F5F9), const Color(0xFF475569)),
    _ => (const Color(0xFFF1F5F9), const Color(0xFF475569)),
  };
}

String _formatDateShort(String? iso) {
  if (iso == null || iso.isEmpty) return '-';
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return '-';
  final d = dt.day.toString().padLeft(2, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final h = dt.hour.toString().padLeft(2, '0');
  final min = dt.minute.toString().padLeft(2, '0');
  return '$d/$m/${dt.year} $h:$min';
}

class CustomerServiceScreen extends StatefulWidget {
  const CustomerServiceScreen({
    super.key,
    required this.isAdmin,
    this.embedded = false,
    this.backendApiUrl = _defaultBackendUrl,
    this.accessTokenProvider,
  });

  final bool isAdmin;
  final bool embedded;
  final String backendApiUrl;
  final String? Function()? accessTokenProvider;

  @override
  State<CustomerServiceScreen> createState() => _CustomerServiceScreenState();
}

class _CustomerServiceScreenState extends State<CustomerServiceScreen> {
  static const _primary = Color(0xFF2563EB);
  static const _navy = Color(0xFF2563EB);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);
  static const _bg = Color(0xFFF4F7FC);

  String _selectedStatus = 'ALL';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _tickets = const [];

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  String? _token() {
    if (widget.accessTokenProvider != null) {
      return widget.accessTokenProvider!();
    }
    return Supabase.instance.client.auth.currentSession?.accessToken;
  }

  String get _basePath =>
      widget.isAdmin ? '/api/v1/admin/cs/tickets' : '/api/v1/cs/tickets';

  Future<void> _loadTickets() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = _token();
      if (token == null || token.isEmpty) {
        throw Exception('Sesi login tidak ditemukan.');
      }
      final uri = Uri.parse(widget.backendApiUrl).resolve(_basePath).replace(
        queryParameters: {
          if (_selectedStatus != 'ALL') 'status': _selectedStatus,
        },
      );
      final res = await http
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      final decoded = jsonDecode(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded is List<dynamic>) {
        setState(() {
          _tickets = decoded
              .whereType<Map<String, dynamic>>()
              .toList(growable: false);
          _loading = false;
        });
      } else {
        final detail =
            decoded is Map<String, dynamic> && decoded['detail'] is String
                ? decoded['detail'] as String
                : 'Gagal memuat pengajuan CS (HTTP ${res.statusCode}).';
        setState(() {
          _error = detail;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat pengajuan CS: $e';
        _loading = false;
      });
    }
  }

  Future<List<Map<String, dynamic>>> _fetchMyOrders() async {
    try {
      final token = _token();
      if (token == null || token.isEmpty) return const [];
      final uri = Uri.parse(widget.backendApiUrl).resolve('/api/v1/cs/my-orders');
      final res = await http
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 10));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is List<dynamic>) {
          return decoded
              .whereType<Map<String, dynamic>>()
              .toList(growable: false);
        }
      }
    } catch (_) {}
    return const [];
  }

  Future<void> _openCreateDialog() async {
    final myOrders = await _fetchMyOrders();
    if (!mounted) return;

    String selectedCategory = _csCategories.first;
    String? selectedOrderId;
    final storeNameCtrl = TextEditingController();
    final subjectCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    bool isSaving = false;

    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Ajukan Bantuan CS'),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedCategory,
                    decoration: const InputDecoration(
                      labelText: 'Kategori Bantuan',
                      border: OutlineInputBorder(),
                    ),
                    items: _csCategories
                        .map(
                          (c) => DropdownMenuItem(value: c, child: Text(c)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() => selectedCategory = v);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  if (myOrders.isNotEmpty) ...[
                    DropdownButtonFormField<String?>(
                      initialValue: selectedOrderId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Pesanan Terkait (Opsional)',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Tidak terkait pesanan'),
                        ),
                        ...myOrders.map(
                          (o) => DropdownMenuItem<String?>(
                            value: (o['order_id'] ?? '').toString(),
                            child: Text(
                              (o['label'] ?? o['order_id'] ?? '').toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        setDialogState(() {
                          selectedOrderId = v;
                          if (v != null) {
                            final matched = myOrders.firstWhere(
                              (o) => (o['order_id'] ?? '').toString() == v,
                              orElse: () => const {},
                            );
                            final sn = (matched['store_name'] ?? '').toString();
                            if (sn.isNotEmpty) {
                              storeNameCtrl.text = sn;
                            }
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: storeNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Toko / Penjual (Opsional)',
                      hintText: 'Contoh: Toko Tani Makmur',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: subjectCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Judul Pengajuan',
                      hintText: 'Contoh: Barang belum dikirim 3 hari',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: msgCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Detail Kendala / Pertanyaan',
                      hintText: 'Jelaskan kendala yang Anda alami...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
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
                      if (subjectCtrl.text.trim().length < 3 ||
                          msgCtrl.text.trim().length < 3) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Judul dan detail pesan wajib diisi.'),
                          ),
                        );
                        return;
                      }
                      setDialogState(() => isSaving = true);
                      try {
                        final token = _token();
                        final uri = Uri.parse(widget.backendApiUrl)
                            .resolve('/api/v1/cs/tickets');
                        final res = await http
                            .post(
                              uri,
                              headers: {
                                'Authorization': 'Bearer $token',
                                'Content-Type': 'application/json',
                              },
                              body: jsonEncode({
                                'category': selectedCategory,
                                'subject': subjectCtrl.text.trim(),
                                'message': msgCtrl.text.trim(),
                                if (selectedOrderId != null &&
                                    selectedOrderId!.isNotEmpty)
                                  'order_id': selectedOrderId,
                                if (storeNameCtrl.text.trim().isNotEmpty)
                                  'store_name': storeNameCtrl.text.trim(),
                              }),
                            )
                            .timeout(const Duration(seconds: 15));
                        if (!ctx.mounted) return;
                        if (res.statusCode >= 200 && res.statusCode < 300) {
                          Navigator.pop(dialogContext, true);
                        } else {
                          setDialogState(() => isSaving = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Gagal mengirim pengajuan (HTTP ${res.statusCode}).',
                              ),
                            ),
                          );
                        }
                      } catch (e) {
                        if (!ctx.mounted) return;
                        setDialogState(() => isSaving = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Gagal mengirim: $e')),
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
                  : const Text('Kirim ke CS'),
            ),
          ],
        ),
      ),
    );

    storeNameCtrl.dispose();
    subjectCtrl.dispose();
    msgCtrl.dispose();

    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pengajuan CS terkirim! Super Admin akan segera membalas.'),
        ),
      );
      await _loadTickets();
    }
  }

  Future<void> _openTicketDetail(Map<String, dynamic> ticket) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _CsTicketDetailScreen(
          ticketId: (ticket['id'] ?? '').toString(),
          isAdmin: widget.isAdmin,
          backendApiUrl: widget.backendApiUrl,
          accessTokenProvider: widget.accessTokenProvider,
        ),
      ),
    );
    if (mounted) _loadTickets();
  }

  Widget _buildBody() {
    final filters = <(String, String)>[
      ('ALL', 'Semua'),
      ('OPEN', 'Menunggu'),
      ('IN_PROGRESS', 'Ditangani'),
      ('RESOLVED', 'Selesai'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.embedded)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Customer Service (CS)',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: _navy,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Daftar pengajuan bantuan dari Pembeli dan Penjual.',
                        style: TextStyle(fontSize: 13, color: _muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Muat ulang',
                  onPressed: _loadTickets,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: filters.map((f) {
              final selected = _selectedStatus == f.$1;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(f.$2),
                  selected: selected,
                  onSelected: (_) {
                    setState(() => _selectedStatus = f.$1);
                    _loadTickets();
                  },
                ),
              );
            }).toList(),
          ),
        ),
        Expanded(
          child: _loading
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
                              onPressed: _loadTickets,
                              child: const Text('Coba Lagi'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _tickets.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.headset_mic_outlined,
                                  size: 48,
                                  color: Color(0xFF94A3B8),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  widget.isAdmin
                                      ? 'Belum ada pengajuan Customer Service yang masuk.'
                                      : 'Belum ada pengajuan CS.\nKlik tombol di bawah jika butuh bantuan Admin.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: _muted),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _loadTickets,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                            itemCount: _tickets.length,
                            itemBuilder: (context, index) {
                              final t = _tickets[index];
                              final status = (t['status'] ?? 'OPEN').toString();
                              final (bg, fg) = _csStatusColors(status);
                              final msgs = t['messages'] is List
                                  ? t['messages'] as List
                                  : const [];
                              final lastBody = msgs.isNotEmpty &&
                                      msgs.last is Map<String, dynamic>
                                  ? ((msgs.last as Map<String, dynamic>)['body'] ??
                                          '')
                                      .toString()
                                  : '';
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: const BorderSide(color: _border),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => _openTicketDetail(t),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                (t['subject'] ?? '-')
                                                    .toString(),
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 15,
                                                  color: _navy,
                                                ),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 9,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: bg,
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                              child: Text(
                                                _csStatusLabel(status),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: fg,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            _MiniChip(
                                              label: (t['ticket_number'] ?? '')
                                                  .toString(),
                                            ),
                                            _MiniChip(
                                              label: (t['category'] ?? 'Lainnya')
                                                  .toString(),
                                            ),
                                            if (widget.isAdmin)
                                              _MiniChip(
                                                label:
                                                    '${t['user_name'] ?? 'User'} (${t['user_role'] ?? '-'})',
                                              ),
                                            if ((t['store_name'] ?? '')
                                                .toString()
                                                .trim()
                                                .isNotEmpty)
                                              _MiniChip(
                                                label:
                                                    'Toko: ${t['store_name']}',
                                              ),
                                          ],
                                        ),
                                        if (lastBody.isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          Text(
                                            lastBody,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: Color(0xFF334155),
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 6),
                                        Text(
                                          'Update: ${_formatDateShort(t['updated_at']?.toString())}',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: _muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return ColoredBox(color: _bg, child: _buildBody());
    }
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'Customer Service (CS)',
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
            onPressed: _loadTickets,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _buildBody(),
      floatingActionButton: widget.isAdmin
          ? null
          : FloatingActionButton.extended(
              backgroundColor: _primary,
              foregroundColor: Colors.white,
              onPressed: _openCreateDialog,
              icon: const Icon(Icons.support_agent_outlined),
              label: const Text('Ajukan Bantuan CS'),
            ),
    );
  }
}

class _CsTicketDetailScreen extends StatefulWidget {
  const _CsTicketDetailScreen({
    required this.ticketId,
    required this.isAdmin,
    required this.backendApiUrl,
    this.accessTokenProvider,
  });

  final String ticketId;
  final bool isAdmin;
  final String backendApiUrl;
  final String? Function()? accessTokenProvider;

  @override
  State<_CsTicketDetailScreen> createState() => _CsTicketDetailScreenState();
}

class _CsTicketDetailScreenState extends State<_CsTicketDetailScreen> {
  static const _primary = Color(0xFF2563EB);
  static const _navy = Color(0xFF2563EB);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);

  final _replyCtrl = TextEditingController();
  bool _loading = true;
  bool _sending = false;
  Map<String, dynamic>? _ticket;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  @override
  void dispose() {
    _replyCtrl.dispose();
    super.dispose();
  }

  String? _token() {
    if (widget.accessTokenProvider != null) {
      return widget.accessTokenProvider!();
    }
    return Supabase.instance.client.auth.currentSession?.accessToken;
  }

  String get _ticketPath => widget.isAdmin
      ? '/api/v1/admin/cs/tickets/${widget.ticketId}'
      : '/api/v1/cs/tickets/${widget.ticketId}';

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final uri = Uri.parse(widget.backendApiUrl).resolve(_ticketPath);
      final res = await http
          .get(uri, headers: {'Authorization': 'Bearer ${_token()}'})
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      final decoded = jsonDecode(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded is Map<String, dynamic>) {
        setState(() {
          _ticket = decoded;
          _loading = false;
        });
      } else {
        setState(() {
          _error = 'Gagal memuat detail CS (HTTP ${res.statusCode}).';
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat detail CS: $e';
        _loading = false;
      });
    }
  }

  Future<void> _sendReply() async {
    final text = _replyCtrl.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      final uri =
          Uri.parse(widget.backendApiUrl).resolve('$_ticketPath/messages');
      final res = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer ${_token()}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'body': text}),
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      final decoded = jsonDecode(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded is Map<String, dynamic>) {
        _replyCtrl.clear();
        setState(() => _ticket = decoded);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengirim balasan (HTTP ${res.statusCode}).')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim balasan: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _updateStatus(String newStatus) async {
    setState(() => _sending = true);
    try {
      final uri =
          Uri.parse(widget.backendApiUrl).resolve('$_ticketPath/status');
      final res = await http
          .patch(
            uri,
            headers: {
              'Authorization': 'Bearer ${_token()}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'status': newStatus}),
          )
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      final decoded = jsonDecode(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded is Map<String, dynamic>) {
        setState(() => _ticket = decoded);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Status CS diubah menjadi ${_csStatusLabel(newStatus)}.'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal ubah status: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openNotifySellerDialog() async {
    final t = _ticket;
    if (t == null) return;
    final storeLabel = (t['store_name'] ?? t['seller_name'] ?? 'Penjual')
        .toString();
    final msgCtrl = TextEditingController(
      text:
          'Halo $storeLabel, pembeli melaporkan pesanan belum diproses/dikirim. '
          'Mohon segera tindak lanjuti pengiriman dalam 1x24 jam.',
    );
    bool isSendingWarn = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Kirim Peringatan ke Penjual'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notifikasi ini akan langsung masuk ke lonceng notifikasi $storeLabel.',
                  style: const TextStyle(fontSize: 12.5, color: _muted),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: msgCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Isi Pesan Peringatan',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSendingWarn
                  ? null
                  : () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
              ),
              onPressed: isSendingWarn
                  ? null
                  : () async {
                      if (msgCtrl.text.trim().length < 3) return;
                      setDialogState(() => isSendingWarn = true);
                      try {
                        final uri = Uri.parse(widget.backendApiUrl).resolve(
                          '/api/v1/admin/cs/tickets/${widget.ticketId}/notify-seller',
                        );
                        final res = await http
                            .post(
                              uri,
                              headers: {
                                'Authorization': 'Bearer ${_token()}',
                                'Content-Type': 'application/json',
                              },
                              body: jsonEncode({
                                'message': msgCtrl.text.trim(),
                              }),
                            )
                            .timeout(const Duration(seconds: 15));
                        if (!ctx.mounted) return;
                        if (res.statusCode >= 200 && res.statusCode < 300) {
                          final decoded = jsonDecode(res.body);
                          if (decoded is Map<String, dynamic> && mounted) {
                            setState(() => _ticket = decoded);
                          }
                          Navigator.pop(dialogContext);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Peringatan terkirim ke notifikasi $storeLabel.',
                                ),
                              ),
                            );
                          }
                        } else {
                          setDialogState(() => isSendingWarn = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Gagal mengirim peringatan (HTTP ${res.statusCode}).',
                                ),
                              ),
                            );
                          }
                        }
                      } catch (e) {
                        if (!ctx.mounted) return;
                        setDialogState(() => isSendingWarn = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Gagal: $e')),
                          );
                        }
                      }
                    },
              icon: const Icon(Icons.notifications_active_outlined, size: 17),
              label: Text(isSendingWarn ? 'Mengirim...' : 'Kirim Peringatan'),
            ),
          ],
        ),
      ),
    );
    msgCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _ticket;
    final status = (t?['status'] ?? 'OPEN').toString();
    final (bg, fg) = _csStatusColors(status);
    final messages = t?['messages'] is List
        ? (t!['messages'] as List).whereType<Map<String, dynamic>>().toList()
        : const <Map<String, dynamic>>[];

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FC),
      appBar: AppBar(
        title: Text(
          (t?['ticket_number'] ?? 'Detail CS').toString(),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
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
            onPressed: _loadDetail,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : Column(
                  children: [
                    // Ringkasan tiket
                    Container(
                      width: double.infinity,
                      color: Colors.white,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  (t?['subject'] ?? '-').toString(),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: _navy,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: bg,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _csStatusLabel(status),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: fg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Kategori: ${t?['category'] ?? '-'}  •  Pengirim: ${t?['user_name'] ?? '-'} (${t?['user_role'] ?? '-'})',
                            style: const TextStyle(fontSize: 12.5, color: _muted),
                          ),
                          if ((t?['order_summary'] ?? '').toString().isNotEmpty ||
                              (t?['store_name'] ?? '').toString().isNotEmpty ||
                              (t?['seller_name'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFFBFDBFE),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(
                                        Icons.storefront_outlined,
                                        size: 15,
                                        color: _primary,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Info Pesanan & Penjual Terkait',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF1E3A8A),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if ((t?['order_summary'] ?? '')
                                      .toString()
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Pesanan: ${t!['order_summary']}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                  if ((t?['store_name'] ?? '')
                                          .toString()
                                          .isNotEmpty ||
                                      (t?['seller_name'] ?? '')
                                          .toString()
                                          .isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'Toko / Penjual: ${[
                                        if ((t?['store_name'] ?? '').toString().isNotEmpty) t!['store_name'].toString(),
                                        if ((t?['seller_name'] ?? '').toString().isNotEmpty) t!['seller_name'].toString(),
                                      ].join(' • ')}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                  if ((t?['seller_phone'] ?? '')
                                      .toString()
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'No. HP Penjual: ${t!['seller_phone']}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                          if (widget.isAdmin) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                OutlinedButton(
                                  onPressed: _sending
                                      ? null
                                      : () => _updateStatus('IN_PROGRESS'),
                                  child: const Text('Tandai Ditangani'),
                                ),
                                if ((t?['seller_id'] ?? '')
                                    .toString()
                                    .trim()
                                    .isNotEmpty)
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFFD97706),
                                    ),
                                    onPressed: _sending
                                        ? null
                                        : _openNotifySellerDialog,
                                    icon: const Icon(
                                      Icons.notifications_active_outlined,
                                      size: 16,
                                    ),
                                    label: const Text(
                                      'Kirim Peringatan ke Penjual',
                                    ),
                                  ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF16A34A),
                                  ),
                                  onPressed: _sending
                                      ? null
                                      : () => _updateStatus('RESOLVED'),
                                  child: const Text('Tandai Selesai'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    // Percakapan
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.all(14),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final m = messages[index];
                          final senderRole = (m['sender_role'] ?? '').toString();
                          final isMine = widget.isAdmin
                              ? senderRole == 'superadmin'
                              : senderRole != 'superadmin';
                          return Align(
                            alignment: isMine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              constraints: const BoxConstraints(maxWidth: 320),
                              decoration: BoxDecoration(
                                color: isMine ? _primary : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: isMine
                                    ? null
                                    : Border.all(color: _border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${m['sender_name'] ?? '-'} (${senderRole == 'superadmin' ? 'CS Admin' : senderRole})',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: isMine
                                          ? const Color(0xFFDCE7FF)
                                          : _primary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    (m['body'] ?? '').toString(),
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: isMine
                                          ? Colors.white
                                          : const Color(0xFF1E293B),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _formatDateShort(m['created_at']?.toString()),
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: isMine
                                          ? const Color(0xFFD1D5DB)
                                          : _muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const Divider(height: 1),
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _replyCtrl,
                              enabled: !_sending,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _sendReply(),
                              decoration: const InputDecoration(
                                hintText: 'Tulis balasan...',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            style: IconButton.styleFrom(
                              backgroundColor: _primary,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: _sending ? null : _sendReply,
                            icon: const Icon(Icons.send_rounded, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          color: Color(0xFF475569),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
