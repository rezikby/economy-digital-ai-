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
              child: const Icon(Icons.auto_awesome_outlined),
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
          if (_isAiChatOpen)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) => Align(
                  alignment: Alignment.bottomRight,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: math.min(380, constraints.maxWidth - 24),
                      height: math.min(560, constraints.maxHeight - 24),
                      child: SuperAdminAiChatPopup(
                        onClose: () => setState(() => _isAiChatOpen = false),
                      ),
                    ),
                  ),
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
        if (isWide) _DashboardTopBar(email: widget.identity.email),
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
    'Produk' => const SuperAdminProductsScreen(),
    'Transaksi' => const SuperAdminTransactionsScreen(),
    'Komplain' => const SuperAdminComplaintsScreen(),
    'Monitoring AI' => const SuperAdminAiMonitoringScreen(),
    'Persetujuan AI' => const SuperAdminAiApprovalsScreen(),
    'Kebijakan AI' => const SuperAdminAiPoliciesScreen(),
    'Audit Log' => const SuperAdminAuditLogScreen(),
    'Kesehatan Sistem' => const SuperAdminSystemHealthScreen(),
    _ => SuperAdminModulePlaceholder(
      title: _selectedSection,
      icon: _DashboardNavigation.iconFor(_selectedSection),
    ),
  };
}
