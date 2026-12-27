import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
      await _supabase.from('seller_applications').insert({
        'user_id': user.id,
        'business_name': _namaUsahaCtrl.text.trim(),
        'business_category': _kategori,
        'address': _alamatCtrl.text.trim(),
        'phone': _noHpCtrl.text.trim(),
        'description': _deskripsiCtrl.text.trim(),
        'status': 'PENDING',
      });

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
            decoration: const InputDecoration(
              labelText: 'Alamat Usaha',
              border: OutlineInputBorder(),
            ),
          ),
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