import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
    this.showDefaultAddress = false,
    this.userId,
    this.canEdit = true,
    this.accentColor = const Color(0xFF2563EB),
    this.extraActions = const [],
    this.onProfileUpdated,
    this.onLogout,
  });

  final String roleLabel;
  final String displayName;
  final String email;
  final String accountStatus;
  final String? avatarUrl;
  final String? phone;
  final String? defaultAddress;
  final bool showDefaultAddress;
  final String? userId;
  final bool canEdit;
  final Color accentColor;
  final List<Widget> extraActions;
  final VoidCallback? onProfileUpdated;
  final Future<void> Function()? onLogout;

  @override
  State<UserProfileView> createState() => _UserProfileViewState();
}

class _UserProfileViewState extends State<UserProfileView> {
  static const _black = Color(0xFF0F2D6B);
  static const _discord = Color(0xFF2563EB);
  static const _ink = Color(0xFF1F2937);
  static const _muted = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);
  static const _softBg = Color(0xFFF4F7FC);

  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _addressCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.displayName);
    _phoneCtrl = TextEditingController(text: widget.phone ?? '');
    _addressCtrl = TextEditingController(text: widget.defaultAddress ?? '');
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
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    final newName = _nameCtrl.text.trim();
    final newPhone = _phoneCtrl.text.trim();
    if (newName.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama lengkap minimal 2 karakter.')),
      );
      return;
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    setState(() => _isSaving = true);
    try {
      await Supabase.instance.client
          .from('profiles')
          .update({
            'full_name': newName,
            'phone': newPhone.isEmpty ? null : newPhone,
          })
          .eq('id', user.id);

      if (widget.showDefaultAddress) {
        await Supabase.instance.client.auth.updateUser(
          UserAttributes(
            data: {
              'full_name': newName,
              'phone': newPhone,
              'default_address': _addressCtrl.text.trim(),
            },
          ),
        );
      }

      if (!mounted) return;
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
    final hasPhoto =
        widget.avatarUrl != null && widget.avatarUrl!.trim().isNotEmpty;
    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        color: const Color(0xFFE5E7EB),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 4),
        boxShadow: const [
          BoxShadow(
            color: Color(0x180F172A),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: hasPhoto
          ? Image.network(
              widget.avatarUrl!.trim(),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Icon(
                Icons.person_rounded,
                size: 46,
                color: Color(0xFF6B7280),
              ),
            )
          : const Icon(
              Icons.person_rounded,
              size: 46,
              color: Color(0xFF6B7280),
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
              // Header Profil Modern dengan Cover Banner Biru Discord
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
                    Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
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
                          bottom: -44,
                          child: _buildDefaultAvatar(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 54),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
                      child: Column(
                        children: [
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
                            backgroundColor: _discord,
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
          borderSide: const BorderSide(color: _discord, width: 1.5),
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
