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
  String _selectedSection = 'Dashboard';
  Rect? _chatBounds;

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
    if (MediaQuery.sizeOf(context).width < 1050) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 1050;
    final navigation = _DashboardNavigation(
      identity: widget.identity,
      isSigningOut: widget.controller.isSigningOut,
      selectedSection: _selectedSection,
      isCollapsed: isWide && _isSidebarCollapsed,
      showCollapseButton: isWide,
      onToggleCollapse: () {
        setState(() => _isSidebarCollapsed = !_isSidebarCollapsed);
      },
      onSelectSection: _selectSection,
      onSignOut: _signOut,
    );

    return Scaffold(
      backgroundColor: _background,
      appBar: isWide
          ? null
          : AppBar(
              backgroundColor: _background,
              foregroundColor: _textPrimary,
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
              ],
            ),
      drawer: isWide
          ? null
          : Drawer(
              width: 260,
              backgroundColor: _navy,
              child: SafeArea(
                child: _DashboardNavigation(
                  identity: widget.identity,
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
      body: Stack(
        children: [
          Row(
            children: [
              if (isWide) navigation,
              Expanded(child: _buildContent(isWide)),
            ],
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
    );
  }

  Widget _buildContent(bool isWide) {
    return Column(
      children: [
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
          ),
        Expanded(
          child: _selectedSection == 'Dashboard'
              ? SingleChildScrollView(
                  padding: EdgeInsets.all(isWide ? 28 : 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isWide) ...[
                        const Text(
                          'Ringkasan platform',
                          style: TextStyle(
                            color: _textPrimary,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Data operasional yang tersedia dari backend.',
                          style: TextStyle(color: _textSecondary, fontSize: 14),
                        ),
                        const SizedBox(height: 22),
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
                          identityName: widget.identity.displayName,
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
              : _buildModuleScreen(),
        ),
      ],
    );
  }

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
