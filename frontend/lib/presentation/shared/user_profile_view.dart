import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/utils/location_helper.dart';
import '../../core/utils/profile_photo_validator.dart';
import '../../core/utils/saved_location_loader.dart';
import 'use_current_location_button.dart';

class UserProfileView extends StatefulWidget {
  const UserProfileView({
    super.key,
    required this.roleLabel,
    required this.displayName,
    required this.email,
    required this.accountStatus,
    this.avatarUrl,
    this.phone,
    this.defaultAddress,
    this.latitude,
    this.longitude,
    this.locationUpdatedAt,
    this.showDefaultAddress = false,
    this.userId,
    this.canEdit = true,
    this.accentColor = const Color(0xFF2563EB),
    this.extraActions = const [],
    this.onProfileUpdated,
    this.onLogout,
    this.locationHelper,
    this.onPickAvatar,
    this.onUploadAvatar,
    this.onSaveProfile,
  });

  final String roleLabel;
  final String displayName;
  final String email;
  final String accountStatus;
  final String? avatarUrl;
  final String? phone;
  final String? defaultAddress;
  final double? latitude;
  final double? longitude;
  final DateTime? locationUpdatedAt;
  final bool showDefaultAddress;
  final String? userId;
  final bool canEdit;
  final Color accentColor;
  final List<Widget> extraActions;
  final VoidCallback? onProfileUpdated;
  final Future<void> Function()? onLogout;
  final LocationHelper? locationHelper;
  final Future<ValidatedProfilePhoto?> Function()? onPickAvatar;
  final Future<String> Function(ValidatedProfilePhoto photo)? onUploadAvatar;
  final Future<void> Function(
    Map<String, dynamic> profileUpdates,
    Map<String, dynamic> metadataUpdates,
  )?
  onSaveProfile;

  @override
  State<UserProfileView> createState() => _UserProfileViewState();
}

class _UserProfileViewState extends State<UserProfileView> {
  static const _black = Color(0xFF0F2D6B);
  static const _ink = Color(0xFF1F2937);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);
  static const _softBg = Color(0xFFF4F7FC);

  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _addressCtrl;
  double? _latitude;
  double? _longitude;
  DateTime? _locationUpdatedAt;
  ValidatedProfilePhoto? _pendingPhoto;
  String? _photoError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.displayName);
    _phoneCtrl = TextEditingController(text: widget.phone ?? '');
    _addressCtrl = TextEditingController(text: widget.defaultAddress ?? '');
    _latitude = widget.latitude;
    _longitude = widget.longitude;
    _locationUpdatedAt = widget.locationUpdatedAt;
  }

  @override
  void didUpdateWidget(covariant UserProfileView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.displayName != widget.displayName && !_isSaving) {
      _nameCtrl.text = widget.displayName;
    }
    if (oldWidget.phone != widget.phone && !_isSaving) {
      _phoneCtrl.text = widget.phone ?? '';
    }
    if (oldWidget.defaultAddress != widget.defaultAddress && !_isSaving) {
      _addressCtrl.text = widget.defaultAddress ?? '';
    }
    if (!_isSaving &&
        (oldWidget.latitude != widget.latitude ||
            oldWidget.longitude != widget.longitude ||
            oldWidget.locationUpdatedAt != widget.locationUpdatedAt)) {
      _latitude = widget.latitude;
      _longitude = widget.longitude;
      _locationUpdatedAt = widget.locationUpdatedAt;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatarFromGallery() async {
    if (_isSaving) return;
    try {
      ValidatedProfilePhoto? validated;
      if (widget.onPickAvatar != null) {
        validated = await widget.onPickAvatar!();
      } else {
        final picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 1024,
          imageQuality: 85,
        );
        if (picked == null) return;
        final bytes = await picked.readAsBytes();
        validated = validateProfilePhoto(
          bytes: bytes,
          fileName: picked.name,
          mimeType: picked.mimeType,
        );
      }
      if (validated == null || !mounted) return;
      setState(() {
        _pendingPhoto = validated;
        _photoError = null;
      });
    } on ProfilePhotoValidationException catch (e) {
      if (!mounted) return;
      setState(() => _photoError = e.message);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!mounted) return;
      final message = 'Gagal memilih foto profil: $e';
      setState(() => _photoError = message);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  Future<String> _uploadAvatarToStorage(
    ValidatedProfilePhoto photo,
    String userId,
  ) async {
    if (widget.onUploadAvatar != null) {
      return widget.onUploadAvatar!(photo);
    }
    final client = Supabase.instance.client;
    final objectPath = '$userId/avatar.${photo.extension}';
    await client.storage.from('profile-avatars').uploadBinary(
          objectPath,
          photo.bytes,
          fileOptions: FileOptions(
            contentType: photo.contentType,
            upsert: true,
          ),
        );
    final publicUrl = client.storage
        .from('profile-avatars')
        .getPublicUrl(objectPath);
    final version = DateTime.now().millisecondsSinceEpoch;
    return '$publicUrl?v=$version';
  }

  void _onLocationPicked(LocationResult result) {
    setState(() {
      _addressCtrl.text = result.address;
      _latitude = result.latitude;
      _longitude = result.longitude;
      _locationUpdatedAt = result.updatedAt.toLocal();
    });
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text('Lokasi berhasil diisi. Tekan Simpan Perubahan.'),
      ),
    );
  }

  Future<void> _saveProfile() async {
    final newName = _nameCtrl.text.trim();
    final newPhone = _phoneCtrl.text.trim();
    final newAddress = _addressCtrl.text.trim();
    if (newName.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama lengkap minimal 2 karakter.')),
      );
      return;
    }
    if ((_latitude != null || _longitude != null) &&
        !isValidCoordinates(_latitude, _longitude)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Koordinat lokasi tidak valid.')),
      );
      return;
    }

    final useCustomSave = widget.onSaveProfile != null;
    final user = useCustomSave ? null : Supabase.instance.client.auth.currentUser;
    if (!useCustomSave && user == null) return;

    setState(() => _isSaving = true);
    try {
      String? uploadedAvatarUrl;
      if (_pendingPhoto != null) {
        uploadedAvatarUrl = await _uploadAvatarToStorage(
          _pendingPhoto!,
          widget.userId ?? user?.id ?? 'test-user',
        );
      }

      final nowIso = DateTime.now().toUtc().toIso8601String();
      final profileUpdates = <String, dynamic>{
        'full_name': newName,
        'phone': newPhone.isEmpty ? null : newPhone,
        'updated_at': nowIso,
        'avatar_url': ?uploadedAvatarUrl,
        if (widget.showDefaultAddress) ...{
          'default_address': newAddress.isEmpty ? null : newAddress,
          'latitude': _latitude,
          'longitude': _longitude,
          'location_updated_at': _locationUpdatedAt?.toUtc().toIso8601String(),
        },
      };

      final metadataUpdates = <String, dynamic>{
        'full_name': newName,
        'phone': newPhone,
        'avatar_url': ?uploadedAvatarUrl,
        if (widget.showDefaultAddress) ...{
          'default_address': newAddress,
          'latitude': _latitude,
          'longitude': _longitude,
          'location_updated_at': _locationUpdatedAt?.toUtc().toIso8601String(),
        },
      };

      if (useCustomSave) {
        await widget.onSaveProfile!(profileUpdates, metadataUpdates);
      } else {
        final client = Supabase.instance.client;
        try {
          await client
              .from('profiles')
              .update(profileUpdates)
              .eq('id', user!.id);
        } on PostgrestException catch (e) {
          // Fallback jika migrasi kolom lokasi belum dijalankan di Supabase
          if (e.code == '42703' || e.code == 'PGRST204') {
            final coreUpdates = <String, dynamic>{
              'full_name': newName,
              'phone': newPhone.isEmpty ? null : newPhone,
              'avatar_url': ?uploadedAvatarUrl,
            };
            await client
                .from('profiles')
                .update(coreUpdates)
                .eq('id', user!.id);
          } else {
            rethrow;
          }
        }

        await client.auth.updateUser(UserAttributes(data: metadataUpdates));
      }

      if (!mounted) return;
      setState(() {
        _pendingPhoto = null;
        _photoError = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil berhasil diperbarui.')),
      );
      widget.onProfileUpdated?.call();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan profil: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildDefaultAvatar() {
    final hasRemotePhoto =
        widget.avatarUrl != null && widget.avatarUrl!.trim().isNotEmpty;
    final hasPendingPhoto = _pendingPhoto != null;

    return SizedBox(
      width: 98,
      height: 98,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 92,
            height: 92,
            padding: EdgeInsets.all(hasPendingPhoto ? 3 : 4),
            decoration: BoxDecoration(
              color: hasPendingPhoto ? widget.accentColor : Colors.white,
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x180F172A),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: ClipOval(
              child: SizedBox.expand(
                child: ColoredBox(
                  color: const Color(0xFFE5E7EB),
                  child: hasPendingPhoto
                      ? Image.memory(
                          _pendingPhoto!.bytes,
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                        )
                      : hasRemotePhoto
                      ? Image.network(
                          widget.avatarUrl!.trim(),
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                          errorBuilder: (_, _, _) => const Center(
                            child: Icon(
                              Icons.person_rounded,
                              size: 46,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        )
                      : const Center(
                          child: Icon(
                            Icons.person_rounded,
                            size: 46,
                            color: Color(0xFF6B7280),
                          ),
                        ),
                ),
              ),
            ),
          ),
          if (widget.canEdit)
            Positioned(
              right: 0,
              bottom: 0,
              child: Material(
                color: widget.accentColor,
                shape: const CircleBorder(),
                elevation: 2,
                child: InkWell(
                  key: const Key('profile_photo_camera_button'),
                  customBorder: const CircleBorder(),
                  onTap: _isSaving ? null : _pickAvatarFromGallery,
                  child: const Padding(
                    padding: EdgeInsets.all(7),
                    child: Icon(
                      Icons.camera_alt_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPhotoStatusFeedback() {
    final hasPendingPhoto = _pendingPhoto != null;
    if (!hasPendingPhoto && _photoError == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          if (hasPendingPhoto)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.visibility_outlined,
                    size: 13,
                    color: Color(0xFF2563EB),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'Preview foto baru (belum disimpan)',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF1D4ED8),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: _isSaving
                        ? null
                        : () => setState(() => _pendingPhoto = null),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                ],
              ),
            ),
          if (_photoError != null) ...[
            const SizedBox(height: 6),
            Text(
              _photoError!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFFB91C1C),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isActive = widget.accountStatus.toUpperCase() == 'ACTIVE';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Profil Modern dengan Cover Banner Biru
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _border),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0A0F172A),
                      blurRadius: 16,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    SizedBox(
                      height: 126,
                      width: double.infinity,
                      child: Stack(
                        alignment: Alignment.topCenter,
                        children: [
                          Container(
                            height: 76,
                            width: double.infinity,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 0,
                            child: _buildDefaultAvatar(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
                      child: Column(
                        children: [
                          _buildPhotoStatusFeedback(),
                          Text(
                            widget.displayName,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: _black,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.email.isEmpty ? '-' : widget.email,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: _muted, fontSize: 13.5),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _MonoBadge(label: widget.roleLabel, filled: true),
                              _MonoBadge(
                                label: isActive
                                    ? 'Akun Aktif'
                                    : widget.accountStatus,
                                filled: false,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Detail Akun
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Informasi Pribadi',
                      style: TextStyle(
                        color: _black,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Kelola data identitas dan kontak akun Anda.',
                      style: TextStyle(color: _muted, fontSize: 12.5),
                    ),
                    const SizedBox(height: 16),
                    if (widget.canEdit) ...[
                      _buildInput(
                        controller: _nameCtrl,
                        label: 'Nama Lengkap',
                        icon: Icons.person_outline_rounded,
                      ),
                      const SizedBox(height: 12),
                      _buildInput(
                        controller: _phoneCtrl,
                        label: 'Nomor HP / WhatsApp',
                        hint: 'Contoh: 081234567890',
                        icon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                      ),
                      if (widget.showDefaultAddress) ...[
                        const SizedBox(height: 12),
                        _buildInput(
                          controller: _addressCtrl,
                          label: 'Alamat Pengiriman Default',
                          hint: 'Otomatis terisi saat pesan produk',
                          icon: Icons.location_on_outlined,
                          maxLines: 2,
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: UseCurrentLocationButton(
                            helper: widget.locationHelper,
                            onLocationPicked: _onLocationPicked,
                          ),
                        ),
                        if (_latitude != null && _longitude != null) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _border),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.gps_fixed_rounded,
                                  size: 15,
                                  color: Color(0xFF059669),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    [
                                      'Koordinat: ${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}',
                                      if (_locationUpdatedAt != null)
                                        'Diperbarui ${formatLocationTimestamp(_locationUpdatedAt!)}',
                                    ].join(' • '),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: _muted,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Hapus koordinat',
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: _muted,
                                  ),
                                  onPressed: () => setState(() {
                                    _latitude = null;
                                    _longitude = null;
                                    _locationUpdatedAt = null;
                                  }),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 14),
                      const Divider(color: _border, height: 1),
                      const SizedBox(height: 10),
                      _InfoRow(label: 'Email', value: widget.email),
                      _InfoRow(label: 'Peran', value: widget.roleLabel),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 48,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _isSaving ? null : _saveProfile,
                          child: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Simpan Perubahan',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                        ),
                      ),
                    ] else ...[
                      _InfoRow(label: 'Nama', value: widget.displayName),
                      _InfoRow(label: 'Email', value: widget.email),
                      _InfoRow(label: 'Peran', value: widget.roleLabel),
                      _InfoRow(label: 'Status Akun', value: widget.accountStatus),
                      if (widget.userId != null && widget.userId!.isNotEmpty)
                        _InfoRow(label: 'ID Akun', value: widget.userId!),
                    ],
                  ],
                ),
              ),
              if (widget.extraActions.isNotEmpty) ...[
                const SizedBox(height: 16),
                ...widget.extraActions,
              ],
              if (widget.onLogout != null) ...[
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _black,
                      side: const BorderSide(color: Color(0xFFD1D5DB)),
                      backgroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: widget.onLogout,
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text(
                      'Keluar dari Akun',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInput({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      style: const TextStyle(color: _ink, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: _muted),
        prefixIcon: Icon(icon, size: 20, color: _muted),
        filled: true,
        fillColor: _softBg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5),
        ),
      ),
    );
  }
}

class _MonoBadge extends StatelessWidget {
  const _MonoBadge({required this.label, required this.filled});

  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: filled ? const Color(0xFF2563EB) : const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(20),
        border: filled ? null : Border.all(color: const Color(0xFFDBEAFE)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: filled ? Colors.white : const Color(0xFF374151),
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(
                color: _UserProfileViewState._muted,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '-' : value,
              style: const TextStyle(
                color: _UserProfileViewState._black,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
