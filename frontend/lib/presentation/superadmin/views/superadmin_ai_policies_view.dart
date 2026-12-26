import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../admin_ui_theme.dart';
import '../controllers/admin_ai_policies_controller.dart';
import '../models/admin_search_index.dart';
import '../repositories/admin_ai_policy_repository.dart';

const _policyText = SuperAdminUiTheme.textPrimary;
const _policySecondary = SuperAdminUiTheme.textSecondary;
const _policyBorder = SuperAdminUiTheme.border;

class SuperAdminAiPoliciesView extends StatefulWidget {
  const SuperAdminAiPoliciesView({super.key, required this.controller});

  final AdminAiPoliciesController controller;

  @override
  State<SuperAdminAiPoliciesView> createState() =>
      _SuperAdminAiPoliciesViewState();
}

class _SuperAdminAiPoliciesViewState extends State<SuperAdminAiPoliciesView> {
  AdminAiPoliciesController get _controller => widget.controller;

  Future<void> _openEditor({AdminAiPolicy? policy}) async {
    final input = await showDialog<AdminAiPolicyInput>(
      context: context,
      builder: (context) => _PolicyEditorDialog(
        policy: policy,
        businesses: _controller.businesses,
      ),
    );
    if (input == null || !mounted) return;
    final saved = await _controller.savePolicy(policy: policy, input: input);
    if (saved && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            policy == null
                ? 'Kebijakan AI berhasil dibuat.'
                : 'Kebijakan AI berhasil diperbarui.',
          ),
        ),
      );
    }
  }

  Future<void> _toggleActive(AdminAiPolicy policy) async {
    await _controller.toggleActive(policy);
  }

  Future<void> _deletePolicy(AdminAiPolicy policy) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus kebijakan?'),
        content: Text(
          '“${policy.name}” akan dihapus permanen dan tidak bisa dipulihkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: SuperAdminUiTheme.danger,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hapus permanen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final deleted = await _controller.deletePolicy(policy);
    if (deleted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kebijakan AI berhasil dihapus.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => _buildContent(),
  );

  Widget _buildContent() {
    final policies = _controller.policies;
    final horizontalPadding = MediaQuery.sizeOf(context).width < 700
        ? 14.0
        : 24.0;
    if (policies != null) {
      AdminSearchIndexScope.update(context, 'Kebijakan AI', [
        for (final policy in policies)
          AdminSearchEntry(
            section: 'Kebijakan AI',
            title: policy.name,
            subtitle:
                '${policy.scope} · ${policy.isActive ? 'Aktif' : 'Nonaktif'}',
            searchableValues: [
              policy.id,
              policy.businessId,
              policy.agentId,
              policy.salesRegions.join(' '),
              policy.rules,
              policy.maxDiscountPercent,
              policy.offerTimeoutSeconds,
            ],
          ),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            22,
            horizontalPadding,
            16,
          ),
          child: _buildHeader(),
        ),
        if (_controller.isLoading && _controller.policies != null)
          const LinearProgressIndicator(minHeight: 2),
        if (_controller.error != null)
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              10,
              horizontalPadding,
              0,
            ),
            child: _ErrorBanner(
              message: _controller.error.toString(),
              onRetry: _controller.load,
            ),
          ),
        Expanded(
          child: _controller.isLoading && _controller.policies == null
              ? const Center(child: CircularProgressIndicator())
              : _controller.policies == null
              ? const SizedBox.shrink()
              : _controller.policies!.isEmpty
              ? _EmptyPolicies(onCreate: () => _openEditor())
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    8,
                    horizontalPadding,
                    24,
                  ),
                  itemCount: _controller.policies!.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 16),
                  itemBuilder: (context, index) {
                    final policy = _controller.policies![index];
                    return _PolicyCard(
                      policy: policy,
                      businessName: _businessName(policy.businessId),
                      isBusy: _controller.busyPolicyId == policy.id,
                      onEdit: () => _openEditor(policy: policy),
                      onToggleActive: () => _toggleActive(policy),
                      onDelete: () => _deletePolicy(policy),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    final compact = MediaQuery.sizeOf(context).width < 700;
    const title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Kebijakan AI',
          style: TextStyle(
            color: _policyText,
            fontSize: 22,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Atur cara AI digunakan untuk semua pengguna atau satu bisnis.',
          style: TextStyle(color: _policySecondary, fontSize: 13),
        ),
      ],
    );
    final actions = Wrap(
      spacing: 8,
      children: [
        FilledButton.icon(
          onPressed: _controller.isLoading || _controller.busyPolicyId != null
              ? null
              : () => _openEditor(),
          icon: const Icon(Iconsax.add, size: 18),
          label: const Text('Buat kebijakan'),
        ),
      ],
    );
    return compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 12), actions],
          )
        : Row(
            children: [
              const Expanded(child: title),
              actions,
            ],
          );
  }

  String? _businessName(String? businessId) {
    if (businessId == null) return null;
    for (final business in _controller.businesses) {
      if (business.id == businessId) return business.name;
    }
    return null;
  }
}

class _PolicyCard extends StatelessWidget {
  const _PolicyCard({
    required this.policy,
    required this.businessName,
    required this.isBusy,
    required this.onEdit,
    required this.onToggleActive,
    required this.onDelete,
  });

  final AdminAiPolicy policy;
  final String? businessName;
  final bool isBusy;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final isCompact = constraints.maxWidth < 620;
      final title = Text(
        policy.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: _policyText,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      );
      final status = _StatusBadge(
        label: policy.isActive ? 'Aktif' : 'Nonaktif',
        isActive: policy.isActive,
      );
      final actions = Wrap(
        spacing: 0,
        children: [
          IconButton(
            tooltip: 'Edit kebijakan',
            onPressed: isBusy ? null : onEdit,
            icon: const Icon(Iconsax.edit_2),
          ),
          IconButton(
            tooltip: policy.isActive
                ? 'Nonaktifkan kebijakan'
                : 'Aktifkan kebijakan',
            onPressed: isBusy ? null : onToggleActive,
            icon: isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(policy.isActive ? Iconsax.pause : Iconsax.play),
          ),
          IconButton(
            tooltip: 'Hapus kebijakan',
            onPressed: isBusy ? null : onDelete,
            icon: const Icon(Iconsax.trash, color: SuperAdminUiTheme.danger),
          ),
        ],
      );
      return Material(
        color: SuperAdminUiTheme.surface,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: _policyBorder),
          borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isCompact) ...[
                Row(
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: 8),
                    status,
                  ],
                ),
                Align(alignment: Alignment.centerRight, child: actions),
              ] else
                Row(
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: 12),
                    status,
                    actions,
                  ],
                ),
              const SizedBox(height: 4),
              Text(
                policy.scope == 'GLOBAL'
                    ? policy.agentId == null
                          ? 'Semua pengguna'
                          : 'Semua pengguna · Terikat Agent khusus (belum dipakai chat utama)'
                    : 'Bisnis: ${businessName ?? _shortId(policy.businessId ?? '—')}'
                          '${policy.agentId == null ? '' : ' · Terikat Agent khusus (belum dipakai chat utama)'}',
                style: const TextStyle(color: _policySecondary, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 18,
                runSpacing: 10,
                children: [
                  _PolicyValue(
                    label: 'Akses AI',
                    value: policy.aiEnabled ? 'Diaktifkan' : 'Dinonaktifkan',
                  ),
                  _PolicyValue(
                    label: 'Diskon maks.',
                    value: policy.maxDiscountPercent == null
                        ? 'Tidak dibatasi'
                        : '${policy.maxDiscountPercent}%',
                  ),
                  _PolicyValue(
                    label: 'Masa berlaku penawaran',
                    value: _formatDuration(policy.offerTimeoutSeconds),
                  ),
                  _PolicyValue(
                    label: 'Wilayah yang dilayani',
                    value: policy.salesRegions.isEmpty
                        ? 'Semua wilayah'
                        : policy.salesRegions.join(', '),
                  ),
                  _PolicyValue(
                    label: 'Instruksi khusus AI',
                    value: _customInstructions(policy).isEmpty
                        ? 'Belum diatur'
                        : 'Sudah diatur',
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _PolicyValue extends StatelessWidget {
  const _PolicyValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 260),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: _policySecondary, fontSize: 11),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            color: _policyText,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.isActive});

  final String label;
  final bool isActive;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: TextStyle(
      color: isActive ? SuperAdminUiTheme.success : _policySecondary,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    ),
  );
}

class _EmptyPolicies extends StatelessWidget {
  const _EmptyPolicies({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Iconsax.setting_4, size: 36, color: _policySecondary),
          const SizedBox(height: 12),
          const Text(
            'Belum ada kebijakan AI',
            style: TextStyle(
              color: _policyText,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Pilih “Global” untuk mengatur AI bagi semua pengguna, atau “Bisnis” untuk mengatur AI bagi satu toko.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _policySecondary, fontSize: 13),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Iconsax.add),
            label: const Text('Buat kebijakan'),
          ),
        ],
      ),
    ),
  );
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: SuperAdminUiTheme.dangerSoft,
      border: Border.all(color: SuperAdminUiTheme.dangerBorder),
      borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              color: SuperAdminUiTheme.danger,
              fontSize: 12,
            ),
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
      ],
    ),
  );
}

class _PolicyEditorDialog extends StatefulWidget {
  const _PolicyEditorDialog({required this.policy, required this.businesses});

  final AdminAiPolicy? policy;
  final List<AdminAiPolicyBusiness> businesses;

  @override
  State<_PolicyEditorDialog> createState() => _PolicyEditorDialogState();
}

class _PolicyEditorDialogState extends State<_PolicyEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _discountController;
  late final TextEditingController _regionsController;
  late final TextEditingController _timeoutController;
  late final TextEditingController _instructionsController;
  late String _scope;
  late String _businessId;
  late bool _aiEnabled;
  late bool _buyerEnabled;
  late bool _sellerEnabled;
  late bool _superadminEnabled;
  late bool _isActive;

  @override
  void initState() {
    super.initState();
    final policy = widget.policy;
    _scope = policy?.scope ?? 'GLOBAL';
    _businessId = policy?.businessId ?? '';
    _aiEnabled = policy?.aiEnabled ?? true;
    _buyerEnabled = policy?.rules['buyer_enabled'] != false;
    _sellerEnabled = policy?.rules['seller_enabled'] != false;
    _superadminEnabled = policy?.rules['superadmin_enabled'] != false;
    _isActive = policy?.isActive ?? true;
    _nameController = TextEditingController(text: policy?.name ?? '');
    _discountController = TextEditingController(
      text: policy?.maxDiscountPercent?.toString() ?? '',
    );
    _regionsController = TextEditingController(
      text: policy?.salesRegions.join(', ') ?? '',
    );
    _timeoutController = TextEditingController(
      text: _minutesFromSeconds(policy?.offerTimeoutSeconds ?? 300),
    );
    final savedInstructions = policy?.rules['custom_instructions'];
    _instructionsController = TextEditingController(
      text: savedInstructions is String ? savedInstructions : '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _discountController.dispose();
    _regionsController.dispose();
    _timeoutController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final rules = Map<String, dynamic>.from(widget.policy?.rules ?? {});
    final customInstructions = _instructionsController.text.trim();
    if (customInstructions.isEmpty) {
      rules.remove('custom_instructions');
    } else {
      rules['custom_instructions'] = customInstructions;
    }
    if (_scope == 'GLOBAL') {
      rules['buyer_enabled'] = _buyerEnabled;
      rules['seller_enabled'] = _sellerEnabled;
      rules['superadmin_enabled'] = _superadminEnabled;
    }
    final discountText = _discountController.text.trim();
    Navigator.of(context).pop(
      AdminAiPolicyInput(
        scope: _scope,
        businessId: _scope == 'BUSINESS' ? _businessId : null,
        agentId: widget.policy?.agentId,
        name: _nameController.text.trim(),
        aiEnabled: _aiEnabled,
        maxDiscountPercent: discountText.isEmpty
            ? null
            : double.parse(discountText),
        salesRegions: _regionsController.text
            .split(',')
            .map((region) => region.trim())
            .where((region) => region.isNotEmpty)
            .toSet()
            .toList(),
        offerTimeoutSeconds: (double.parse(_timeoutController.text.trim()) * 60)
            .round(),
        rules: rules,
        isActive: _isActive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final contentWidth = screenWidth < 600 ? screenWidth - 80 : 520.0;
    return AlertDialog(
      backgroundColor: SuperAdminUiTheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SuperAdminUiTheme.cardRadius),
      ),
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(
        widget.policy == null ? 'Buat kebijakan AI' : 'Edit kebijakan AI',
        style: const TextStyle(
          color: _policyText,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
      ),
      content: SizedBox(
        width: contentWidth,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Cakupan dan nama',
                  style: TextStyle(
                    color: _policyText,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _scope,
                  decoration: const InputDecoration(
                    labelText: 'Kebijakan berlaku untuk',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'GLOBAL', child: Text('Global')),
                    DropdownMenuItem(value: 'BUSINESS', child: Text('Bisnis')),
                  ],
                  onChanged: (value) => setState(() {
                    _scope = value ?? 'GLOBAL';
                    if (_scope == 'GLOBAL') _businessId = '';
                  }),
                ),
                const SizedBox(height: 4),
                Text(
                  _scope == 'GLOBAL'
                      ? 'Berlaku untuk semua pengguna. Kebijakan bisnis dapat mengubah sebagian aturan untuk toko tertentu.'
                      : 'Hanya berlaku untuk toko yang dipilih. Kebijakan Global tetap menjadi batas umum.',
                  style: const TextStyle(
                    color: _policySecondary,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                if (_scope == 'BUSINESS') ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue:
                        widget.businesses.any(
                          (business) => business.id == _businessId,
                        )
                        ? _businessId
                        : null,
                    decoration: const InputDecoration(labelText: 'Bisnis'),
                    items: [
                      for (final business in widget.businesses)
                        DropdownMenuItem(
                          value: business.id,
                          child: Text(
                            '${business.name} · ${_shortId(business.id)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    validator: (value) => value == null
                        ? 'Pilih toko yang akan memakai kebijakan ini.'
                        : null,
                    onChanged: (value) =>
                        setState(() => _businessId = value ?? ''),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('ai_policy_name'),
                  controller: _nameController,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'Nama kebijakan',
                    hintText: 'Contoh: Aturan toko wilayah Bandung',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Nama kebijakan wajib diisi.'
                      : null,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Akses AI',
                  style: TextStyle(
                    color: _policyText,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    _scope == 'GLOBAL'
                        ? 'AI diizinkan secara global'
                        : 'AI diizinkan untuk bisnis ini',
                  ),
                  value: _aiEnabled,
                  onChanged: (value) => setState(() => _aiEnabled = value),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _scope == 'GLOBAL'
                        ? 'Jika dimatikan, AI tidak dapat digunakan siapa pun. Izin peran berlaku saat akses global aktif.'
                        : 'Jika dimatikan, AI tidak dapat digunakan untuk bisnis yang dipilih.',
                    style: const TextStyle(
                      color: _policySecondary,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
                if (_scope == 'GLOBAL') ...[
                  const SizedBox(height: 4),
                  const Text(
                    'Izin per peran',
                    style: TextStyle(
                      color: _policySecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('AI untuk Pembeli'),
                    subtitle: const Text(
                      'Izinkan Pembeli memakai fitur chat AI.',
                    ),
                    value: _buyerEnabled,
                    onChanged: (value) => setState(() => _buyerEnabled = value),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('AI untuk Penjual'),
                    subtitle: const Text(
                      'Izinkan Penjual memakai fitur chat AI.',
                    ),
                    value: _sellerEnabled,
                    onChanged: (value) =>
                        setState(() => _sellerEnabled = value),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('AI untuk Super Admin'),
                    subtitle: const Text(
                      'Izinkan Super Admin memakai fitur chat AI.',
                    ),
                    value: _superadminEnabled,
                    onChanged: (value) =>
                        setState(() => _superadminEnabled = value),
                  ),
                ],
                const SizedBox(height: 12),
                const Text(
                  'Aturan penawaran',
                  style: TextStyle(
                    color: _policyText,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('ai_policy_custom_instructions'),
                  controller: _instructionsController,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 3000,
                  decoration: const InputDecoration(
                    labelText: 'Instruksi khusus AI',
                    hintText:
                        'Contoh: Jawab ringkas, gunakan bahasa sederhana, dan utamakan produk lokal.',
                    helperText: 'Panduan tambahan untuk jawaban AI.',
                    helperMaxLines: 2,
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
                TextFormField(
                  key: const ValueKey('ai_policy_discount'),
                  controller: _discountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Batas diskon dari harga produk (%)',
                    hintText:
                        'Contoh: 10 berarti harga boleh turun maksimal 10%',
                    helperText:
                        'Kosongkan jika diskon tidak perlu dibatasi. Harga minimum produk tetap berlaku.',
                    helperMaxLines: 2,
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return null;
                    final discount = double.tryParse(value);
                    if (discount == null || discount < 0 || discount > 100) {
                      return 'Masukkan angka dari 0 sampai 100.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('ai_policy_regions'),
                  controller: _regionsController,
                  decoration: const InputDecoration(
                    labelText: 'Wilayah penjualan',
                    hintText: 'Contoh: Bandung, Cimahi',
                    helperText:
                        'Pisahkan wilayah dengan koma. Kosongkan untuk semua wilayah.',
                    helperMaxLines: 2,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('ai_policy_timeout'),
                  controller: _timeoutController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Masa berlaku penawaran (menit)',
                    hintText: 'Contoh: 5',
                    helperText: 'Penawaran kedaluwarsa setelah durasi ini.',
                    helperMaxLines: 2,
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final minutes = double.tryParse(value?.trim() ?? '');
                    return minutes == null || minutes <= 0 || minutes > 43200
                        ? 'Masukkan durasi di atas 0 dan maksimal 43200 menit.'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  'Status dan keamanan',
                  style: TextStyle(
                    color: _policyText,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Kebijakan aktif'),
                  subtitle: const Text(
                    'Matikan sementara jika kebijakan ini tidak ingin digunakan.',
                  ),
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Iconsax.shield_tick),
                  title: Text('Persetujuan transaksi: manual'),
                  subtitle: Text(
                    'Transaksi tidak diproses otomatis dan tetap memerlukan persetujuan manusia.',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }
}

String _shortId(String value) =>
    value.length > 12 ? '${value.substring(0, 8)}…' : value;

String _minutesFromSeconds(int seconds) {
  final minutes = seconds / 60;
  return minutes == minutes.roundToDouble()
      ? minutes.toInt().toString()
      : minutes.toString();
}

String _formatDuration(int seconds) {
  if (seconds % 60 == 0) return '${seconds ~/ 60} menit';
  final minutes = seconds ~/ 60;
  final remainingSeconds = seconds % 60;
  if (minutes == 0) return '$remainingSeconds detik';
  return '$minutes menit $remainingSeconds detik';
}

String _customInstructions(AdminAiPolicy policy) {
  final instructions = policy.rules['custom_instructions'];
  return instructions is String ? instructions.trim() : '';
}
