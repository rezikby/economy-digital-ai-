part of '../screens/superadmin_users_screen.dart';

// ============================================================================
// VIEW
// ============================================================================
class _SuperAdminUsersView extends StatefulWidget {
  const _SuperAdminUsersView({required this.controller});

  final AdminUsersController controller;

  @override
  State<_SuperAdminUsersView> createState() => _SuperAdminUsersViewState();
}

class _SuperAdminUsersViewState extends State<_SuperAdminUsersView> {
  late final TextEditingController _searchController;

  AdminUsersController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: _controller.search);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _editUser(AdminUser user) async {
    final update =
        await showDialog<({String fullName, String? phone, String role})>(
          context: context,
          builder: (_) => _EditUserDialog(user: user),
        );
    if (update == null || !mounted) return;
    try {
      await _controller.updateUser(
        userId: user.id,
        fullName: update.fullName,
        phone: update.phone,
        role: update.role,
      );
      if (mounted) _showMessage('Perubahan akun berhasil disimpan.');
    } on AdminUsersApiException catch (error) {
      if (mounted) _showMessage(error.message, isError: true);
    } on FormatException {
      if (mounted) _showMessage('Respons backend tidak valid.', isError: true);
    }
  }

  Future<void> _showUserDetails(AdminUser user) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _AdminUserDetailsDialog(
        user: user,
        loadDetails: _controller.fetchUserDetails,
      ),
    );
  }

  Future<void> _confirmDelete(AdminUser user) async {
    final confirmed = await _confirmPermanentDelete(1);
    if (confirmed != true || !mounted) return;
    try {
      await _controller.deleteUser(user.id);
      if (mounted) {
        _showMessage('Akun ${_displayName(user)} berhasil dihapus permanen.');
      }
    } on AdminUsersApiException catch (error) {
      if (mounted) _showMessage(error.message, isError: true);
    } on FormatException {
      if (mounted) _showMessage('Respons backend tidak valid.', isError: true);
    }
  }

  Future<void> _confirmBulkDelete() async {
    final count = _controller.selectedIds.length;
    if (count == 0) return;
    final confirmed = await _confirmPermanentDelete(count);
    if (confirmed != true || !mounted) return;
    try {
      final result = await _controller.deleteSelectedUsers();
      if (mounted) {
        _showMessage(
          result.errorMessage ??
              '${result.deletedIds.length} akun berhasil dihapus permanen.',
          isError: result.errorMessage != null,
        );
      }
    } on AdminUsersApiException catch (error) {
      if (mounted) _showMessage(error.message, isError: true);
    } on FormatException {
      if (mounted) _showMessage('Respons backend tidak valid.', isError: true);
    }
  }

  Future<void> _exportUsers(_UsersExportFormat format) async {
    try {
      final bytes = await _controller.exportUsers(format.extension);
      await FileSaver.instance.saveFile(
        name: 'daftar-pengguna-${DateTime.now().millisecondsSinceEpoch}',
        bytes: bytes,
        fileExtension: format.extension,
        mimeType: format.mimeType,
      );
      if (mounted) _showMessage('File ${format.label} berhasil diunduh.');
    } on AdminUsersApiException catch (error) {
      if (mounted) _showMessage(error.message, isError: true);
    } on FormatException {
      if (mounted) {
        _showMessage('File ekspor dari backend tidak valid.', isError: true);
      }
    } on PlatformException catch (error) {
      if (mounted) {
        _showMessage(
          error.message ?? 'File tidak dapat disimpan pada perangkat ini.',
          isError: true,
        );
      }
    } on UnsupportedError catch (error) {
      if (mounted) {
        _showMessage(error.message ?? 'Format tidak didukung.', isError: true);
      }
    }
  }

  Future<bool?> _confirmPermanentDelete(int count) {
    final isBulk = count > 1;
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus akun secara permanen?'),
        content: Text(
          isBulk
              ? '$count akun yang dipilih pada halaman ini akan dihapus dari '
                    'Supabase Auth dan profilnya. Tindakan ini tidak dapat '
                    'dibatalkan.'
              : 'Akun ini akan dihapus dari Supabase Auth beserta profilnya. '
                    'Tindakan ini tidak dapat dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _usersDanger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus permanen'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? _usersDanger : _usersPrimary,
        ),
      );
  }

  // ==========================================================================
  // BUILD — gaya "Good Table"
  // ==========================================================================
  @override
  Widget build(BuildContext context) {
    final page = _controller.page;
    final selectedCount = _controller.selectedIds.length;
    if (page != null) {
      AdminSearchIndexScope.update(context, 'Pengguna', [
        for (final user in page.items)
          AdminSearchEntry(
            section: 'Pengguna',
            title: user.fullName.isEmpty ? user.email : user.fullName,
            subtitle: '${user.email} · ${user.accountStatus}',
            searchableValues: [
              user.id,
              user.phone,
              if (user.isBuyer) 'Buyer',
              if (user.isSeller) 'Seller',
            ],
          ),
      ]);
    }

    return Container(
      color: _usersSurface,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Title
            const Text(
              'Pengguna',
              style: TextStyle(
                color: _usersText,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'Kelola akun Buyer dan Seller.',
              style: TextStyle(color: _usersSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),

            // Card wrapper
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: _usersCard,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: _usersBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ---- TABS ----
                    _UsersTabs(
                      role: _controller.role,
                      onChanged: _controller.selectRole,
                    ),
                    const Divider(height: 1, color: _usersBorder),

                    // ---- ACTION BAR ----
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final actions = [
                            _ToolButton(
                              icon: Icons.check_circle_outline,
                              label: 'Ekspor CSV',
                              color: _usersPrimary,
                              onTap: _controller.isExporting
                                  ? null
                                  : () => _exportUsers(_UsersExportFormat.csv),
                            ),
                            _ToolButton(
                              icon: Icons.description_outlined,
                              label: 'Ekspor PDF',
                              color: _usersPrimary,
                              onTap: _controller.isExporting
                                  ? null
                                  : () => _exportUsers(_UsersExportFormat.pdf),
                            ),
                            _ToolButton(
                              icon: Icons.table_chart_outlined,
                              label: 'Ekspor DOCX',
                              color: _usersPrimary,
                              onTap: _controller.isExporting
                                  ? null
                                  : () => _exportUsers(_UsersExportFormat.docx),
                            ),
                            _ToolButton(
                              icon: Icons.delete_outline,
                              label: 'Hapus',
                              color: _usersDanger,
                              onTap:
                                  selectedCount == 0 || _controller.isMutating
                                  ? null
                                  : _confirmBulkDelete,
                            ),
                          ];
                          final search = _SearchBox(
                            controller: _searchController,
                            enabled:
                                !_controller.isMutating &&
                                !_controller.isExporting,
                            onChanged: _controller.updateSearch,
                            width: constraints.maxWidth < 240
                                ? constraints.maxWidth
                                : 240,
                          );

                          if (constraints.maxWidth < 900) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: actions,
                                ),
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: search,
                                ),
                              ],
                            );
                          }

                          return Row(
                            children: [
                              for (
                                var index = 0;
                                index < actions.length;
                                index++
                              ) ...[
                                if (index > 0) const SizedBox(width: 8),
                                actions[index],
                              ],
                              const Spacer(),
                              search,
                            ],
                          );
                        },
                      ),
                    ),

                    // ---- RESULT COUNT ----
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Row(
                        children: [
                          const Spacer(),
                          if (page != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${page.total}',
                                  style: const TextStyle(
                                    color: _usersText,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Text(
                                  'akun',
                                  style: TextStyle(
                                    color: _usersSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),

                    // ---- CONTENT ----
                    if (_controller.isLoading && page == null)
                      const Expanded(
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_controller.errorMessage != null && page == null)
                      Expanded(
                        child: _UsersError(
                          message: _controller.errorMessage!,
                          onRetry: _controller.loadUsers,
                        ),
                      )
                    else if (page == null || page.items.isEmpty)
                      Expanded(
                        child: Center(
                          child: Text(
                            _controller.errorMessage ??
                                (_controller.search.isEmpty
                                    ? 'Belum ada akun Buyer atau Seller.'
                                    : 'Tidak ada akun yang cocok dengan pencarian.'),
                            style: const TextStyle(color: _usersSecondary),
                          ),
                        ),
                      )
                    else ...[
                      if (_controller.errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: _UsersInlineError(
                            message: _controller.errorMessage!,
                          ),
                        ),
                      if (_controller.isLoading || _controller.isMutating)
                        const LinearProgressIndicator(minHeight: 2),
                      Expanded(
                        child: SingleChildScrollView(
                          child: _AdminUsersTable(
                            users: page.items,
                            selectedIds: _controller.selectedIds,
                            enabled: !_controller.isMutating,
                            onToggleUser: _controller.toggleUser,
                            onTogglePage: _controller.togglePageSelection,
                            onEdit: _editUser,
                            onDelete: _confirmDelete,
                            onDetails: _showUserDetails,
                          ),
                        ),
                      ),
                      const Divider(height: 1, color: _usersBorder),
                      _UsersPagination(
                        page: page,
                        offset: _controller.offset,
                        pageSize: AdminUsersController.pageSize,
                        onPrevious:
                            _controller.isLoading || _controller.isMutating
                            ? null
                            : _controller.loadPreviousPage,
                        onNext:
                            _controller.isLoading ||
                                _controller.isMutating ||
                                _controller.offset +
                                        AdminUsersController.pageSize >=
                                    page.total
                            ? null
                            : _controller.loadNextPage,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// EDIT DIALOG
// ============================================================================
class _EditUserDialog extends StatefulWidget {
  const _EditUserDialog({required this.user});

  final AdminUser user;

  @override
  State<_EditUserDialog> createState() => _EditUserDialogState();
}

class _EditUserDialogState extends State<_EditUserDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late String _selectedRole;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.user.fullName);
    _phoneController = TextEditingController(text: widget.user.phone ?? '');
    _selectedRole = widget.user.isSeller ? 'seller' : 'buyer';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit akun pengguna'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                autofocus: true,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Nama lengkap'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Nama tidak boleh kosong.'
                    : null,
              ),
              TextFormField(
                controller: _phoneController,
                maxLength: 40,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Nomor telepon'),
              ),
              DropdownButtonFormField<String>(
                initialValue: _selectedRole,
                decoration: const InputDecoration(labelText: 'Role'),
                items: const [
                  DropdownMenuItem(value: 'buyer', child: Text('Buyer')),
                  DropdownMenuItem(value: 'seller', child: Text('Seller')),
                ],
                onChanged: (role) {
                  if (role != null) setState(() => _selectedRole = role);
                },
              ),
              if (widget.user.isSeller && _selectedRole == 'buyer')
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Seller kehilangan akses mengelola produk. Produk dan '
                    'pesanan yang ada tidak dihapus.',
                    style: TextStyle(color: _usersSecondary),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            final phone = _phoneController.text.trim();
            Navigator.pop(context, (
              fullName: _nameController.text.trim(),
              phone: phone.isEmpty ? null : phone,
              role: _selectedRole,
            ));
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

// ============================================================================
// HELPERS
// ============================================================================
String _displayName(AdminUser user) {
  final name = user.fullName.trim();
  if (name.isNotEmpty) return name;
  if (user.email.isNotEmpty) return user.email.split('@').first;
  return 'Nama belum diisi';
}

String _formatCreatedAt(DateTime? date) {
  if (date == null) return '—';
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  return '$day/$month/${local.year}';
}

enum _UsersExportFormat {
  pdf('PDF', 'pdf', MimeType.pdf, Icons.picture_as_pdf_outlined),
  docx('DOCX', 'docx', MimeType.microsoftWord, Icons.description_outlined),
  csv('CSV', 'csv', MimeType.csv, Icons.table_chart_outlined);

  const _UsersExportFormat(
    this.label,
    this.extension,
    this.mimeType,
    this.icon,
  );

  final String label;
  final String extension;
  final MimeType mimeType;
  final IconData icon;
}

// ============================================================================
// TABS (Role)
// ============================================================================
class _UsersTabs extends StatelessWidget {
  const _UsersTabs({required this.role, required this.onChanged});

  final String role;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final tabs = [('all', 'All'), ('buyer', 'Buyer'), ('seller', 'Seller')];
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(5)),
      ),
      child: Row(
        children: tabs.map((t) {
          final (value, label) = t;
          final active = value == role;
          return GestureDetector(
            onTap: () => onChanged(value),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: active ? _usersPrimary : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: active ? _usersPrimary : _usersSecondary,
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ============================================================================
// TOOL BUTTON (pill outline)
// ============================================================================
class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: enabled ? _usersBorder : _usersBorder.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: enabled ? color : _usersSecondary.withValues(alpha: 0.4),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: enabled
                    ? _usersText
                    : _usersSecondary.withValues(alpha: 0.5),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// SEARCH BOX
// ============================================================================
class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.controller,
    required this.enabled,
    required this.onChanged,
    required this.width,
  });

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 34,
      child: TextField(
        controller: controller,
        enabled: enabled,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 13, color: _usersText),
        decoration: InputDecoration(
          hintText: 'Cari nama atau email...',
          hintStyle: const TextStyle(color: _usersSecondary, fontSize: 13),
          prefixIcon: const Icon(
            Icons.search,
            size: 16,
            color: _usersSecondary,
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 34),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          filled: true,
          fillColor: _usersCard,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: _usersBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: _usersBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: _usersPrimary, width: 1.2),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// INLINE ERROR & FULL ERROR
// ============================================================================
class _UsersInlineError extends StatelessWidget {
  const _UsersInlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _usersDangerLight,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 16, color: _usersDanger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: _usersDanger, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _UsersError extends StatelessWidget {
  const _UsersError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _usersSecondary, fontSize: 14),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    );
  }
}

// ============================================================================
// PAGINATION
// ============================================================================
class _UsersPagination extends StatelessWidget {
  const _UsersPagination({
    required this.page,
    required this.offset,
    required this.pageSize,
    required this.onPrevious,
    required this.onNext,
  });

  final AdminUsersPageData page;
  final int offset;
  final int pageSize;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final start = page.items.isEmpty ? 0 : offset + 1;
    final end = offset + page.items.length;
    final total = page.total;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Text(
            page.items.isEmpty
                ? 'Tidak ada data'
                : 'Menampilkan $start–$end dari $total',
            style: const TextStyle(color: _usersSecondary, fontSize: 12),
          ),
          const Spacer(),
          _PaginationButton(
            icon: Icons.chevron_left_rounded,
            label: 'Sebelumnya',
            onPressed: onPrevious,
          ),
          const SizedBox(width: 6),
          _PaginationButton(
            icon: Icons.chevron_right_rounded,
            label: 'Berikutnya',
            iconAfter: true,
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

class _PaginationButton extends StatelessWidget {
  const _PaginationButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.iconAfter = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool iconAfter;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: _usersText,
        disabledForegroundColor: _usersSecondary.withValues(alpha: 0.4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!iconAfter) Icon(icon, size: 16),
          if (!iconAfter) const SizedBox(width: 2),
          Text(label),
          if (iconAfter) const SizedBox(width: 2),
          if (iconAfter) Icon(icon, size: 16),
        ],
      ),
    );
  }
}

// ============================================================================
// TABLE
// ============================================================================
class _AdminUsersTable extends StatelessWidget {
  const _AdminUsersTable({
    required this.users,
    required this.selectedIds,
    required this.enabled,
    required this.onToggleUser,
    required this.onTogglePage,
    required this.onEdit,
    required this.onDelete,
    required this.onDetails,
  });

  final List<AdminUser> users;
  final Set<String> selectedIds;
  final bool enabled;
  final void Function(String userId, bool selected) onToggleUser;
  final void Function(List<AdminUser> users, bool selected) onTogglePage;
  final void Function(AdminUser user) onEdit;
  final void Function(AdminUser user) onDelete;
  final void Function(AdminUser user) onDetails;

  @override
  Widget build(BuildContext context) {
    final allSelected =
        users.isNotEmpty && users.every((u) => selectedIds.contains(u.id));
    final someSelected =
        users.any((u) => selectedIds.contains(u.id)) && !allSelected;

    return Column(
      children: [
        // Header row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _usersBorder)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: Checkbox(
                  value: someSelected ? null : allSelected,
                  tristate: true,
                  onChanged: enabled
                      ? (selected) => onTogglePage(users, selected ?? false)
                      : null,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                  side: const BorderSide(color: _usersBorder, width: 1.5),
                  activeColor: _usersPrimary,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: 12),
              const SizedBox(width: 46),
              const Expanded(
                flex: 3,
                child: _HeaderCell(label: 'Pengguna', showSortIcon: true),
              ),
              const Expanded(flex: 2, child: _HeaderCell(label: 'Kontak')),
              const Expanded(
                flex: 2,
                child: _HeaderCell(label: 'Tipe & status'),
              ),
              const SizedBox(
                width: 144,
                child: Text(
                  'Aksi',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: _usersSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        // Rows
        ...users.asMap().entries.map((entry) {
          final user = entry.value;
          final isSelected = selectedIds.contains(user.id);
          final isLast = entry.key == users.length - 1;

          return _UserRow(
            user: user,
            isSelected: isSelected,
            enabled: enabled,
            isLast: isLast,
            onToggle: (selected) => onToggleUser(user.id, selected),
            onEdit: () => onEdit(user),
            onDelete: () => onDelete(user),
            onDetails: () => onDetails(user),
          );
        }),
      ],
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({required this.label, this.showSortIcon = false});

  final String label;
  final bool showSortIcon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _usersText,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (showSortIcon) ...[
          const SizedBox(width: 4),
          const Icon(Icons.unfold_more, size: 13, color: _usersSecondary),
        ],
      ],
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.isSelected,
    required this.enabled,
    required this.isLast,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
    required this.onDetails,
  });

  final AdminUser user;
  final bool isSelected;
  final bool enabled;
  final bool isLast;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isSelected ? _usersPrimaryLight : null,
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: _usersBorder, width: 0.5)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: Checkbox(
              value: isSelected,
              onChanged: enabled
                  ? (selected) => onToggle(selected ?? false)
                  : null,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              side: const BorderSide(color: _usersBorder, width: 1.5),
              activeColor: _usersPrimary,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 12),
          _UserAvatar(user: user),
          const SizedBox(width: 10),
          // User info
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _displayName(user),
                  style: const TextStyle(
                    color: _usersText,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  _formatCreatedAt(user.createdAt),
                  style: const TextStyle(color: _usersSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
          // Contact
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.email.isEmpty ? '—' : user.email,
                  style: const TextStyle(color: _usersText, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
                if (user.phone != null && user.phone!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    user.phone!,
                    style: const TextStyle(
                      color: _usersSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Type & status
          Expanded(
            flex: 2,
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (user.isBuyer) const _TypeText(label: 'Buyer'),
                if (user.isSeller) const _TypeText(label: 'Seller'),
                _StatusPill(status: user.accountStatus),
              ],
            ),
          ),
          // Actions
          SizedBox(
            width: 144,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _ActionIcon(
                  icon: Icons.visibility_outlined,
                  tooltip: 'Detail akun',
                  onPressed: onDetails,
                  color: _usersPrimary,
                ),
                _ActionIcon(
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit akun',
                  onPressed: enabled ? onEdit : null,
                  color: _usersSecondary,
                ),
                _ActionIcon(
                  icon: Icons.delete_outline,
                  tooltip: 'Hapus akun',
                  onPressed: enabled ? onDelete : null,
                  color: _usersDanger,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UserAvatar extends StatelessWidget {
  const _UserAvatar({required this.user});

  final AdminUser user;

  @override
  Widget build(BuildContext context) {
    final avatarUrl = user.avatarUrl?.trim();
    final initials = _userInitials(_displayName(user));
    final fallback = _UserInitialsAvatar(initials: initials);
    if (avatarUrl == null || avatarUrl.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: 36,
        height: 36,
        child: Image.network(
          avatarUrl,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => fallback,
        ),
      ),
    );
  }
}

class _UserInitialsAvatar extends StatelessWidget {
  const _UserInitialsAvatar({required this.initials});

  final String initials;

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: _usersPrimaryLight,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Text(
      initials,
      style: const TextStyle(
        color: _usersPrimary,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

String _userInitials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .take(2);
  return parts.map((part) => part.substring(0, 1).toUpperCase()).join();
}

class _TypeText extends StatelessWidget {
  const _TypeText({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: _usersSecondary,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final lower = status.toLowerCase();
    final isActive = lower == 'active' || lower == 'aktif';
    final fg = isActive ? _usersSuccess : _usersSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Text(
        status,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w500),
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        color: color ?? _usersSecondary,
        disabledColor: _usersSecondary.withValues(alpha: 0.3),
        splashRadius: 16,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      ),
    );
  }
}

// ============================================================================
// DETAIL LINE
// ============================================================================
class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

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
            width: 110,
            child: Text(
              label,
              style: const TextStyle(color: _usersSecondary, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: _usersText, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminUserDetailsDialog extends StatefulWidget {
  const _AdminUserDetailsDialog({
    required this.user,
    required this.loadDetails,
  });

  final AdminUser user;
  final Future<AdminUserDetails> Function(String userId) loadDetails;

  @override
  State<_AdminUserDetailsDialog> createState() =>
      _AdminUserDetailsDialogState();
}

class _AdminUserDetailsDialogState extends State<_AdminUserDetailsDialog> {
  late Future<AdminUserDetails> _detailsFuture;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  void _loadDetails() {
    _detailsFuture = widget.loadDetails(widget.user.id);
  }

  void _retry() {
    setState(_loadDetails);
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: SizedBox(
          width: screenSize.width * 0.92,
          height: screenSize.height * 0.84,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Detail akun pengguna',
                            style: TextStyle(
                              color: _usersText,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            _displayName(widget.user),
                            style: const TextStyle(
                              color: _usersSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup detail akun',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: _usersBorder),
              Expanded(
                child: FutureBuilder<AdminUserDetails>(
                  future: _detailsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      final error = snapshot.error;
                      final message = error is AdminUsersApiException
                          ? error.message
                          : error is FormatException
                          ? 'Respons detail pengguna tidak valid.'
                          : 'Detail pengguna gagal dimuat.';
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                message,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: _usersDanger),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                onPressed: _retry,
                                child: const Text('Coba lagi'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    final details = snapshot.data;
                    if (details == null) {
                      return const Center(
                        child: Text('Detail akun tidak tersedia.'),
                      );
                    }
                    return _buildDetails(details);
                  },
                ),
              ),
              const Divider(height: 1, color: _usersBorder),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Tutup'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetails(AdminUserDetails details) {
    final profile = details.profile;
    final profileFields = <MapEntry<String, String>>[
      MapEntry('ID akun', _detailValue(profile['id'])),
      MapEntry('Nama lengkap', _detailValue(profile['full_name'])),
      MapEntry('Nama profil', _detailValue(profile['name'])),
      MapEntry('Email', _detailValue(profile['email'])),
      MapEntry('Telepon', _detailValue(profile['phone'])),
      MapEntry('Foto profil', _detailValue(profile['avatar_url'])),
      MapEntry('Status akun', _detailValue(profile['account_status'])),
      MapEntry('Role', _detailValue(profile['role'])),
      MapEntry('Buyer', _detailValue(profile['is_buyer'])),
      MapEntry('Seller', _detailValue(profile['is_seller'])),
      MapEntry('Super Admin', _detailValue(profile['is_superadmin'])),
      MapEntry('Dibuat', _detailValue(profile['created_at'], 'created_at')),
      MapEntry('Diperbarui', _detailValue(profile['updated_at'], 'updated_at')),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _detailsSection(
            title: 'Informasi akun (profiles)',
            children: profileFields
                .map(
                  (field) => _DetailLine(label: field.key, value: field.value),
                )
                .toList(growable: false),
          ),
          _recordSection(
            title: 'Bisnis (${details.businesses.length})',
            records: details.businesses,
            emptyMessage: 'Belum ada data bisnis untuk akun ini.',
            titleFor: (record) => _detailValue(record['name']),
            subtitleFor: (record) =>
                _summaryValues([record['business_category'], record['status']]),
          ),
          _recordSection(
            title: 'Produk (${details.totalProducts})',
            records: details.products,
            total: details.totalProducts,
            emptyMessage: 'Belum ada produk untuk akun ini.',
            titleFor: (record) => _detailValue(record['name']),
            subtitleFor: (record) => _summaryValues([
              if (record['price'] != null) 'Harga ${record['price']}',
              if (record['stock'] != null) 'Stok ${record['stock']}',
              record['status'],
            ]),
          ),
          _recordSection(
            title:
                'Riwayat pengajuan Seller (${details.sellerApplications.length})',
            records: details.sellerApplications,
            emptyMessage: 'Belum ada pengajuan Seller untuk akun ini.',
            titleFor: (record) => _detailValue(record['business_name']),
            subtitleFor: (record) =>
                _summaryValues([record['business_category'], record['status']]),
          ),
          _recordSection(
            title: 'Pesanan sebagai Seller (${details.totalOrders})',
            records: details.orders,
            total: details.totalOrders,
            emptyMessage: 'Belum ada pesanan untuk bisnis akun ini.',
            titleFor: (record) =>
                _detailValue(record['order_number'] ?? record['product_name']),
            subtitleFor: (record) => _summaryValues([
              record['status'],
              if (record['total_amount'] != null)
                'Total ${record['total_amount']}',
            ]),
          ),
        ],
      ),
    );
  }

  Widget _detailsSection({
    required String title,
    required List<Widget> children,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DetailsSectionTitle(title: title),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: _usersBorder),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  Widget _recordSection({
    required String title,
    required List<Map<String, dynamic>> records,
    required String emptyMessage,
    required String Function(Map<String, dynamic>) titleFor,
    required String Function(Map<String, dynamic>) subtitleFor,
    int? total,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DetailsSectionTitle(title: title),
          if (records.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                emptyMessage,
                style: const TextStyle(color: _usersSecondary, fontSize: 12),
              ),
            )
          else
            ...records.map(
              (record) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    side: const BorderSide(color: _usersBorder),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    title: Text(
                      titleFor(record),
                      style: const TextStyle(
                        color: _usersText,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      subtitleFor(record),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _usersSecondary,
                        fontSize: 11,
                      ),
                    ),
                    children: [
                      ...record.entries.map(
                        (field) => _DetailLine(
                          label: _detailFieldLabel(field.key),
                          value: _detailValue(field.value, field.key),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (total != null && total > records.length)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Menampilkan ${records.length} data terbaru dari $total.',
                style: const TextStyle(color: _usersSecondary, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}

class _DetailsSectionTitle extends StatelessWidget {
  const _DetailsSectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          color: _usersText,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

String _detailFieldLabel(String field) {
  const labels = {
    'id': 'ID',
    'full_name': 'Nama lengkap',
    'name': 'Nama',
    'email': 'Email',
    'phone': 'Telepon',
    'avatar_url': 'URL foto profil',
    'account_status': 'Status akun',
    'is_buyer': 'Buyer',
    'is_seller': 'Seller',
    'is_superadmin': 'Super Admin',
    'role': 'Role',
    'created_at': 'Dibuat',
    'updated_at': 'Diperbarui',
    'owner_id': 'ID pemilik',
    'business_id': 'ID bisnis',
    'business_category': 'Kategori usaha',
    'address': 'Alamat',
    'description': 'Deskripsi',
    'photo_url': 'URL foto bisnis',
    'document_urls': 'Dokumen',
    'review_notes': 'Catatan review',
    'reviewed_by_ai': 'Direview AI',
    'reviewed_by': 'Direview oleh',
    'reviewed_at': 'Waktu review',
    'category_id': 'ID kategori',
    'category': 'Kategori',
    'quality': 'Kualitas',
    'unit': 'Satuan',
    'price': 'Harga',
    'min_price': 'Harga minimum',
    'location': 'Lokasi',
    'distribution_area': 'Area distribusi',
    'photo_urls': 'Foto produk',
    'status': 'Status',
    'stock': 'Stok',
    'is_active': 'Aktif',
    'image_url': 'URL gambar',
    'order_number': 'Nomor pesanan',
    'product_id': 'ID produk',
    'product_name': 'Nama produk',
    'quantity': 'Jumlah',
    'unit_price': 'Harga satuan',
    'total_amount': 'Total pesanan',
    'completed_at': 'Selesai pada',
  };
  final label = labels[field];
  if (label != null) return label;
  return field
      .split('_')
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}',
      )
      .join(' ');
}

String _detailValue(Object? value, [String field = '']) {
  if (value == null || value == '') return '—';
  if (value is bool) return value ? 'Ya' : 'Tidak';
  if (value is List<dynamic>) {
    if (value.isEmpty) return '—';
    return value.map((item) => item?.toString() ?? '').join(', ');
  }
  if (field.endsWith('_at') && value is String) {
    final date = DateTime.tryParse(value);
    if (date != null) {
      final local = date.toLocal();
      final hour = local.hour.toString().padLeft(2, '0');
      final minute = local.minute.toString().padLeft(2, '0');
      return '${_formatCreatedAt(local)} $hour:$minute';
    }
  }
  return value.toString();
}

String _summaryValues(List<Object?> values) {
  return values
      .where((value) => value != null && value.toString().trim().isNotEmpty)
      .map((value) => value.toString())
      .join(' · ');
}
