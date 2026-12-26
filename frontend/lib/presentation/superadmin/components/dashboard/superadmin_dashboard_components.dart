part of '../../screens/superadmin_dashboard_screen.dart';

class _DashboardTopBar extends StatelessWidget {
  const _DashboardTopBar({
<<<<<<< Updated upstream
    required this.email,
    required this.onProfileTap,
    this.notificationBell,
  });

  final String email;
  final VoidCallback onProfileTap;
  final Widget? notificationBell;
=======
    required this.identity,
    required this.isSearchOpen,
    required this.selectedLanguage,
    required this.onLanguageChanged,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSearchOpen,
    required this.onSearchClose,
    required this.onSearchChanged,
    required this.onSearchSubmitted,
  });

  final AuthIdentity identity;
  final bool isSearchOpen;
  final _AdminLanguage selectedLanguage;
  final ValueChanged<_AdminLanguage> onLanguageChanged;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final VoidCallback onSearchOpen;
  final VoidCallback onSearchClose;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onSearchSubmitted;
>>>>>>> Stashed changes

  @override
  Widget build(BuildContext context) {
    final displayName = identity.displayName.trim();
    return Container(
      key: const ValueKey('admin_dashboard_top_bar'),
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: _bgSurface,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
<<<<<<< Updated upstream
          const Text(
            'Super Admin',
            style: TextStyle(
              color: _textSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          ?notificationBell,
          const SizedBox(width: 6),
          InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onProfileTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: _surface,
                    child: Text(
                      email.isEmpty ? 'A' : email.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: _navy,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
=======
          if (isSearchOpen)
            SizedBox(
              width: 320,
              child: _AdminSearchField(
                controller: searchController,
                focusNode: searchFocusNode,
                onChanged: onSearchChanged,
                onSubmitted: onSearchSubmitted,
                onClose: onSearchClose,
>>>>>>> Stashed changes
              ),
            )
          else
            _AdminSearchPromptButton(onPressed: onSearchOpen),
          const Spacer(),
          _AdminLanguageSelector(
            selectedLanguage: selectedLanguage,
            onSelected: onLanguageChanged,
          ),
          const SizedBox(width: 16),
          CircleAvatar(
            radius: 20,
            backgroundColor: Colors.transparent,
            child: const _AdminProfileAvatar(size: 40),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName.isEmpty ? 'Admin' : displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  identity.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminSearchPromptButton extends StatefulWidget {
  const _AdminSearchPromptButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_AdminSearchPromptButton> createState() =>
      _AdminSearchPromptButtonState();
}

class _AdminSearchPromptButtonState extends State<_AdminSearchPromptButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final color = _isHovered ? _accent : _textSecondary;

    return Tooltip(
      message: 'Buka pencarian admin',
      child: Semantics(
        button: true,
        label: 'Ketik untuk mencari',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: GestureDetector(
            key: const ValueKey('admin_global_search_toggle'),
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.search, size: 19, color: color),
                  const SizedBox(width: 10),
                  Text(
                    'Ketik untuk mencari',
                    style: TextStyle(color: color, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _AdminLanguage { indonesia, englishUk }

extension on _AdminLanguage {
  String get code => switch (this) {
    _AdminLanguage.indonesia => 'ID',
    _AdminLanguage.englishUk => 'EN',
  };
}

class _AdminLanguageSelector extends StatelessWidget {
  const _AdminLanguageSelector({
    required this.selectedLanguage,
    required this.onSelected,
  });

  final _AdminLanguage selectedLanguage;
  final ValueChanged<_AdminLanguage> onSelected;

  @override
  Widget build(BuildContext context) {
    final nextLanguage = selectedLanguage == _AdminLanguage.indonesia
        ? _AdminLanguage.englishUk
        : _AdminLanguage.indonesia;
    return Semantics(
      button: true,
      label: selectedLanguage == _AdminLanguage.indonesia
          ? 'Ganti bahasa, saat ini Indonesia'
          : 'Ganti bahasa, saat ini English UK',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: const ValueKey('admin_language_selector'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelected(nextLanguage),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: _LanguageFlag(
              key: ValueKey('admin_language_current_${selectedLanguage.code}'),
              language: selectedLanguage,
              width: 36,
              height: 24,
            ),
          ),
        ),
      ),
    );
  }
}

class _LanguageFlag extends StatelessWidget {
  const _LanguageFlag({
    super.key,
    required this.language,
    this.width = 36,
    this.height = 24,
  });

  final _AdminLanguage language;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: language == _AdminLanguage.indonesia
          ? 'Bendera Indonesia'
          : 'Bendera United Kingdom',
      child: SizedBox(
        width: width,
        height: height,
        child: ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(1)),
          child: CustomPaint(
            painter: _LanguageFlagPainter(language),
            size: Size(width, height),
          ),
        ),
      ),
    );
  }
}

class _LanguageFlagPainter extends CustomPainter {
  const _LanguageFlagPainter(this.language);

  final _AdminLanguage language;

  @override
  void paint(Canvas canvas, Size size) {
    final field = Paint()..style = PaintingStyle.fill;
    if (language == _AdminLanguage.indonesia) {
      canvas
        ..drawRect(
          Rect.fromLTWH(0, 0, size.width, size.height / 2),
          field..color = const Color(0xFFFF0000),
        )
        ..drawRect(
          Rect.fromLTWH(0, size.height / 2, size.width, size.height / 2),
          field..color = Colors.white,
        );
      return;
    }

    canvas.drawRect(Offset.zero & size, field..color = const Color(0xFF012169));
    final white = Paint()
      ..color = Colors.white
      ..strokeWidth = size.height * 0.42;
    final red = Paint()
      ..color = const Color(0xFFC8102E)
      ..strokeWidth = size.height * 0.2;
    canvas
      ..drawLine(Offset.zero, Offset(size.width, size.height), white)
      ..drawLine(Offset(size.width, 0), Offset(0, size.height), white)
      ..drawLine(Offset.zero, Offset(size.width, size.height), red)
      ..drawLine(Offset(size.width, 0), Offset(0, size.height), red);

    final crossWhite = Paint()
      ..color = Colors.white
      ..strokeWidth = size.height * 0.48;
    final crossRed = Paint()
      ..color = const Color(0xFFC8102E)
      ..strokeWidth = size.height * 0.24;
    final centerX = size.width / 2;
    final centerY = size.height / 2;
    canvas
      ..drawLine(Offset(centerX, 0), Offset(centerX, size.height), crossWhite)
      ..drawLine(Offset(0, centerY), Offset(size.width, centerY), crossWhite)
      ..drawLine(Offset(centerX, 0), Offset(centerX, size.height), crossRed)
      ..drawLine(Offset(0, centerY), Offset(size.width, centerY), crossRed);
  }

  @override
  bool shouldRepaint(_LanguageFlagPainter oldDelegate) =>
      language != oldDelegate.language;
}

class _AdminProfileAvatar extends StatelessWidget {
  const _AdminProfileAvatar({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: Image.asset(
        'assets/images/admin_profile_avatar.png',
        key: const ValueKey('admin_profile_avatar'),
        width: size,
        height: size,
        fit: BoxFit.cover,
        alignment: const Alignment(0, -0.3),
      ),
    );
  }
}

class _AdminSearchField extends StatelessWidget {
  const _AdminSearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    this.onClose,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const ValueKey('admin_global_search_input'),
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      textAlignVertical: TextAlignVertical.center,
      cursorColor: _accent,
      decoration: InputDecoration(
        hintText: 'Ketik untuk mencari',
        hintStyle: const TextStyle(color: _textSecondary, fontSize: 13),
        prefixIcon: const Icon(Icons.search, size: 19, color: _textSecondary),
        suffixIcon: onClose == null
            ? null
            : IconButton(
                tooltip: 'Tutup pencarian',
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 18),
                style: ButtonStyle(
                  foregroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.hovered)
                        ? _accent
                        : _textSecondary,
                  ),
                  overlayColor: const WidgetStatePropertyAll(
                    Colors.transparent,
                  ),
                ),
              ),
        isDense: true,
        contentPadding: EdgeInsets.zero,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
      ),
      style: const TextStyle(color: _textPrimary, fontSize: 13),
    );
  }
}

class _AdminGlobalSearchPanel extends StatelessWidget {
  const _AdminGlobalSearchPanel({
    required this.query,
    required this.history,
    required this.navigationEntries,
    required this.dataEntries,
    required this.onHistorySelected,
    required this.onHistoryRemoved,
    required this.onSectionSelected,
  });

  final String query;
  final List<String> history;
  final List<AdminSearchEntry> navigationEntries;
  final List<AdminSearchEntry> dataEntries;
  final ValueChanged<String> onHistorySelected;
  final ValueChanged<String> onHistoryRemoved;
  final ValueChanged<String> onSectionSelected;

  @override
  Widget build(BuildContext context) {
    final normalizedQuery = query.trim().toLowerCase();
    final menuResults = navigationEntries
        .where((entry) => entry.searchText.contains(normalizedQuery))
        .toList(growable: false);
    final matchingData = normalizedQuery.isEmpty
        ? const <AdminSearchEntry>[]
        : dataEntries;

    return Material(
      key: const ValueKey('admin_global_search_panel'),
      color: _bgSurface,
      elevation: 4,
      borderRadius: const BorderRadius.all(Radius.circular(5)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (normalizedQuery.isEmpty) ...[
                const _SearchPanelHeading('RIWAYAT PENCARIAN'),
                if (history.isEmpty)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 10, 16, 14),
                    child: Text(
                      'Pencarian yang Anda gunakan akan muncul di sini.',
                      style: TextStyle(color: _textSecondary, fontSize: 12),
                    ),
                  )
                else
                  for (final item in history)
                    _SearchPanelTile(
                      icon: Icons.history,
                      title: item,
                      onTap: () => onHistorySelected(item),
                      onTrailingPressed: () => onHistoryRemoved(item),
                      trailingTooltip: 'Hapus dari riwayat',
                    ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: Text(
                    'Data dicari dari halaman admin yang sudah dibuka.',
                    style: TextStyle(color: _textSecondary, fontSize: 11),
                  ),
                ),
              ] else ...[
                if (menuResults.isNotEmpty) ...[
                  const _SearchPanelHeading('MENU ADMIN'),
                  for (final entry in menuResults)
                    _SearchPanelTile(
                      icon: _DashboardNavigation.iconFor(entry.section),
                      title: entry.title,
                      subtitle: entry.subtitle,
                      onTap: () => onSectionSelected(entry.section),
                    ),
                ],
                if (matchingData.isNotEmpty) ...[
                  const _SearchPanelHeading('DATA'),
                  for (final entry in matchingData)
                    _SearchPanelTile(
                      icon: Icons.description_outlined,
                      title: entry.title.isEmpty
                          ? 'Data ${entry.section}'
                          : entry.title,
                      subtitle: entry.subtitle.isEmpty
                          ? entry.section
                          : '${entry.section} · ${entry.subtitle}',
                      onTap: () => onSectionSelected(entry.section),
                    ),
                ],
                if (menuResults.isEmpty && matchingData.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Tidak ada menu atau data yang cocok.',
                      style: TextStyle(color: _textSecondary, fontSize: 12),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchPanelTile extends StatefulWidget {
  const _SearchPanelTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.onTrailingPressed,
    this.trailingTooltip,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final VoidCallback? onTrailingPressed;
  final String? trailingTooltip;

  @override
  State<_SearchPanelTile> createState() => _SearchPanelTileState();
}

class _SearchPanelTileState extends State<_SearchPanelTile> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final foregroundColor = _isHovered ? _accent : _textSecondary;
    final titleColor = _isHovered ? _accent : _textPrimary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: InkWell(
        onTap: widget.onTap,
        hoverColor: Colors.transparent,
        focusColor: Colors.transparent,
        highlightColor: Colors.transparent,
        splashColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: widget.subtitle == null ? 48 : 64,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Icon(widget.icon, size: 18, color: foregroundColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: titleColor, fontSize: 14),
                      ),
                      if (widget.subtitle != null)
                        Text(
                          widget.subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                if (widget.onTrailingPressed != null)
                  IconButton(
                    tooltip: widget.trailingTooltip,
                    onPressed: widget.onTrailingPressed,
                    icon: const Icon(Icons.close, size: 17),
                    style: ButtonStyle(
                      foregroundColor: WidgetStatePropertyAll(foregroundColor),
                      overlayColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchPanelHeading extends StatelessWidget {
  const _SearchPanelHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        label,
        style: const TextStyle(
          color: _textSecondary,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _DashboardNavigation extends StatelessWidget {
  const _DashboardNavigation({
    required this.isSigningOut,
    required this.selectedSection,
    required this.isCollapsed,
    required this.showCollapseButton,
    required this.onToggleCollapse,
    required this.onSelectSection,
    required this.onSignOut,
  });

  final bool isSigningOut;
  final String selectedSection;
  final bool isCollapsed;
  final bool showCollapseButton;
  final VoidCallback onToggleCollapse;
  final ValueChanged<String> onSelectSection;
  final VoidCallback onSignOut;

  static const _items = <(String, IconData)>[
    ('Pengguna', Icons.people_outline),
    ('Pengajuan Seller', Icons.storefront_outlined),
    ('Komplain', Icons.support_agent_outlined),
    ('Monitoring AI', Icons.monitor_heart_outlined),
    ('Persetujuan AI', Icons.fact_check_outlined),
    ('Kebijakan AI', Icons.tune_outlined),
    ('Audit Log', Icons.history_outlined),
    ('Kesehatan Sistem', Icons.monitor_outlined),
    ('Profil', Icons.person_outline_rounded),
  ];

  static IconData iconFor(String section) {
    for (final item in _items) {
      if (item.$1 == section) return item.$2;
    }
    return Icons.dashboard_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: isCollapsed ? 72 : 240,
      decoration: const BoxDecoration(
        color: _navy,
        border: Border(right: BorderSide(color: Color(0xFF282B3A))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 72,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: isCollapsed ? 8 : 20),
              child: Row(
                mainAxisAlignment: isCollapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.spaceBetween,
                children: [
                  if (!isCollapsed)
                    const Expanded(
                      child: Text(
                        'NUSA NIAGA',
                        key: ValueKey('superadmin_sidebar_wordmark'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  if (showCollapseButton)
                    IconButton(
                      tooltip: isCollapsed
                          ? 'Perluas sidebar'
                          : 'Ciutkan sidebar',
                      onPressed: onToggleCollapse,
                      color: _sidebarText,
                      icon: Icon(
                        isCollapsed ? Icons.chevron_right : Icons.chevron_left,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!isCollapsed)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 16, 6),
              child: Text(
                'MENU UTAMA',
                style: TextStyle(
                  color: _sidebarMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          _NavigationItem(
            label: 'Dashboard',
            icon: Icons.dashboard_outlined,
            selected: selectedSection == 'Dashboard',
            isCollapsed: isCollapsed,
            onTap: () => onSelectSection('Dashboard'),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final item in _items) ...[
                  if (!isCollapsed && item.$1 == 'Pengguna')
                    const _NavigationGroupLabel('AKUN & SELLER'),
                  if (!isCollapsed && item.$1 == 'Komplain')
                    const _NavigationGroupLabel('LAYANAN'),
                  if (!isCollapsed && item.$1 == 'Monitoring AI')
                    const _NavigationGroupLabel('AI'),
                  if (!isCollapsed && item.$1 == 'Audit Log')
                    const _NavigationGroupLabel('SISTEM'),
                  _NavigationItem(
                    label: item.$1,
                    icon: item.$2,
                    selected: selectedSection == item.$1,
                    isCollapsed: isCollapsed,
                    onTap: () => onSelectSection(item.$1),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0x14FFFFFF)),
          Padding(
            padding: EdgeInsets.fromLTRB(
              isCollapsed ? 8 : 16,
              16,
              isCollapsed ? 8 : 16,
              16,
            ),
            child: isCollapsed
                ? IconButton(
                    tooltip: 'Keluar',
                    onPressed: isSigningOut ? null : onSignOut,
                    color: const Color(0xFFF87171),
                    style: IconButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF55404A)),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(6)),
                      ),
                    ),
                    icon: isSigningOut
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFFF87171),
                            ),
                          )
                        : const Icon(Icons.logout),
                  )
                : OutlinedButton.icon(
                    onPressed: isSigningOut ? null : onSignOut,
                    icon: isSigningOut
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFFF87171),
                            ),
                          )
                        : const Icon(Icons.logout, size: 18),
                    label: const Text('Keluar'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFF87171),
                      minimumSize: const Size.fromHeight(40),
                      side: const BorderSide(color: Color(0xFF55404A)),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(6)),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _NavigationGroupLabel extends StatelessWidget {
  const _NavigationGroupLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 6),
      child: Text(
        label,
        style: const TextStyle(
          color: _sidebarMuted,
          fontSize: 10,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.isCollapsed,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool isCollapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: isCollapsed ? label : '',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.zero,
          child: InkWell(
            onTap: onTap,
            hoverColor: const Color(0x0FFFFFFF),
            borderRadius: BorderRadius.zero,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isCollapsed ? 0 : 20,
                vertical: 12,
              ),
              child: Row(
                mainAxisAlignment: isCollapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: selected ? _accent : _sidebarText,
                  ),
                  if (!isCollapsed) ...[
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: selected ? _accent : _sidebarText,
                          fontSize: 14,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardOverview extends StatelessWidget {
  const _DashboardOverview({
    required this.data,
    required this.trendPoints,
    required this.trendTitle,
    required this.buyerSellerDailyChange,
    required this.recentUsers,
    required this.recentApplications,
    required this.onOpenUsers,
    required this.onOpenSellerApplications,
    required this.onRetryRecentUsers,
    required this.onRetryRecentApplications,
  });

  final AdminDashboardData data;
  final List<DashboardTrendPoint> trendPoints;
  final String trendTitle;
  final Future<int> buyerSellerDailyChange;
  final Future<List<_RecentActivityItem>> recentUsers;
  final Future<List<_RecentActivityItem>> recentApplications;
  final VoidCallback onOpenUsers;
  final VoidCallback onOpenSellerApplications;
  final VoidCallback onRetryRecentUsers;
  final VoidCallback onRetryRecentApplications;

  @override
  Widget build(BuildContext context) {
    final databaseIsLocal = data.system.databaseEngine == 'sqlite';
    const metricLabels = {
      'users_total': 'Total Pengguna',
      'buyers_total': 'Total Buyer',
      'sellers_total': 'Total Seller',
      'products_total': 'Total Produk',
      'orders_total': 'Total Transaksi',
      'orders_pending': 'Transaksi Pending',
      'orders_completed': 'Transaksi Selesai',
      'orders_cancelled': 'Transaksi Dibatalkan',
    };
    AdminSearchIndexScope.update(context, 'Dashboard', [
      for (final entry in data.metrics.entries)
        AdminSearchEntry(
          section: 'Dashboard',
          title: metricLabels[entry.key] ?? entry.key,
          subtitle: entry.value.toString(),
          searchableValues: [entry.key],
        ),
      for (final point in data.trend)
        AdminSearchEntry(
          section: 'Dashboard',
          title: 'Aktivitas ${point.date.day}/${point.date.month}',
          subtitle:
              '${point.users} pengguna · ${point.products} produk · ${point.orders} transaksi',
          searchableValues: [
            point.date.toIso8601String(),
            point.users,
            point.products,
            point.orders,
          ],
        ),
    ]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (databaseIsLocal) ...[
          const _NoticeBanner(
            icon: Icons.info_outline,
            color: _warning,
            background: _warningBg,
            message:
                'Backend saat ini memakai SQLite lokal. Data dashboard bukan dari Supabase PostgreSQL.',
          ),
          const SizedBox(height: 16),
        ],
        FutureBuilder<int>(
          future: buyerSellerDailyChange,
          builder: (context, snapshot) {
            final previousPoint = data.trend.length < 2
                ? null
                : data.trend[data.trend.length - 2];
            return _MetricGrid(
              metrics: data.metrics,
              onOpenUsers: onOpenUsers,
              buyerSellerDailyChange: snapshot.data,
              buyerSellerChangeError: snapshot.hasError
                  ? snapshot.error.toString()
                  : null,
              productDailyChange: previousPoint == null
                  ? null
                  : data.trend.last.products - previousPoint.products,
              orderDailyChange: previousPoint == null
                  ? null
                  : data.trend.last.orders - previousPoint.orders,
            );
          },
        ),
        const SizedBox(height: 16),
        _TrendCard(
          points: trendPoints,
          title: trendTitle,
          hasTrendData: data.trend.isNotEmpty,
        ),
        const SizedBox(height: 16),
        _RecentDashboardActivity(
          users: recentUsers,
          applications: recentApplications,
          onOpenUsers: onOpenUsers,
          onOpenApplications: onOpenSellerApplications,
          onRetryUsers: onRetryRecentUsers,
          onRetryApplications: onRetryRecentApplications,
        ),
        if (data.unavailable.isNotEmpty) ...[
          const SizedBox(height: 16),
          _UnavailableModulesCard(modules: data.unavailable),
        ],
      ],
    );
  }
}

class _DashboardTrendFilter extends StatelessWidget {
  const _DashboardTrendFilter({
    required this.preset,
    required this.enabled,
    required this.onPresetSelected,
  });

  final _DashboardTrendPreset preset;
  final bool enabled;
  final ValueChanged<_DashboardTrendPreset> onPresetSelected;

  String get _selectedPresetLabel => switch (preset) {
    _DashboardTrendPreset.today => 'Hari ini',
    _DashboardTrendPreset.yesterday => 'Kemarin',
    _DashboardTrendPreset.sevenDays => '7 hari terakhir',
  };

  @override
  Widget build(BuildContext context) {
    return Wrap(
      key: const ValueKey('dashboard_trend_filter'),
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 8,
      children: [
        PopupMenuButton<_DashboardTrendPreset>(
          key: const ValueKey('dashboard_trend_period'),
          enabled: enabled,
          tooltip: 'Pilih periode aktivitas',
          onSelected: onPresetSelected,
          itemBuilder: (context) => const [
            PopupMenuItem(
              value: _DashboardTrendPreset.today,
              child: Text('Hari ini'),
            ),
            PopupMenuItem(
              value: _DashboardTrendPreset.yesterday,
              child: Text('Kemarin'),
            ),
            PopupMenuItem(
              value: _DashboardTrendPreset.sevenDays,
              child: Text('7 hari terakhir'),
            ),
          ],
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _bgSurface,
              border: Border.all(color: _border),
              borderRadius: const BorderRadius.all(Radius.circular(6)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _selectedPresetLabel,
                  style: const TextStyle(
                    color: _textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.keyboard_arrow_down,
                  size: 18,
                  color: _textSecondary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DashboardCardScrollBehavior extends MaterialScrollBehavior {
  const _DashboardCardScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
  };
}

class _MetricGrid extends StatefulWidget {
  const _MetricGrid({
    required this.metrics,
    required this.onOpenUsers,
    required this.buyerSellerDailyChange,
    required this.buyerSellerChangeError,
    required this.productDailyChange,
    required this.orderDailyChange,
  });

  final Map<String, int> metrics;
  final VoidCallback onOpenUsers;
  final int? buyerSellerDailyChange;
  final String? buyerSellerChangeError;
  final int? productDailyChange;
  final int? orderDailyChange;

  @override
  State<_MetricGrid> createState() => _MetricGridState();
}

class _MetricGridState extends State<_MetricGrid> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.kind != PointerDeviceKind.mouse ||
        event.scrollDelta.dx != 0 ||
        !_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    _scrollController.jumpTo(
      (_scrollController.offset + event.scrollDelta.dy).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    final buyerTotal = metrics['buyers_total'];
    final sellerTotal = metrics['sellers_total'];
    final items = <_Metric>[
      _Metric(
        label: 'Total Pengguna',
        value: buyerTotal == null || sellerTotal == null
            ? null
            : buyerTotal + sellerTotal,
        detail: buyerTotal == null || sellerTotal == null
            ? 'Data Buyer/Seller belum tersedia'
            : '$buyerTotal Buyer · $sellerTotal Seller',
        iconAsset: 'assets/images/icons/kpi_buyers.svg',
        onTap: widget.onOpenUsers,
        change: widget.buyerSellerDailyChange,
        changeError: widget.buyerSellerChangeError,
      ),
      _Metric(
        label: 'Total Produk',
        value: metrics['products_total'],
        detail:
            metrics['products_in_stock'] == null ||
                metrics['products_out_of_stock'] == null
            ? 'Rincian stok belum tersedia dari backend'
            : '${metrics['products_in_stock']} tersedia · ${metrics['products_out_of_stock']} stok habis',
        iconAsset: 'assets/images/icons/kpi_products.svg',
        change: widget.productDailyChange,
      ),
      _Metric(
        label: 'Total Transaksi',
        value: metrics['orders_total'],
        detail: '${metrics['orders_today'] ?? 0} dibuat hari ini',
        iconAsset: 'assets/images/icons/kpi_sales.svg',
        change: widget.orderDailyChange,
      ),
      _Metric(
        label: 'Transaksi Pending',
        value: metrics['orders_pending'],
        detail: 'Menunggu diproses',
        iconAsset: 'assets/images/icons/kpi_waiting.svg',
      ),
      _Metric(
        label: 'Transaksi Selesai',
        value: metrics['orders_completed'],
        detail: 'Status completed',
        iconAsset: 'assets/images/icons/kpi_done.svg',
      ),
      _Metric(
        label: 'Transaksi Dibatalkan',
        value: metrics['orders_cancelled'],
        detail: 'Status cancelled',
        iconAsset: 'assets/images/icons/kpi_refund.svg',
      ),
    ];
    return SizedBox(
      height: 116,
      child: Listener(
        key: const ValueKey('dashboard_metric_scroll_area'),
        onPointerSignal: _handlePointerSignal,
        child: ScrollConfiguration(
          behavior: const _DashboardCardScrollBehavior(),
          child: SingleChildScrollView(
            key: const ValueKey('dashboard_metric_grid'),
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var index = 0; index < items.length; index++)
                  Padding(
                    padding: EdgeInsets.only(
                      right: index == items.length - 1 ? 0 : 12,
                    ),
                    child: SizedBox(
                      width: 270,
                      child: _MetricCard(metric: items[index]),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Metric {
  const _Metric({
    required this.label,
    required this.value,
    required this.detail,
    required this.iconAsset,
    this.onTap,
    this.change,
    this.changeError,
  });

  final String label;
  final int? value;
  final String detail;
  final String iconAsset;
  final VoidCallback? onTap;
  final int? change;
  final String? changeError;
}

class _DashboardCardLink extends StatelessWidget {
  const _DashboardCardLink({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(5));
    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        mouseCursor: SystemMouseCursors.click,
        hoverColor: Colors.transparent,
        focusColor: Colors.transparent,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        borderRadius: radius,
        child: child,
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric});

  final _Metric metric;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      key: ValueKey('dashboard_metric_${metric.label}'),
      height: 104,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _bgSurface,
        border: Border.all(color: _border),
        borderRadius: const BorderRadius.all(Radius.circular(5)),
      ),
      child: Row(
        children: [
          SvgPicture.asset(
            metric.iconAsset,
            width: 34,
            height: 34,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        metric.label,
                        style: const TextStyle(
                          color: _textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (metric.change != null && metric.change! > 0) ...[
                      const SizedBox(width: 6),
                      _MetricChangeBadge(
                        change: metric.change!,
                        metricLabel: metric.label,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  metric.value?.toString() ?? '—',
                  style: const TextStyle(
                    color: _textPrimary,
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  metric.detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _textSecondary, fontSize: 10),
                ),
                if (metric.changeError != null)
                  Text(
                    'Perubahan Buyer/Seller gagal dimuat: ${metric.changeError}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _dangerRed, fontSize: 9),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return metric.onTap == null
        ? card
        : _DashboardCardLink(onTap: metric.onTap!, child: card);
  }
}

class _MetricChangeBadge extends StatelessWidget {
  const _MetricChangeBadge({required this.change, required this.metricLabel});

  final int change;
  final String metricLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: ValueKey('dashboard_metric_change_$metricLabel'),
      label: 'Naik $change dibanding kemarin',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.arrow_upward, size: 12, color: _success),
          const SizedBox(width: 2),
          Text(
            '+$change',
            style: const TextStyle(
              color: _success,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({
    required this.points,
    required this.title,
    required this.hasTrendData,
  });

  final List<DashboardTrendPoint> points;
  final String title;
  final bool hasTrendData;

  @override
  Widget build(BuildContext context) {
    final hasData = points.isNotEmpty;
    return _Panel(
      title: title,
      headerTrailing: const Wrap(
        key: ValueKey('dashboard_trend_legend'),
        spacing: 18,
        runSpacing: 8,
        children: [
          _Legend(color: _chartUsers, label: 'Pengguna'),
          _Legend(color: _chartProducts, label: 'Produk'),
          _Legend(color: _chartTransactions, label: 'Transaksi'),
        ],
      ),
      child: Column(
        children: [
          if (hasData)
            Container(
              key: const ValueKey('dashboard_trend_chart'),
              height: 196,
              width: double.infinity,
              decoration: const BoxDecoration(
                color: _chartSurface,
                borderRadius: BorderRadius.all(Radius.circular(5)),
              ),
              child: CustomPaint(
                painter: _TrendChartPainter(points),
                child: const SizedBox.expand(),
              ),
            )
          else
            Container(
              key: const ValueKey('dashboard_trend_chart'),
              height: 196,
              width: double.infinity,
              decoration: const BoxDecoration(
                color: _chartSurface,
                borderRadius: BorderRadius.all(Radius.circular(5)),
              ),
              child: Center(
                child: Text(
                  hasTrendData
                      ? 'Tidak ada data pada tanggal yang dipilih.'
                      : 'Data tren belum tersedia dari backend.',
                  style: const TextStyle(color: _textSecondary, fontSize: 13),
                ),
              ),
            ),
          if (points.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                for (final point in points)
                  Expanded(
                    child: Text(
                      '${point.date.day}/${point.date.month}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TrendChartPainter extends CustomPainter {
  const _TrendChartPainter(this.points);

  final List<DashboardTrendPoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const left = 8.0;
    const right = 8.0;
    const top = 10.0;
    const bottom = 8.0;
    final chart = Rect.fromLTRB(
      left,
      top,
      math.max(left, size.width - right),
      math.max(top, size.height - bottom),
    );
    final maxValue = math.max(
      1,
      points.fold<int>(
        0,
        (maximum, point) => math.max(
          maximum,
          math.max(point.users, math.max(point.products, point.orders)),
        ),
      ),
    );
    final gridPaint = Paint()
      ..color = _chartGrid
      ..strokeWidth = 1;
    for (var index = 1; index <= 4; index++) {
      final y = chart.top + chart.height * index / 4;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), gridPaint);
    }

    final series = <(Color, int Function(DashboardTrendPoint))>[
      (_chartUsers, (point) => point.users),
      (_chartProducts, (point) => point.products),
      (_chartTransactions, (point) => point.orders),
    ];
    final groupWidth = chart.width / points.length;
    final groupBarWidth = math.min(34.0, groupWidth * 0.76);
    final barGap = math.min(4.0, groupBarWidth * 0.08);
    final barWidth =
        (groupBarWidth - barGap * (series.length - 1)) / series.length;

    for (var pointIndex = 0; pointIndex < points.length; pointIndex++) {
      final center = chart.left + groupWidth * (pointIndex + 0.5);
      final start = center - groupBarWidth / 2;
      for (var seriesIndex = 0; seriesIndex < series.length; seriesIndex++) {
        final (color, valueFor) = series[seriesIndex];
        final value = math.max(0, valueFor(points[pointIndex]));
        final barHeight = chart.height * value / maxValue;
        final rect = Rect.fromLTWH(
          start + seriesIndex * (barWidth + barGap),
          chart.bottom - barHeight,
          barWidth,
          barHeight,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2)),
          Paint()..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) => true;
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.all(Radius.circular(999)),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(color: _textSecondary, fontSize: 11),
        ),
      ],
    );
  }
}

class _RecentActivityItem {
  const _RecentActivityItem({
    required this.title,
    this.subtitle,
    this.trailing,
    this.trailingColor = _textSecondary,
  });

  final String title;
  final String? subtitle;
  final String? trailing;
  final Color trailingColor;
}

class _RecentDashboardActivity extends StatelessWidget {
  const _RecentDashboardActivity({
    required this.users,
    required this.applications,
    required this.onOpenUsers,
    required this.onOpenApplications,
    required this.onRetryUsers,
    required this.onRetryApplications,
  });

  final Future<List<_RecentActivityItem>> users;
  final Future<List<_RecentActivityItem>> applications;
  final VoidCallback onOpenUsers;
  final VoidCallback onOpenApplications;
  final VoidCallback onRetryUsers;
  final VoidCallback onRetryApplications;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final usersPanel = _RecentActivityPanel(
          key: const ValueKey('recent_users_panel'),
          title: '5 Pengguna Terbaru',
          subtitle: 'Akun yang baru terdaftar',
          emptyMessage: 'Belum ada data pengguna.',
          future: users,
          onTap: onOpenUsers,
          onRetry: onRetryUsers,
        );
        final applicationsPanel = _RecentActivityPanel(
          key: const ValueKey('recent_applications_panel'),
          title: '5 Pengajuan Terbaru',
          subtitle: 'Pengajuan Seller yang baru masuk',
          emptyMessage: 'Belum ada pengajuan Seller.',
          future: applications,
          onTap: onOpenApplications,
          onRetry: onRetryApplications,
        );

        if (constraints.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              usersPanel,
              const SizedBox(height: 16),
              applicationsPanel,
            ],
          );
        }
        return Row(
          key: const ValueKey('recent_dashboard_activity_row'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: usersPanel),
            const SizedBox(width: 16),
            Expanded(child: applicationsPanel),
          ],
        );
      },
    );
  }
}

class _RecentActivityPanel extends StatelessWidget {
  const _RecentActivityPanel({
    super.key,
    required this.title,
    required this.subtitle,
    required this.emptyMessage,
    required this.future,
    required this.onTap,
    required this.onRetry,
  });

  final String title;
  final String subtitle;
  final String emptyMessage;
  final Future<List<_RecentActivityItem>> future;
  final VoidCallback onTap;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _DashboardCardLink(
      onTap: onTap,
      child: _Panel(
        title: title,
        subtitle: subtitle,
        child: FutureBuilder<List<_RecentActivityItem>>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox(
                height: 144,
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            if (snapshot.hasError) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gagal memuat data: ${snapshot.error}',
                    style: const TextStyle(color: _dangerRed, fontSize: 12),
                  ),
                  TextButton(
                    onPressed: onRetry,
                    child: const Text('Coba lagi'),
                  ),
                ],
              );
            }
            final items = snapshot.data;
            if (items == null) {
              return const Text(
                'Data terbaru tidak tersedia.',
                style: TextStyle(color: _textSecondary, fontSize: 12),
              );
            }
            if (items.isEmpty) {
              return SizedBox(
                height: 72,
                child: Center(
                  child: Text(
                    emptyMessage,
                    style: const TextStyle(color: _textSecondary, fontSize: 12),
                  ),
                ),
              );
            }
            return Column(
              children: [
                for (var index = 0; index < items.length; index++) ...[
                  _RecentActivityRow(item: items[index]),
                  if (index < items.length - 1)
                    const Divider(height: 1, color: _border),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RecentActivityRow extends StatelessWidget {
  const _RecentActivityRow({required this.item});

  final _RecentActivityItem item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (item.subtitle != null && item.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    item.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _textSecondary, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
          if (item.trailing != null) ...[
            const SizedBox(width: 12),
            Text(
              item.trailing!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: item.trailingColor, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

class _UnavailableModulesCard extends StatelessWidget {
  const _UnavailableModulesCard({required this.modules});

  final List<String> modules;

  static const _labels = <String, String>{
    'dashboard_metrics_migration':
        'Tren 7 hari dan rincian stok (migration belum diterapkan)',
    'seller_applications': 'Pengajuan Seller',
    'product_moderation_status': 'Moderasi produk',
    'payments': 'Pembayaran dan penjualan',
    'complaints': 'Komplain',
    'ai_agents': 'AI Agent dan task',
    'ai_approvals': 'Persetujuan AI',
    'audit_logs': 'Audit log',
  };

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: 'Modul Belum Terhubung',
      subtitle:
          'Statistik berikut tidak ditampilkan karena belum tersedia di backend/database.',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final module in modules)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: _bgSurface,
                border: Border.all(color: _border),
                borderRadius: const BorderRadius.all(Radius.circular(999)),
              ),
              child: Text(
                _labels[module] ?? module,
                style: const TextStyle(color: _textSecondary, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.child,
    this.subtitle,
    this.headerTrailing,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? headerTrailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _bgSurface,
        border: Border.all(color: _border),
        borderRadius: const BorderRadius.all(Radius.circular(5)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F101828),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (headerTrailing == null)
            Text(
              title,
              style: const TextStyle(
                color: _textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final titleWidget = Text(
                  title,
                  style: const TextStyle(
                    color: _textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                );
                if (constraints.maxWidth >= 520) {
                  return Row(
                    children: [
                      Expanded(child: titleWidget),
                      headerTrailing!,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleWidget,
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: headerTrailing!,
                    ),
                  ],
                );
              },
            ),
          if (subtitle != null) ...[
            const SizedBox(height: 5),
            Text(
              subtitle!,
              style: const TextStyle(color: _textSecondary, fontSize: 12),
            ),
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({
    required this.icon,
    required this.color,
    required this.background,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: background,
        border: Border.all(color: _warningBorder),
        borderRadius: const BorderRadius.all(Radius.circular(5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 12, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: _dangerBg,
        border: Border.all(color: _dangerBorder),
        borderRadius: const BorderRadius.all(Radius.circular(5)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: _dangerRed, size: 18),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: _dangerRed, fontSize: 12),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    );
  }
}

class _DashboardSkeleton extends StatelessWidget {
  const _DashboardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 620 ? 2 : 1;
            final width = (constraints.maxWidth - 14 * (columns - 1)) / columns;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (var index = 0; index < 6; index++)
                  Container(
                    width: width,
                    height: 126,
                    decoration: BoxDecoration(
                      color: _bgSurface,
                      border: Border.all(color: _border),
                      borderRadius: const BorderRadius.all(Radius.circular(5)),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Container(
          height: 260,
          decoration: BoxDecoration(
            color: _bgSurface,
            border: Border.all(color: _border),
            borderRadius: const BorderRadius.all(Radius.circular(5)),
          ),
        ),
      ],
    );
  }
}

class _NoDashboardData extends StatelessWidget {
  const _NoDashboardData({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 44),
        child: Column(
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              color: _textSecondary,
              size: 36,
            ),
            const SizedBox(height: 10),
            const Text(
              'Data dashboard belum dapat dimuat.',
              style: TextStyle(
                color: _textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Periksa koneksi backend, lalu coba lagi.',
              style: TextStyle(color: _textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Muat ulang')),
          ],
        ),
      ),
    );
  }
}
