import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/profile_photo_validator.dart';
import '../../../core/utils/saved_location_loader.dart';
import '../../shared/use_current_location_button.dart';

class AjukanPenjualScreen extends StatefulWidget {
  const AjukanPenjualScreen({super.key});

  @override
  State<AjukanPenjualScreen> createState() => _AjukanPenjualScreenState();
}

class _AjukanPenjualScreenState extends State<AjukanPenjualScreen> {
  final _supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();
  final _namaUsahaCtrl = TextEditingController();
  final _alamatCtrl = TextEditingController();
  final _noHpCtrl = TextEditingController();
  final _deskripsiCtrl = TextEditingController();

  ValidatedProfilePhoto? _storePhoto;
  ValidatedProfilePhoto? _supportDoc;
  String? _photoError;
  String? _docError;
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

  Future<void> _pickImage({required bool isStorePhoto}) async {
    if (_isLoading) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final validated = validateProfilePhoto(
        bytes: bytes,
        fileName: picked.name,
        mimeType: picked.mimeType,
      );
      if (!mounted) return;
      setState(() {
        if (isStorePhoto) {
          _storePhoto = validated;
          _photoError = null;
        } else {
          _supportDoc = validated;
          _docError = null;
        }
      });
    } on ProfilePhotoValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        if (isStorePhoto) {
          _photoError = e.message;
        } else {
          _docError = e.message;
        }
      });
    } catch (e) {
      if (!mounted) return;
      final msg = 'Gagal memilih foto: $e';
      setState(() {
        if (isStorePhoto) {
          _photoError = msg;
        } else {
          _docError = msg;
        }
      });
    }
  }

  String _normalizePhone(String raw) {
    return raw.replaceAll(RegExp(r'[\s\-().+]'), '');
  }

  String? _validatePhone(String? value) {
    final digits = _normalizePhone((value ?? '').trim());
    if (digits.isEmpty) return 'Nomor HP / WhatsApp wajib diisi.';
    if (!RegExp(r'^\d+$').hasMatch(digits)) {
      return 'Nomor HP hanya boleh berisi angka.';
    }
    if (!digits.startsWith('08') && !digits.startsWith('628')) {
      return 'Gunakan nomor aktif Indonesia (diawali 08 atau 628).';
    }
    if (digits.length < 10 || digits.length > 14) {
      return 'Nomor HP harus terdiri dari 10–14 digit.';
    }
    return null;
  }

  Future<String> _uploadVerificationImage({
    required ValidatedProfilePhoto photo,
    required String userId,
    required String prefix,
  }) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final objectPath = '$userId/${prefix}_$ts.${photo.extension}';
    await _supabase.storage.from('seller-applications').uploadBinary(
          objectPath,
          photo.bytes,
          fileOptions: FileOptions(
            contentType: photo.contentType,
            upsert: true,
          ),
        );
    return _supabase.storage
        .from('seller-applications')
        .getPublicUrl(objectPath);
  }

  Future<void> _kirimPengajuan() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    final formValid = _formKey.currentState?.validate() ?? false;
    final missingPhoto = _storePhoto == null;
    if (missingPhoto) {
      setState(() {
        _photoError =
            'Foto tempat usaha atau produk dagangan wajib diunggah.';
      });
    }
    if (!formValid || missingPhoto) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Lengkapi semua data wajib dan unggah foto usaha terlebih dahulu.',
          ),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      String? photoUrl;
      final docUrls = <String>[];

      try {
        photoUrl = await _uploadVerificationImage(
          photo: _storePhoto!,
          userId: user.id,
          prefix: 'store_photo',
        );
        if (_supportDoc != null) {
          final docUrl = await _uploadVerificationImage(
            photo: _supportDoc!,
            userId: user.id,
            prefix: 'support_doc',
          );
          docUrls.add(docUrl);
        }
      } on StorageException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal mengunggah foto usaha (${e.message}). Pastikan migration seller_application_media_migration.sql sudah dijalankan di Supabase.',
            ),
          ),
        );
        return;
      }

      final basePayload = <String, dynamic>{
        'user_id': user.id,
        'business_name': _namaUsahaCtrl.text.trim(),
        'business_category': _kategori,
        'address': _alamatCtrl.text.trim(),
        'phone': _normalizePhone(_noHpCtrl.text.trim()),
        'description': _deskripsiCtrl.text.trim(),
        'status': 'PENDING',
      };
      final fullPayload = <String, dynamic>{
        ...basePayload,
        'photo_url': photoUrl,
        if (docUrls.isNotEmpty) 'document_urls': docUrls,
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
          content: Text(
            'Pengajuan berhasil dikirim! Menunggu verifikasi Admin Nusaniaga.',
          ),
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
    const bg = Color(0xFFF4F7FC);
    const primary = Color(0xFF2563EB);
    const green = Color(0xFF16A34A);
    const greenSoft = Color(0xFFDCFCE7);
    const slate = Color(0xFF1E293B);
    const muted = Color(0xFF64748B);
    const border = Color(0xFFE5E7EB);

    InputDecoration modernInput({
      required String label,
      required String hint,
      required IconData icon,
    }) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: muted, fontSize: 13.5),
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
        prefixIcon: Icon(icon, color: muted, size: 20),
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFDC2626)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.5),
        ),
      );
    }

    Widget buildPhotoPickerBox({
      required String title,
      required String subtitle,
      required ValidatedProfilePhoto? photo,
      required String? errorText,
      required bool isRequired,
      required VoidCallback onPick,
      required VoidCallback onRemove,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: slate,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isRequired
                      ? const Color(0xFFFEE2E2)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isRequired ? 'Wajib' : 'Opsional',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: isRequired
                        ? const Color(0xFFB91C1C)
                        : const Color(0xFF475569),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(subtitle, style: const TextStyle(fontSize: 12, color: muted)),
          const SizedBox(height: 8),
          if (photo != null)
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    photo.bytes,
                    width: double.infinity,
                    height: 170,
                    fit: BoxFit.cover,
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Row(
                    children: [
                      Material(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: _isLoading ? null : onPick,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            child: Text(
                              'Ganti',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Material(
                        color: const Color(0xFFDC2626),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _isLoading ? null : onRemove,
                          child: const Padding(
                            padding: EdgeInsets.all(6),
                            child: Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            )
          else
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _isLoading ? null : onPick,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 22,
                ),
                decoration: BoxDecoration(
                  color: errorText != null
                      ? const Color(0xFFFEF2F2)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: errorText != null
                        ? const Color(0xFFFCA5A5)
                        : const Color(0xFFCBD5E1),
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: errorText != null
                            ? const Color(0xFFFEE2E2)
                            : const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.add_a_photo_outlined,
                        color: errorText != null
                            ? const Color(0xFFDC2626)
                            : primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Klik untuk unggah foto dari galeri',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: slate,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Format JPG, PNG, atau WEBP • Maks. 2 MB',
                      style: TextStyle(fontSize: 11.5, color: muted),
                    ),
                  ],
                ),
              ),
            ),
          if (errorText != null) ...[
            const SizedBox(height: 6),
            Text(
              errorText,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFFDC2626),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      );
    }

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: const Text(
          'Aktifkan Mode Penjual',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        backgroundColor: Colors.white,
        foregroundColor: slate,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFF1F5F9)),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
            children: [
              // Banner Info Buka Toko
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0A0F172A),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: green,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.storefront_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Buka Toko Lokal Anda',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: slate,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                'Lengkapi profil usaha di bawah untuk diverifikasi oleh Admin Nusaniaga.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: muted,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _BenefitChip(
                          icon: Icons.verified_outlined,
                          label: 'Verifikasi Admin',
                        ),
                        _BenefitChip(
                          icon: Icons.groups_outlined,
                          label: 'Jangkau Pembeli Lokal',
                        ),
                        _BenefitChip(
                          icon: Icons.sell_outlined,
                          label: 'Gratis Daftar',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Card 1: Identitas Usaha
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Identitas Usaha',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: slate,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Informasi ini akan tampil pada etalase toko Anda.',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _namaUsahaCtrl,
                      validator: (v) {
                        final txt = (v ?? '').trim();
                        if (txt.length < 3) {
                          return 'Nama usaha minimal 3 karakter.';
                        }
                        return null;
                      },
                      decoration: modernInput(
                        label: 'Nama Usaha / Toko *',
                        hint: 'Contoh: Toko Tani Makmur, UMKM Sumber Rezeki',
                        icon: Icons.store_outlined,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Kategori Usaha',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: slate,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _kategoriList.map((k) {
                        final selected = _kategori == k;
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() => _kategori = k),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFFEFF6FF)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: selected ? primary : border,
                                width: selected ? 1.4 : 1,
                              ),
                            ),
                            child: Text(
                              k,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected ? primary : slate,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _deskripsiCtrl,
                      maxLines: 3,
                      validator: (v) {
                        final txt = (v ?? '').trim();
                        if (txt.length < 15) {
                          return 'Deskripsi usaha minimal 15 karakter agar mudah diverifikasi.';
                        }
                        return null;
                      },
                      decoration: modernInput(
                        label: 'Deskripsi Usaha *',
                        hint:
                            'Ceritakan produk unggulan, kualitas, dan layanan toko Anda...',
                        icon: Icons.description_outlined,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Card 2: Bukti Verifikasi Usaha (Foto Wajib + Dokumen Opsional)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Bukti Verifikasi Usaha',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: slate,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Membantu Admin memastikan usaha Anda asli dan tepercaya.',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    const SizedBox(height: 14),
                    buildPhotoPickerBox(
                      title: 'Foto Tempat Usaha / Produk Dagangan',
                      subtitle:
                          'Foto kios, lapak pasar, kebun, atau stok produk asli Anda.',
                      photo: _storePhoto,
                      errorText: _photoError,
                      isRequired: true,
                      onPick: () => _pickImage(isStorePhoto: true),
                      onRemove: () => setState(() {
                        _storePhoto = null;
                        _photoError = null;
                      }),
                    ),
                    const SizedBox(height: 16),
                    const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    const SizedBox(height: 16),
                    buildPhotoPickerBox(
                      title: 'Dokumen Pendukung (NIB / SKU / Surat UMKM)',
                      subtitle:
                          'Boleh dikosongkan. Melampirkan dokumen mempercepat verifikasi.',
                      photo: _supportDoc,
                      errorText: _docError,
                      isRequired: false,
                      onPick: () => _pickImage(isStorePhoto: false),
                      onRemove: () => setState(() {
                        _supportDoc = null;
                        _docError = null;
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Card 3: Kontak & Lokasi
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Kontak & Lokasi Usaha',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: slate,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Pastikan nomor aktif dan alamat mudah ditemukan pembeli.',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _noHpCtrl,
                      keyboardType: TextInputType.phone,
                      validator: _validatePhone,
                      decoration: modernInput(
                        label: 'Nomor HP / WhatsApp Pemilik *',
                        hint: 'Contoh: 081234567890',
                        icon: Icons.phone_outlined,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _alamatCtrl,
                      maxLines: 2,
                      validator: (v) {
                        final txt = (v ?? '').trim();
                        if (txt.length < 10) {
                          return 'Alamat usaha minimal 10 karakter (cantumkan nama jalan/patokan).';
                        }
                        return null;
                      },
                      decoration: modernInput(
                        label: 'Alamat Usaha *',
                        hint: 'Nama jalan, RT/RW, kelurahan, atau patokan toko',
                        icon: Icons.location_on_outlined,
                      ),
                    ),
                    const SizedBox(height: 10),
                    UseCurrentLocationButton(
                      onLocationPicked: (loc) {
                        setState(() {
                          _alamatCtrl.text = loc.address;
                          _latitude = loc.latitude;
                          _longitude = loc.longitude;
                          _locationUpdatedAt = loc.updatedAt;
                        });
                      },
                    ),
                    if (_latitude != null && _longitude != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: greenSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF86EFAC)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.gps_fixed_rounded,
                              size: 16,
                              color: green,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                [
                                  'GPS: ${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}',
                                  if (_locationUpdatedAt != null)
                                    'Diperbarui ${formatLocationTimestamp(_locationUpdatedAt!)}',
                                ].join(' • '),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF166534),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Tips: Anda dapat menambahkan nama jalan atau patokan di kolom Alamat Usaha agar lebih jelas.',
                        style: TextStyle(fontSize: 11.5, color: muted),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _isLoading ? null : _kirimPengajuan,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    _isLoading ? 'Mengirim Pengajuan...' : 'Kirim Pengajuan',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.shield_outlined, size: 14, color: muted),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Data pengajuan aman dan hanya digunakan untuk verifikasi toko.',
                      style: TextStyle(fontSize: 11.5, color: muted),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BenefitChip extends StatelessWidget {
  const _BenefitChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: const Color(0xFF16A34A)),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
        ],
      ),
    );
  }
}