part of '../screens/superadmin_dashboard_screen.dart';

class _AdminDashboardView extends StatefulWidget {
  const _AdminDashboardView({
    required this.identity,
    required this.authService,
    required this.backendApiUrl,
    required this.controller,
    required this.usersRepository,
    required this.sellerApplicationsRepository,
  });

  final AuthIdentity identity;
  final AuthService authService;
  final String backendApiUrl;
  final AdminDashboardController controller;
  final AdminUsersRepository? usersRepository;
  final SellerApplicationsRepository? sellerApplicationsRepository;

  @override
  State<_AdminDashboardView> createState() => _AdminDashboardViewState();
}

class _AdminDashboardViewState extends State<_AdminDashboardView> {
  bool _isSidebarCollapsed = false;
  bool _isAiChatOpen = false;
  bool _isSearchOpen = false;
  String _selectedSection = 'Dashboard';
  _AdminLanguage _selectedLanguage = _AdminLanguage.indonesia;
  _DashboardTrendPreset _trendPreset = _DashboardTrendPreset.sevenDays;
  Rect? _chatBounds;
  final _searchIndex = AdminSearchIndex();
  final _searchHistory = AdminSearchHistory();
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  late final AdminUsersRepository _usersRepository;
  late final SellerApplicationsRepository _sellerApplicationsRepository;
  late Future<List<_RecentActivityItem>> _recentUsersFuture;
  late Future<List<_RecentActivityItem>> _recentApplicationsFuture;
  late Future<int> _buyerSellerDailyChangeFuture;
  DateTime? _buyerSellerDailyChangeFetchedAt;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode();
    String? accessTokenProvider() => widget.authService.currentAccessToken;
    _usersRepository =
        widget.usersRepository ??
        AdminUsersRepository(
          backendApiUrl: widget.backendApiUrl,
          accessTokenProvider: accessTokenProvider,
        );
    _sellerApplicationsRepository =
        widget.sellerApplicationsRepository ??
        SellerApplicationsRepository(
          backendApiUrl: widget.backendApiUrl,
          accessTokenProvider: accessTokenProvider,
        );
    _recentUsersFuture = _loadRecentUsers();
    _recentApplicationsFuture = _loadRecentApplications();
    _refreshBuyerSellerDailyChange();
  }

  @override
  void didUpdateWidget(covariant _AdminDashboardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final fetchedAt = _buyerSellerDailyChangeFetchedAt;
    if (fetchedAt != null &&
        DateTime.now().difference(fetchedAt) >= const Duration(minutes: 1)) {
      _refreshBuyerSellerDailyChange();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _searchIndex.dispose();
    super.dispose();
  }

  void _openSearch() {
    setState(() => _isSearchOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  void _closeSearch() {
    _searchFocusNode.unfocus();
    setState(() {
      _isSearchOpen = false;
      _searchController.clear();
    });
  }

  void _onSearchChanged(String _) => setState(() {});

  Future<List<_RecentActivityItem>> _loadRecentUsers() async {
    final page = await _usersRepository.fetch(role: 'all', offset: 0, limit: 5);
    return [
      for (final user in page.items.take(5))
        _RecentActivityItem(
          title: user.fullName.trim().isNotEmpty
              ? user.fullName.trim()
              : user.email.trim().isNotEmpty
              ? user.email.trim()
              : 'Nama tidak tersedia',
          subtitle: [
            if (user.fullName.trim().isNotEmpty && user.email.trim().isNotEmpty)
              user.email.trim(),
            if (user.isBuyer) 'Buyer',
            if (user.isSeller) 'Seller',
          ].join(' · '),
          trailing: user.createdAt == null
              ? null
              : _formatRecentDate(user.createdAt!),
        ),
    ];
  }

  Future<List<_RecentActivityItem>> _loadRecentApplications() async {
    final page = await _sellerApplicationsRepository.fetch(offset: 0, limit: 5);
    return [
      for (final application in page.items.take(5))
        _RecentActivityItem(
          title: application.businessName.trim().isNotEmpty
              ? application.businessName.trim()
              : application.applicantName,
          subtitle: application.applicantName,
          trailing: application.status.replaceAll('_', ' '),
          trailingColor: switch (application.status.toUpperCase()) {
            'APPROVED' => _success,
            'REJECTED' => _dangerRed,
            'PENDING' => _warning,
            _ => _textSecondary,
          },
        ),
    ];
  }

  Future<int> _loadBuyerSellerDailyChange() async {
    final now = DateTime.now().toUtc();
    final today = DateTime.utc(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final counts = await Future.wait([
      _usersRepository.fetch(
        role: 'all',
        offset: 0,
        limit: 1,
        createdAfter: today,
      ),
      _usersRepository.fetch(
        role: 'all',
        offset: 0,
        limit: 1,
        createdAfter: yesterday,
      ),
    ]);
    final todayCount = counts[0].total;
    final yesterdayAndTodayCount = counts[1].total;
    final yesterdayCount = yesterdayAndTodayCount - todayCount;
    if (yesterdayCount < 0) {
      throw const FormatException(
        'Jumlah Buyer/Seller per hari tidak konsisten.',
      );
    }
    return todayCount - yesterdayCount;
  }

  void _refreshBuyerSellerDailyChange() {
    _buyerSellerDailyChangeFetchedAt = DateTime.now();
    _buyerSellerDailyChangeFuture = _loadBuyerSellerDailyChange();
  }

  String _formatRecentDate(DateTime date) {
    final localDate = date.toLocal();
    final day = localDate.day.toString().padLeft(2, '0');
    final month = localDate.month.toString().padLeft(2, '0');
    return '$day/$month/${localDate.year}';
  }

  void _retryRecentUsers() {
    setState(() => _recentUsersFuture = _loadRecentUsers());
  }

  void _retryRecentApplications() {
    setState(() => _recentApplicationsFuture = _loadRecentApplications());
  }

  DateTimeRange? _availableTrendRange(List<DashboardTrendPoint> points) {
    if (points.isEmpty) return null;
    return DateTimeRange(
      start: DateUtils.dateOnly(points.first.date),
      end: DateUtils.dateOnly(points.last.date),
    );
  }

  DateTimeRange? _selectedTrendRange(List<DashboardTrendPoint> points) {
    final available = _availableTrendRange(points);
    if (available == null) return null;
    return switch (_trendPreset) {
      _DashboardTrendPreset.today => DateTimeRange(
        start: available.end,
        end: available.end,
      ),
      _DashboardTrendPreset.yesterday => DateTimeRange(
        start: available.end.subtract(const Duration(days: 1)),
        end: available.end.subtract(const Duration(days: 1)),
      ),
      _DashboardTrendPreset.sevenDays => available,
    };
  }

  List<DashboardTrendPoint> _filterTrendPoints(
    List<DashboardTrendPoint> points,
    DateTimeRange? range,
  ) {
    if (range == null) return points;
    final start = DateUtils.dateOnly(range.start);
    final end = DateUtils.dateOnly(range.end);
    return points
        .where((point) {
          final date = DateUtils.dateOnly(point.date);
          return !date.isBefore(start) && !date.isAfter(end);
        })
        .toList(growable: false);
  }

  String get _trendTitle => switch (_trendPreset) {
    _DashboardTrendPreset.today => 'Aktivitas Hari Ini',
    _DashboardTrendPreset.yesterday => 'Aktivitas Kemarin',
    _DashboardTrendPreset.sevenDays => 'Aktivitas 7 Hari Terakhir',
  };

  void _selectTrendPreset(_DashboardTrendPreset preset) {
    setState(() => _trendPreset = preset);
  }

  void _onSearchSubmitted(String value) {
    if (value.trim().isEmpty) return;
    setState(() => _searchHistory.add(value));
  }

  void _useSearchHistory(String query) {
    _searchController.text = query;
    _searchController.selection = TextSelection.collapsed(
      offset: _searchController.text.length,
    );
    _searchFocusNode.requestFocus();
    _onSearchSubmitted(query);
  }

  void _selectSearchSection(String section) {
    _onSearchSubmitted(_searchController.text);
    _selectSection(section);
    _closeSearch();
  }

  List<AdminSearchEntry> get _searchNavigationEntries => [
    AdminSearchEntry(
      section: 'Dashboard',
      title: 'Dashboard',
      subtitle: 'Halaman ringkasan admin',
      searchableValues: ['ringkasan', 'statistik'],
    ),
    for (final item in _DashboardNavigation._items)
      AdminSearchEntry(
        section: item.$1,
        title: item.$1,
        subtitle: 'Halaman admin',
        searchableValues: switch (item.$1) {
          'Pengguna' => ['user', 'akun', 'buyer', 'seller'],
          'Pengajuan Seller' => ['seller', 'toko', 'application'],
          'Komplain' => ['complaint', 'laporan'],
          'Monitoring AI' => ['ai', 'task', 'agent'],
          'Persetujuan AI' => ['ai', 'approval', 'persetujuan'],
          'Kebijakan AI' => ['ai', 'policy', 'aturan'],
          'Audit Log' => ['audit', 'log', 'aktivitas'],
          'Kesehatan Sistem' => ['health', 'status', 'sistem'],
          _ => const [],
        },
      ),
  ];

  Future<void> _signOut() async {
    if (await widget.controller.signOut() && mounted) {
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil('/admin/login', (_) => false);
    }
  }

  void _selectSection(String section) {
    setState(() => _selectedSection = section);
    widget.controller.setDashboardVisible(section == 'Dashboard');
    if (MediaQuery.sizeOf(context).width < 1024) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final hasPersistentSidebar = width >= 1024;
    final isWide = width >= 1440;
    final isNavigationCollapsed =
        hasPersistentSidebar && (!isWide || _isSidebarCollapsed);
    final navigationWidth = hasPersistentSidebar
        ? isNavigationCollapsed
              ? 72.0
              : 240.0
        : 0.0;
    final searchPanelLeft = hasPersistentSidebar ? navigationWidth + 24 : 64.0;
    final searchPanelWidth = math.max(
      0.0,
      math.min(520.0, width - searchPanelLeft - 16),
    );
    final navigation = _DashboardNavigation(
      isSigningOut: widget.controller.isSigningOut,
      selectedSection: _selectedSection,
      isCollapsed: isNavigationCollapsed,
      showCollapseButton: isWide,
      onToggleCollapse: () {
        setState(() => _isSidebarCollapsed = !_isSidebarCollapsed);
      },
      onSelectSection: _selectSection,
      onSignOut: _signOut,
    );

    return Scaffold(
      backgroundColor: _background,
      appBar: hasPersistentSidebar
          ? null
          : AppBar(
              backgroundColor: _bgSurface,
              foregroundColor: _textPrimary,
<<<<<<< Updated upstream
              title: Text(_selectedSection),
              actions: [
                NotificationBellButton(
                  iconColor: _textPrimary,
                  repository: NotificationRepository(
                    backendApiUrl: widget.backendApiUrl,
                    accessTokenProvider: () =>
                        widget.authService.currentAccessToken,
                  ),
                  onOpenComplaint: (complaintId) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ComplaintThreadScreen(
                          complaintId: complaintId,
                          role: 'superadmin',
                          accentColor: _navy,
                          repository: ComplaintRepository(
                            backendApiUrl: widget.backendApiUrl,
                            accessTokenProvider: () =>
                                widget.authService.currentAccessToken,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Profil Super Admin',
                  onPressed: () {
                    setState(() => _selectedSection = 'Profil');
                    widget.controller.setDashboardVisible(false);
                  },
                  icon: CircleAvatar(
                    radius: 15,
                    backgroundColor: _surface,
                    child: Text(
                      widget.identity.email.isEmpty
                          ? 'A'
                          : widget.identity.email.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: _navy,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
=======
              toolbarHeight: 72,
              elevation: 0,
              scrolledUnderElevation: 0,
              surfaceTintColor: Colors.transparent,
              titleSpacing: 8,
              title: _isSearchOpen
                  ? SizedBox(
                      width: 320,
                      child: _AdminSearchField(
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        onChanged: _onSearchChanged,
                        onSubmitted: _onSearchSubmitted,
                      ),
                    )
                  : Text(_selectedSection),
              actions: [
                _AdminLanguageSelector(
                  selectedLanguage: _selectedLanguage,
                  onSelected: (language) {
                    setState(() => _selectedLanguage = language);
                  },
                ),
                IconButton(
                  tooltip: _isSearchOpen
                      ? 'Tutup pencarian'
                      : 'Buka pencarian admin',
                  onPressed: _isSearchOpen ? _closeSearch : _openSearch,
                  icon: Icon(_isSearchOpen ? Icons.close : Icons.search),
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
>>>>>>> Stashed changes
              ],
            ),
      drawer: hasPersistentSidebar
          ? null
          : Drawer(
              width: 240,
              backgroundColor: _navy,
              child: SafeArea(
                child: _DashboardNavigation(
                  isSigningOut: widget.controller.isSigningOut,
                  selectedSection: _selectedSection,
                  isCollapsed: false,
                  showCollapseButton: false,
                  onToggleCollapse: () {},
                  onSelectSection: _selectSection,
                  onSignOut: _signOut,
                ),
              ),
            ),
      floatingActionButton: _isAiChatOpen
          ? null
          : FloatingActionButton(
              tooltip: 'Buka AI Assistant',
              backgroundColor: _navy,
              foregroundColor: Colors.white,
              onPressed: () => setState(() => _isAiChatOpen = true),
              child: Container(
                key: const ValueKey('superadmin_ai_button_logo'),
                width: 40,
                height: 40,
                padding: const EdgeInsets.all(5),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Image.asset(
                  'assets/images/logo_nusaniaga.png',
                  fit: BoxFit.contain,
                ),
              ),
            ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: AdminSearchIndexScope(
        index: _searchIndex,
        child: Stack(
          children: [
            Row(
              children: [
                if (hasPersistentSidebar) navigation,
                Expanded(child: _buildContent(hasPersistentSidebar)),
              ],
            ),
            if (_isSearchOpen)
              Positioned(
                top: hasPersistentSidebar ? 72 : 8,
                left: searchPanelLeft,
                width: searchPanelWidth,
                child: AnimatedBuilder(
                  animation: _searchIndex,
                  builder: (context, _) => _AdminGlobalSearchPanel(
                    query: _searchController.text,
                    history: _searchHistory.entries,
                    navigationEntries: _searchNavigationEntries,
                    dataEntries: _searchIndex.search(_searchController.text),
                    onHistorySelected: _useSearchHistory,
                    onHistoryRemoved: (query) {
                      setState(() => _searchHistory.remove(query));
                    },
                    onSectionSelected: _selectSearchSection,
                  ),
                ),
              ),
            Positioned.fill(
              child: Visibility(
                visible: _isAiChatOpen,
                maintainState: true,
                child: _DraggableAiChat(
                  initialBounds: _chatBounds,
                  onBoundsChanged: (bounds) => _chatBounds = bounds,
                  onClose: () => setState(() => _isAiChatOpen = false),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(bool hasPersistentSidebar) {
    final trendPoints = widget.controller.dashboard?.trend ?? const [];
    final trendRange = _selectedTrendRange(trendPoints);
    final filteredTrendPoints = _filterTrendPoints(trendPoints, trendRange);
    final trendTitle = _trendTitle;
    final trendFilter = _DashboardTrendFilter(
      preset: _trendPreset,
      enabled: trendPoints.isNotEmpty,
      onPresetSelected: _selectTrendPreset,
    );
    return Column(
      children: [
<<<<<<< Updated upstream
        if (isWide)
          _DashboardTopBar(
            email: widget.identity.email,
            onProfileTap: () => _selectSection('Profil'),
            notificationBell: NotificationBellButton(
              iconColor: _textPrimary,
              repository: NotificationRepository(
                backendApiUrl: widget.backendApiUrl,
                accessTokenProvider: () =>
                    widget.authService.currentAccessToken,
              ),
              onOpenComplaint: (complaintId) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ComplaintThreadScreen(
                      complaintId: complaintId,
                      role: 'superadmin',
                      accentColor: _navy,
                      repository: ComplaintRepository(
                        backendApiUrl: widget.backendApiUrl,
                        accessTokenProvider: () =>
                            widget.authService.currentAccessToken,
                      ),
                    ),
                  ),
                );
              },
            ),
=======
        if (hasPersistentSidebar)
          _DashboardTopBar(
            identity: widget.identity,
            isSearchOpen: _isSearchOpen,
            selectedLanguage: _selectedLanguage,
            onLanguageChanged: (language) {
              setState(() => _selectedLanguage = language);
            },
            searchController: _searchController,
            searchFocusNode: _searchFocusNode,
            onSearchOpen: _openSearch,
            onSearchClose: _closeSearch,
            onSearchChanged: _onSearchChanged,
            onSearchSubmitted: _onSearchSubmitted,
>>>>>>> Stashed changes
          ),
        Expanded(
          child: _selectedSection == 'Dashboard'
              ? SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    hasPersistentSidebar ? 24 : 14,
                    hasPersistentSidebar ? 24 : 14,
                    hasPersistentSidebar ? 24 : 14,
                    96,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasPersistentSidebar) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Dashboard',
                                    style: TextStyle(
                                      color: _textPrimary,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Ringkasan aktivitas dan kondisi platform.',
                                    style: TextStyle(
                                      color: _textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            trendFilter,
                          ],
                        ),
                        const SizedBox(height: 18),
                      ] else ...[
                        Align(
                          alignment: Alignment.centerRight,
                          child: trendFilter,
                        ),
                        const SizedBox(height: 18),
                      ],
                      if (widget.controller.errorMessage != null) ...[
                        _ErrorBanner(
                          message: widget.controller.errorMessage!,
                          onRetry: widget.controller.loadDashboard,
                        ),
                        const SizedBox(height: 18),
                      ],
                      if (widget.controller.isLoading &&
                          widget.controller.dashboard == null)
                        const _DashboardSkeleton()
                      else if (widget.controller.dashboard != null)
                        _DashboardOverview(
                          data: widget.controller.dashboard!,
                          trendPoints: filteredTrendPoints,
                          trendTitle: trendTitle,
                          buyerSellerDailyChange: _buyerSellerDailyChangeFuture,
                          recentUsers: _recentUsersFuture,
                          recentApplications: _recentApplicationsFuture,
                          onOpenUsers: () => _selectSection('Pengguna'),
                          onOpenSellerApplications: () =>
                              _selectSection('Pengajuan Seller'),
                          onRetryRecentUsers: _retryRecentUsers,
                          onRetryRecentApplications: _retryRecentApplications,
                        )
                      else if (widget.controller.errorMessage != null)
                        _NoDashboardData(
                          onRetry: widget.controller.loadDashboard,
                        )
                      else
                        const SizedBox.shrink(),
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.only(bottom: 96),
                  child: _buildModuleScreen(),
                ),
        ),
      ],
    );
  }

<<<<<<< Updated upstream
  Widget _buildModuleScreen() => switch (_selectedSection) {
    'Pengguna' => SuperAdminUsersScreen(
      backendApiUrl: widget.backendApiUrl,
      accessTokenProvider: () => widget.authService.currentAccessToken,
      repository: widget.usersRepository,
    ),
    'Pengajuan Seller' => SuperAdminSellerApplicationsScreen(
      backendApiUrl: widget.backendApiUrl,
      accessTokenProvider: () => widget.authService.currentAccessToken,
      repository: widget.sellerApplicationsRepository,
    ),
    'Transaksi' => const SuperAdminTransactionsScreen(),
    'Komplain' => SuperAdminComplaintsScreen(
      backendApiUrl: widget.backendApiUrl,
      accessTokenProvider: () => widget.authService.currentAccessToken,
    ),
    'Monitoring AI' => const SuperAdminAiMonitoringScreen(),
    'Persetujuan AI' => const SuperAdminAiApprovalsScreen(),
    'Kebijakan AI' => const SuperAdminAiPoliciesScreen(),
    'Audit Log' => SuperAdminAuditLogScreen(
      backendApiUrl: widget.backendApiUrl,
      accessTokenProvider: () => widget.authService.currentAccessToken,
    ),
    'Kesehatan Sistem' => const SuperAdminSystemHealthScreen(),
    'Profil' => UserProfileView(
      roleLabel: 'Super Admin',
      displayName: widget.identity.displayName,
      email: widget.identity.email,
      accountStatus: 'ACTIVE',
      userId: widget.identity.id,
      canEdit: false,
      accentColor: _navy,
      onLogout: _signOut,
    ),
    _ => SuperAdminModulePlaceholder(
      title: _selectedSection,
      icon: _DashboardNavigation.iconFor(_selectedSection),
    ),
  };
=======
  Widget _buildModuleScreen() => Theme(
    data: SuperAdminUiTheme.forModule(Theme.of(context)),
    child: switch (_selectedSection) {
      'Pengguna' => SuperAdminUsersScreen(
        backendApiUrl: widget.backendApiUrl,
        accessTokenProvider: () => widget.authService.currentAccessToken,
        repository: _usersRepository,
      ),
      'Pengajuan Seller' => SuperAdminSellerApplicationsScreen(
        backendApiUrl: widget.backendApiUrl,
        accessTokenProvider: () => widget.authService.currentAccessToken,
        repository: _sellerApplicationsRepository,
      ),
      'Komplain' => SuperAdminComplaintsScreen(
        backendApiUrl: widget.backendApiUrl,
        accessTokenProvider: () => widget.authService.currentAccessToken,
      ),
      'Monitoring AI' => SuperAdminAiMonitoringScreen(
        backendApiUrl: widget.backendApiUrl,
        accessTokenProvider: () => widget.authService.currentAccessToken,
      ),
      'Persetujuan AI' => SuperAdminAiApprovalsScreen(
        backendApiUrl: widget.backendApiUrl,
        accessTokenProvider: () => widget.authService.currentAccessToken,
      ),
      'Kebijakan AI' => SuperAdminAiPoliciesScreen(
        backendApiUrl: widget.backendApiUrl,
        accessTokenProvider: () => widget.authService.currentAccessToken,
      ),
      'Audit Log' => SuperAdminAuditLogScreen(
        backendApiUrl: widget.backendApiUrl,
        accessTokenProvider: () => widget.authService.currentAccessToken,
      ),
      'Kesehatan Sistem' => const SuperAdminSystemHealthScreen(),
      _ => SuperAdminModulePlaceholder(
        title: _selectedSection,
        icon: _DashboardNavigation.iconFor(_selectedSection),
      ),
    },
  );
>>>>>>> Stashed changes
}

class _DraggableAiChat extends StatefulWidget {
  const _DraggableAiChat({
    required this.initialBounds,
    required this.onBoundsChanged,
    required this.onClose,
  });

  final Rect? initialBounds;
  final ValueChanged<Rect> onBoundsChanged;
  final VoidCallback onClose;

  @override
  State<_DraggableAiChat> createState() => _DraggableAiChatState();
}

class _DraggableAiChatState extends State<_DraggableAiChat> {
  late final ValueNotifier<Rect> _bounds;
  late bool _hasInitialBounds;
  double _viewportWidth = 0;
  double _viewportHeight = 0;
  double _maxWidth = 380;
  double _maxHeight = 560;

  @override
  void initState() {
    super.initState();
    _hasInitialBounds = widget.initialBounds != null;
    _bounds = ValueNotifier(widget.initialBounds ?? Rect.zero);
  }

  @override
  void dispose() {
    _bounds.dispose();
    super.dispose();
  }

  double _clamp(double value, double minimum, double maximum) {
    if (maximum < minimum) return minimum;
    return value.clamp(minimum, maximum).toDouble();
  }

  Rect _fitBounds(Rect bounds) {
    final width = _clamp(bounds.width, math.min(280.0, _maxWidth), _maxWidth);
    final height = _clamp(
      bounds.height,
      math.min(320.0, _maxHeight),
      _maxHeight,
    );
    return Rect.fromLTWH(
      _clamp(bounds.left, 12, math.max(12.0, _viewportWidth - width - 12)),
      _clamp(bounds.top, 12, math.max(12.0, _viewportHeight - height - 12)),
      width,
      height,
    );
  }

  void _move(DragUpdateDetails details) {
    final current = _fitBounds(_bounds.value);
    final moved = current.shift(details.delta);
    _updateBounds(_fitBounds(moved));
  }

  void _resize(DragUpdateDetails details) {
    final current = _fitBounds(_bounds.value);
    final availableWidth = math.min(_maxWidth, current.right - 12);
    final availableHeight = math.min(_maxHeight, current.bottom - 12);
    final width = _clamp(
      current.width - details.delta.dx,
      math.min(280.0, availableWidth),
      availableWidth,
    );
    final height = _clamp(
      current.height - details.delta.dy,
      math.min(320.0, availableHeight),
      availableHeight,
    );
    _updateBounds(
      Rect.fromLTRB(
        current.right - width,
        current.bottom - height,
        current.right,
        current.bottom,
      ),
    );
  }

  void _updateBounds(Rect bounds) {
    _bounds.value = bounds;
    widget.onBoundsChanged(bounds);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _viewportWidth = constraints.maxWidth;
        _viewportHeight = constraints.maxHeight;
        _maxWidth = math.min(700.0, math.max(1.0, _viewportWidth - 24));
        _maxHeight = math.min(800.0, math.max(1.0, _viewportHeight - 24));
        if (!_hasInitialBounds) {
          final width = math.min(380.0, _maxWidth);
          final height = math.min(560.0, _maxHeight);
          _bounds.value = Rect.fromLTWH(
            math.max(12.0, _viewportWidth - width - 12),
            math.max(12.0, _viewportHeight - height - 12),
            width,
            height,
          );
          _hasInitialBounds = true;
        }

        return Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: ValueListenableBuilder<Rect>(
                valueListenable: _bounds,
                child: RepaintBoundary(
                  child: SuperAdminAiChatPopup(
                    onClose: widget.onClose,
                    onDragUpdate: _move,
                    onResizeUpdate: _resize,
                  ),
                ),
                builder: (context, bounds, child) {
                  final fittedBounds = _fitBounds(bounds);
                  return Transform.translate(
                    offset: fittedBounds.topLeft,
                    child: SizedBox(
                      width: fittedBounds.width,
                      height: fittedBounds.height,
                      child: child,
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
