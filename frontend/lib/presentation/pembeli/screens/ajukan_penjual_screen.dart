import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/saved_location_loader.dart';
import '../../shared/use_current_location_button.dart';

class AjukanPenjualScreen extends StatefulWidget {
  const AjukanPenjualScreen({super.key});

  @override
  State<AjukanPenjualScreen> createState() => _AjukanPenjualScreenState();
}

class _AjukanPenjualScreenState extends State<AjukanPenjualScreen> {
  final _supabase = Supabase.instance.client;
  final _namaUsahaCtrl = TextEditingController();
  final _alamatCtrl = TextEditingController();
  final _noHpCtrl = TextEditingController();
  final _deskripsiCtrl = TextEditingController();

  double? _latitude;
  double? _longitude;
  DateTime? _locationUpdatedAt;
  String _kategori = 'UMKM';
  bool _isLoading = false;

  static const _kategoriList = [
    'Pertanian',
    'Perikanan',
    'UMKM',
    'Kerajinan',
    'Perdagangan',
    'Lainnya',
  ];

  @override
  void initState() {
    super.initState();
    _prefillSavedLocation();
  }

  Future<void> _prefillSavedLocation() async {
    final saved = await loadSavedProfileLocation();
    if (!mounted) return;
    setState(() {
      if (_alamatCtrl.text.trim().isEmpty && saved.address.isNotEmpty) {
        _alamatCtrl.text = saved.address;
      }
      if (_noHpCtrl.text.trim().isEmpty && saved.phone.isNotEmpty) {
        _noHpCtrl.text = saved.phone;
      }
      _latitude ??= saved.latitude;
      _longitude ??= saved.longitude;
      _locationUpdatedAt ??= saved.updatedAt;
    });
  }

  @override
  void dispose() {
    _namaUsahaCtrl.dispose();
    _alamatCtrl.dispose();
    _noHpCtrl.dispose();
    _deskripsiCtrl.dispose();
    super.dispose();
  }

  Future<void> _kirimPengajuan() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    if (_namaUsahaCtrl.text.trim().isEmpty || _alamatCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama usaha dan alamat wajib diisi.')),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final basePayload = <String, dynamic>{
        'user_id': user.id,
        'business_name': _namaUsahaCtrl.text.trim(),
        'business_category': _kategori,
        'address': _alamatCtrl.text.trim(),
        'phone': _noHpCtrl.text.trim(),
        'description': _deskripsiCtrl.text.trim(),
        'status': 'PENDING',
      };
      final fullPayload = <String, dynamic>{
        ...basePayload,
        if (_latitude != null && _longitude != null) ...{
          'latitude': _latitude,
          'longitude': _longitude,
          'location_updated_at': (_locationUpdatedAt ?? DateTime.now())
              .toUtc()
              .toIso8601String(),
        },
      };
      try {
        await _supabase.from('seller_applications').insert(fullPayload);
      } on PostgrestException catch (e) {
        if (e.code == '42703' || e.code == 'PGRST204') {
          await _supabase.from('seller_applications').insert(basePayload);
        } else {
          rethrow;
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pengajuan dikirim (PENDING). Menunggu AI Admin.'),
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim: $e')),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Aktifkan Mode Penjual'),
        backgroundColor: const Color(0xFF456BE8),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _namaUsahaCtrl,
            decoration: const InputDecoration(
              labelText: 'Nama Usaha / Toko',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _kategori,
            decoration: const InputDecoration(
              labelText: 'Kategori Usaha',
              border: OutlineInputBorder(),
            ),
            items: _kategoriList
                .map((k) => DropdownMenuItem(value: k, child: Text(k)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _kategori = v);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _alamatCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Alamat Usaha',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: UseCurrentLocationButton(
              onLocationPicked: (loc) {
                setState(() {
                  _alamatCtrl.text = loc.address;
                  _latitude = loc.latitude;
                  _longitude = loc.longitude;
                  _locationUpdatedAt = loc.updatedAt;
                });
              },
            ),
          ),
          if (_latitude != null && _longitude != null) ...[
            const SizedBox(height: 6),
            Text(
              [
                'Koordinat: ${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}',
                if (_locationUpdatedAt != null)
                  'Diperbarui ${formatLocationTimestamp(_locationUpdatedAt!)}',
              ].join(' • '),
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF059669)),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _noHpCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Nomor HP Pemilik',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _deskripsiCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Deskripsi Usaha',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF456BE8),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _isLoading ? null : _kirimPengajuan,
            child: _isLoading
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text('Kirim Pengajuan'),
          ),
        ],
      ),
    );
  }
}