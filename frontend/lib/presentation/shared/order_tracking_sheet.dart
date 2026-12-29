import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> showOrderTrackingSheet(
  BuildContext context, {
  required String orderId,
  required String productName,
  required String status,
  required bool isSeller,
  String? courier,
  String? trackingNumber,
  String? shippingAddress,
  String backendApiUrl = _defaultBackendUrl,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.84,
      child: _OrderTrackingSheetContent(
        orderId: orderId,
        productName: productName,
        status: status,
        isSeller: isSeller,
        courier: courier,
        trackingNumber: trackingNumber,
        shippingAddress: shippingAddress,
        backendApiUrl: backendApiUrl,
      ),
    ),
  );
}

const _defaultBackendUrl = String.fromEnvironment(
  'BACKEND_API_URL',
  defaultValue: 'https://nusaniaga-api.vercel.app',
);

class _TrackingEvent {
  const _TrackingEvent({
    required this.timestamp,
    required this.statusTitle,
    required this.location,
    required this.note,
    required this.isSafe,
    required this.updatedBy,
  });

  final DateTime? timestamp;
  final String statusTitle;
  final String location;
  final String note;
  final bool isSafe;
  final String updatedBy;

  factory _TrackingEvent.fromJson(Map<String, dynamic> json) {
    return _TrackingEvent(
      timestamp: DateTime.tryParse((json['timestamp'] ?? '').toString())?.toLocal(),
      statusTitle: (json['status_title'] ?? 'Update Pengiriman').toString(),
      location: (json['location'] ?? '-').toString(),
      note: (json['note'] ?? '').toString(),
      isSafe: json['is_safe'] != false,
      updatedBy: (json['updated_by'] ?? 'Penjual').toString(),
    );
  }
}

class _OrderTrackingSheetContent extends StatefulWidget {
  const _OrderTrackingSheetContent({
    required this.orderId,
    required this.productName,
    required this.status,
    required this.isSeller,
    required this.backendApiUrl,
    this.courier,
    this.trackingNumber,
    this.shippingAddress,
  });

  final String orderId;
  final String productName;
  final String status;
  final bool isSeller;
  final String backendApiUrl;
  final String? courier;
  final String? trackingNumber;
  final String? shippingAddress;

  @override
  State<_OrderTrackingSheetContent> createState() =>
      _OrderTrackingSheetContentState();
}

class _OrderTrackingSheetContentState
    extends State<_OrderTrackingSheetContent> {
  static const _primary = Color(0xFF2563EB);
  static const _navy = Color(0xFF0F2D6B);
  static const _green = Color(0xFF16A34A);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);

  bool _loading = true;
  bool _submitting = false;
  String? _error;
  List<_TrackingEvent> _events = const [];
  String? _courier;
  String? _trackingNumber;
  String? _shippingAddress;
  String _status = '';

  final _statusCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _isSafe = true;

  static const _presets = <(String, String, String)>[
    (
      'Paket dalam perjalanan',
      'Sedang di perjalanan menuju kota tujuan',
      'Kondisi barang aman dan tersegel rapi.',
    ),
    (
      'Transit gudang / kurir lokal',
      'Gudang Sortir Lokal',
      'Paket tiba di titik transit dalam keadaan aman.',
    ),
    (
      'Kurir menuju alamat pembeli',
      'Sekitar lokasi pembeli',
      'Kurir sedang mengantar paket ke alamat penerima. Kondisi aman.',
    ),
    (
      'Paket tiba di tujuan',
      'Alamat Pembeli',
      'Paket sudah sampai dengan aman. Mohon pembeli konfirmasi diterima.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _courier = widget.courier;
    _trackingNumber = widget.trackingNumber;
    _shippingAddress = widget.shippingAddress;
    _status = widget.status.toLowerCase();
    _loadTracking();
  }

  @override
  void dispose() {
    _statusCtrl.dispose();
    _locationCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  String get _endpointPath => widget.isSeller
      ? '/api/v1/penjual/orders/${widget.orderId}/tracking'
      : '/api/v1/pembeli/orders/${widget.orderId}/tracking';

  Future<void> _loadTracking() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = Supabase.instance.client.auth.currentSession?.accessToken;
      if (token == null || token.isEmpty) {
        throw Exception('Sesi login tidak ditemukan.');
      }
      final uri = Uri.parse(widget.backendApiUrl).resolve(_endpointPath);
      final res = await http
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      final decoded = jsonDecode(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded is Map<String, dynamic>) {
        final rawEvents = decoded['events'];
        setState(() {
          _status = (decoded['status'] ?? _status).toString().toLowerCase();
          _courier = decoded['courier']?.toString() ?? _courier;
          _trackingNumber =
              decoded['tracking_number']?.toString() ?? _trackingNumber;
          _shippingAddress =
              decoded['shipping_address']?.toString() ?? _shippingAddress;
          _events = rawEvents is List<dynamic>
              ? rawEvents
                  .whereType<Map<String, dynamic>>()
                  .map(_TrackingEvent.fromJson)
                  .toList(growable: false)
              : const [];
          _loading = false;
        });
      } else {
        final detail =
            decoded is Map<String, dynamic> && decoded['detail'] is String
                ? decoded['detail'] as String
                : 'Gagal memuat pelacakan (HTTP ${res.statusCode}).';
        setState(() {
          _error = detail;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat pelacakan: $e';
        _loading = false;
      });
    }
  }

  Future<void> _submitUpdate() async {
    final title = _statusCtrl.text.trim();
    final loc = _locationCtrl.text.trim();
    if (title.length < 2 || loc.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Status pengiriman dan lokasi saat ini wajib diisi.'),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final token = Supabase.instance.client.auth.currentSession?.accessToken;
      if (token == null || token.isEmpty) {
        throw Exception('Sesi login tidak ditemukan.');
      }
      final uri = Uri.parse(widget.backendApiUrl).resolve(_endpointPath);
      final res = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'status_title': title,
              'location': loc,
              'note': _noteCtrl.text.trim(),
              'is_safe': _isSafe,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (!mounted) return;
      final decoded = jsonDecode(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded is Map<String, dynamic>) {
        final rawEvents = decoded['events'];
        setState(() {
          _events = rawEvents is List<dynamic>
              ? rawEvents
                  .whereType<Map<String, dynamic>>()
                  .map(_TrackingEvent.fromJson)
                  .toList(growable: false)
              : _events;
          _statusCtrl.clear();
          _locationCtrl.clear();
          _noteCtrl.clear();
          _isSafe = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Update lokasi & status aman berhasil dikirim ke pembeli!'),
          ),
        );
      } else {
        final detail =
            decoded is Map<String, dynamic> && decoded['detail'] is String
                ? decoded['detail'] as String
                : 'Gagal menyimpan update (HTTP ${res.statusCode}).';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(detail)),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim update: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  int _stepIndex() {
    return switch (_status) {
      'pending' => 0,
      'processing' => 1,
      'shipped' => 2,
      'completed' => 3,
      _ => 0,
    };
  }

  String _formatTime(DateTime? dt) {
    if (dt == null) return '-';
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/${dt.year} $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final step = _stepIndex();
    final canUpdate =
        widget.isSeller && (_status == 'processing' || _status == 'shipped');

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
            child: Row(
              children: [
                const Icon(Icons.local_shipping_outlined, color: _primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Lacak Pengiriman',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _navy,
                        ),
                      ),
                      Text(
                        widget.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: _muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Muat ulang',
                  onPressed: _loadTracking,
                  icon: const Icon(Icons.refresh, size: 20),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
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
                                onPressed: _loadTracking,
                                child: const Text('Coba Lagi'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(18),
                        children: [
                          // Step Progress ala Shopee
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF4F7FC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _border),
                            ),
                            child: Row(
                              children: [
                                _StepDot(
                                  label: 'Dibayar',
                                  active: step >= 0,
                                ),
                                _StepLine(active: step >= 1),
                                _StepDot(
                                  label: 'Dikemas',
                                  active: step >= 1,
                                ),
                                _StepLine(active: step >= 2),
                                _StepDot(
                                  label: 'Dikirim',
                                  active: step >= 2,
                                ),
                                _StepLine(active: step >= 3),
                                _StepDot(
                                  label: 'Selesai',
                                  active: step >= 3,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Info Kurir & Resi
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.verified_user_outlined,
                                      size: 16,
                                      color: _green,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Kurir: ${(_courier ?? '').isEmpty ? 'Belum diatur' : _courier}  •  Resi: ${(_trackingNumber ?? '').isEmpty ? '-' : _trackingNumber}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: _navy,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if ((_shippingAddress ?? '').isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'Tujuan: $_shippingAddress',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: _muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          // Form Update Lokasi (khusus Penjual)
                          if (canUpdate) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFFBFDBFE),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    'Update Posisi Barang & Konfirmasi Aman',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                      color: _navy,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: _presets
                                        .map(
                                          (p) => ActionChip(
                                            label: Text(
                                              p.$1,
                                              style: const TextStyle(
                                                fontSize: 11,
                                              ),
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                _statusCtrl.text = p.$1;
                                                _locationCtrl.text = p.$2;
                                                _noteCtrl.text = p.$3;
                                                _isSafe = true;
                                              });
                                            },
                                          ),
                                        )
                                        .toList(),
                                  ),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: _statusCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Status Pengiriman',
                                      hintText: 'Contoh: Paket dalam perjalanan',
                                      isDense: true,
                                      filled: true,
                                      fillColor: Colors.white,
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _locationCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Lokasi Barang Saat Ini',
                                      hintText: 'Contoh: Sungailiat / Pangkalpinang',
                                      isDense: true,
                                      filled: true,
                                      fillColor: Colors.white,
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _noteCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Catatan Kondisi Barang (opsional)',
                                      hintText: 'Contoh: Paket aman, estimasi tiba 30 menit',
                                      isDense: true,
                                      filled: true,
                                      fillColor: Colors.white,
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  CheckboxListTile(
                                    value: _isSafe,
                                    contentPadding: EdgeInsets.zero,
                                    controlAffinity:
                                        ListTileControlAffinity.leading,
                                    activeColor: _green,
                                    title: const Text(
                                      'Konfirmasi kondisi barang AMAN',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    onChanged: (v) =>
                                        setState(() => _isSafe = v ?? true),
                                  ),
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: _primary,
                                    ),
                                    onPressed:
                                        _submitting ? null : _submitUpdate,
                                    icon: _submitting
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.add_location_alt_outlined,
                                            size: 18,
                                          ),
                                    label: const Text('Kirim Update Pelacakan'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          const Text(
                            'Riwayat Perjalanan Paket',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: _navy,
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (_events.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _border),
                              ),
                              child: const Text(
                                'Belum ada update titik lokasi pengiriman. Update akan muncul otomatis saat penjual memproses & mengupdate posisi paket.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: _muted,
                                ),
                              ),
                            )
                          else
                            ...List.generate(_events.length, (i) {
                              final ev = _events[i];
                              final isLatest = i == 0;
                              final isLast = i == _events.length - 1;
                              return Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: EdgeInsets.only(
                                  left: 18,
                                  bottom: isLast ? 4 : 18,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    left: BorderSide(
                                      color: isLast
                                          ? Colors.transparent
                                          : const Color(0xFFE2E8F0),
                                      width: 2,
                                    ),
                                  ),
                                ),
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Positioned(
                                      left: isLatest ? -26 : -24,
                                      top: 3,
                                      child: Container(
                                        width: isLatest ? 14 : 10,
                                        height: isLatest ? 14 : 10,
                                        decoration: BoxDecoration(
                                          color: isLatest
                                              ? _green
                                              : const Color(0xFFCBD5E1),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                ev.statusTitle,
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: isLatest
                                                      ? FontWeight.w800
                                                      : FontWeight.w600,
                                                  color: isLatest
                                                      ? _green
                                                      : _navy,
                                                ),
                                              ),
                                            ),
                                            if (ev.isSafe)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFDCFCE7),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: const Text(
                                                  'Aman ✓',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xFF166534),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          'Lokasi: ${ev.location}',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF334155),
                                          ),
                                        ),
                                        if (ev.note.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            ev.note,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: _muted,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 3),
                                        Text(
                                          '${_formatTime(ev.timestamp)} • oleh ${ev.updatedBy}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF94A3B8),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 10,
          backgroundColor:
              active ? const Color(0xFF16A34A) : const Color(0xFFCBD5E1),
          child: const Icon(Icons.check, size: 12, color: Colors.white),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? const Color(0xFF0F2D6B) : const Color(0xFF94A3B8),
          ),
        ),
      ],
    );
  }
}

class _StepLine extends StatelessWidget {
  const _StepLine({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(bottom: 16),
        color: active ? const Color(0xFF16A34A) : const Color(0xFFCBD5E1),
      ),
    );
  }
}
